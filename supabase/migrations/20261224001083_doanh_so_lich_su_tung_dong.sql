-- Migration 1083 (code-b, 24/12/2026; Chat 10:17 cấp số): đối doanh số cũ TỪNG DÒNG (anh không nhận tổng tháng; cần cho đối CS4).
-- Làm gì: app.legacy_revenue_rows trả từng dòng doanh số lịch sử (app.legacy_revenue, mig 934) của MỘT cơ sở, giá trị thật để đối với file
--   HỌC PHÍ: mã dòng cũ, ngày doanh số, môn, khối, loại (Mới / Tái tục), số tiền. Chỉ đọc, không ghi gì.
-- Ai gọi: chỉ Admin (quyền ADMIN · Xem); Admin phạm vi cơ sở chỉ đọc cơ sở mình. Vai khác bị chặn (HMT_KHONG_CO_QUYEN).
-- Trang: theo mã dòng cũ (legacy_ref, unique), keyset p_after; mỗi trang tối đa 500 dòng như hàm đối soát mig 870, 985.
-- Không chép sang mã băm (mig 941): hàm này dành cho người có quyền xem bảng (RLS mig 934 đã cho Admin đọc thẳng), trả giá trị như màn.
-- Chỉ mục: không thêm. legacy_revenue có unique (legacy_ref) và chỉ mục (branch_id, revenue_on); lọc cơ sở rồi sắp theo legacy_ref
--   trên tập của một cơ sở (vài nghìn dòng).

select set_config('hmt.migration', 'on', false);

-- Làm gì: một trang dòng doanh số lịch sử của cơ sở. Đầu vào: mã cơ sở (CS4), mã dòng cũ cuối của trang trước (null = trang đầu), cỡ trang.
-- Kết quả: {rows: [{ma_dong_cu, ngay, mon, khoi, loai, so_tien}], last: mã dòng cũ cuối trang, more: còn trang sau, total: số dòng của cơ sở}.
-- Luật: quyền Admin; phạm vi cơ sở; cơ sở phải có (docs/spec/04 mục 14, Q-116 doanh số lịch sử).
create or replace function app.legacy_revenue_rows(p_branch_code text, p_after text default null, p_limit integer default 500) -- allow-number: trần trang như mig 870
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branch uuid;
  v_limit integer := least(greatest(coalesce(p_limit, 500), 1), 500); -- allow-number: trần trang như mig 870
  v_rows jsonb;
  v_last text;
  v_more boolean;
  v_total bigint;
begin
  -- Luật quyền: chỉ Admin.
  if not app.has_permission('ADMIN', 'XEM') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ quản trị viên xem từng dòng doanh số lịch sử.');
  end if;
  -- Luật cơ sở: mã phải có.
  select id into v_branch from app.branch where code = upper(btrim(coalesce(p_branch_code, '')));
  if v_branch is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy cơ sở.');
  end if;
  -- Luật phạm vi: quản trị phạm vi cơ sở chỉ đọc cơ sở mình.
  if not app.can_see_branch('ADMIN', 'XEM', v_branch) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn chỉ xem doanh số lịch sử của cơ sở mình.');
  end if;

  select count(*) into v_total from app.legacy_revenue r where r.branch_id = v_branch;

  -- Trang theo mã dòng cũ: lấy dư một dòng để biết còn trang sau.
  with page as (
    select r.legacy_ref, r.revenue_on, r.subject_code, r.grade_code, r.sale_kind, r.amount,
           row_number() over (order by r.legacy_ref) rn
      from app.legacy_revenue r
     where r.branch_id = v_branch
       and (p_after is null or r.legacy_ref > p_after)
     order by r.legacy_ref
     limit v_limit + 1)
  select coalesce(jsonb_agg(jsonb_build_object(
           'ma_dong_cu', p.legacy_ref,
           'ngay', p.revenue_on,
           'mon', p.subject_code,
           'khoi', p.grade_code,
           -- Loại ghi chữ như màn báo cáo (mã MOI / TAI_TUC của mig 934).
           'loai', case p.sale_kind when 'MOI' then 'Mới' else 'Tái tục' end,
           'so_tien', p.amount) order by p.legacy_ref) filter (where p.rn <= v_limit), '[]'::jsonb),
         max(p.legacy_ref) filter (where p.rn <= v_limit),
         count(*) > v_limit
    into v_rows, v_last, v_more
    from page p;

  return jsonb_build_object('rows', v_rows, 'last', v_last, 'more', coalesce(v_more, false), 'total', v_total);
end;
$$;
comment on function app.legacy_revenue_rows(text, text, integer) is 'Mig 1083: từng dòng doanh số lịch sử (legacy_revenue) của một cơ sở, chỉ Admin, chỉ đọc; để đối từng dòng với file HỌC PHÍ.';
revoke execute on function app.legacy_revenue_rows(text, text, integer) from public, anon;
grant execute on function app.legacy_revenue_rows(text, text, integer) to authenticated;

select set_config('hmt.migration', '', false);
