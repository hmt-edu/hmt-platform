-- Migration 1110 (code-b, 25/12/2026; Chat 15:41 cấp số): đọc doanh số cũ TỪNG DÒNG có lọc, để Quản trị đối sau nạp.
-- Làm gì: app.legacy_revenue_list trả từng dòng doanh số lịch sử (app.legacy_revenue, mig 934) theo cơ sở, tháng, em, loại; có tổng số dòng
--   và tổng tiền của bộ lọc; phân trang ở máy chủ. Chỉ đọc, không ghi gì.
-- Vì sao không dùng app.legacy_revenue_rows (mig 1083): hàm đó chỉ lọc cơ sở, trang theo mã dòng cũ (500 dòng), không trả em, không lọc tháng,
--   loại. Giữ nguyên hàm cũ (đang dùng để đối file HỌC PHÍ), thêm hàm này cho màn đối sau nạp.
-- Ai gọi: chỉ Quản trị (ADMIN · Xem); quản trị phạm vi cơ sở chỉ đọc cơ sở mình (như mig 1083). Vai khác bị chặn (HMT_KHONG_CO_QUYEN).
-- Chỉ mục: không thêm. legacy_revenue có (branch_id, revenue_on): lọc cơ sở + tháng đi thẳng chỉ mục; lọc em, loại trên tập một cơ sở một
--   tháng (vài trăm dòng).

select set_config('hmt.migration', 'on', false);

-- Đầu vào: mã cơ sở (bắt buộc), tháng (ngày bất kỳ trong tháng; null = mọi tháng), em (mã HS, mã cũ hoặc một phần tên; null = mọi em),
--   loại (MOI / TAI_TUC; null = cả hai), vị trí, số dòng (mặc định, tối đa theo list_page_size_default, list_page_size_max).
-- Kết quả: {total, tong_tien, rows:[{ma_dong_cu, ngay, hoc_sinh_ma, hoc_sinh_ten, mon, khoi, loai, so_tien}]}, sắp theo ngày rồi mã dòng cũ.
-- Luật: quyền Quản trị; phạm vi cơ sở; cơ sở phải có; loại phải đúng mã (docs/spec/04 mục 14, Q-116 doanh số lịch sử).
create or replace function app.legacy_revenue_list(p_branch_code text, p_month date default null, p_student text default null,
                                                   p_kind text default null, p_offset integer default 0, p_limit integer default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branch uuid;
  v_limit integer := least(coalesce(p_limit, app.get_setting_int('list_page_size_default')), app.get_setting_int('list_page_size_max'))::int;
  v_from date := date_trunc('month', p_month)::date;
  v_to date := (date_trunc('month', p_month) + interval '1 month')::date;
  v_student text := nullif(btrim(coalesce(p_student, '')), '');
  v_kind text := nullif(upper(btrim(coalesce(p_kind, ''))), '');
  v_total bigint;
  v_sum bigint;
  v_rows jsonb;
begin
  -- Luật quyền: chỉ Quản trị.
  if not coalesce(app.has_permission('ADMIN', 'XEM'), false) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ quản trị viên xem từng dòng doanh số lịch sử.');
  end if;
  -- Luật cơ sở: mã phải có.
  select id into v_branch from app.branch where code = upper(btrim(coalesce(p_branch_code, '')));
  if v_branch is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy cơ sở.');
  end if;
  -- Luật phạm vi: quản trị phạm vi cơ sở chỉ đọc cơ sở mình (NULL coi như không thấy).
  if not coalesce(app.can_see_branch('ADMIN', 'XEM', v_branch), false) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn chỉ xem doanh số lịch sử của cơ sở mình.');
  end if;
  -- Luật tham số: loại đúng mã; trang hợp lệ.
  if v_kind is not null and v_kind not in ('MOI', 'TAI_TUC') then
    perform app.raise_error('HMT_THAM_SO_SAI', 'Loại phải là Mới hoặc Tái tục.');
  end if;
  if v_limit < 1 or coalesce(p_offset, 0) < 0 then
    perform app.raise_error('HMT_THAM_SO_SAI', 'Vị trí hoặc số dòng không hợp lệ.');
  end if;

  -- Tổng của bộ lọc (để đối với file nguồn) và một trang dòng.
  with f as (
    select r.legacy_ref, r.revenue_on, r.subject_code, r.grade_code, r.sale_kind, r.amount, s.code as student_code, s.full_name
      from app.legacy_revenue r
      join app.student s on s.id = r.student_id
     where r.branch_id = v_branch
       and (p_month is null or (r.revenue_on >= v_from and r.revenue_on < v_to))
       and (v_kind is null or r.sale_kind = v_kind)
       and (v_student is null or s.code = upper(v_student) or s.legacy_ref = v_student
            or s.full_name ilike '%' || replace(replace(v_student, '%', '\%'), '_', '\_') || '%')
  ), page as (
    select * from f order by f.revenue_on, f.legacy_ref offset coalesce(p_offset, 0) limit v_limit
  )
  select (select count(*) from f), (select coalesce(sum(f.amount), 0) from f),
         coalesce((select jsonb_agg(jsonb_build_object(
                    'ma_dong_cu', p.legacy_ref, 'ngay', p.revenue_on, 'hoc_sinh_ma', p.student_code, 'hoc_sinh_ten', p.full_name,
                    'mon', p.subject_code, 'khoi', p.grade_code,
                    -- Loại ghi chữ như màn báo cáo (mã MOI / TAI_TUC của mig 934).
                    'loai', case p.sale_kind when 'MOI' then 'Mới' else 'Tái tục' end,
                    'so_tien', p.amount) order by p.revenue_on, p.legacy_ref) from page p), '[]'::jsonb)
    into v_total, v_sum, v_rows;

  return jsonb_build_object('total', v_total, 'tong_tien', v_sum, 'rows', v_rows);
end;
$$;
comment on function app.legacy_revenue_list(text, date, text, text, integer, integer) is
  'Mig 1110: từng dòng doanh số lịch sử có lọc cơ sở, tháng, em, loại, phân trang; chỉ Quản trị, chỉ đọc; để đối sau nạp.';
revoke execute on function app.legacy_revenue_list(text, date, text, text, integer, integer) from public, anon;
grant execute on function app.legacy_revenue_list(text, date, text, text, integer, integer) to authenticated;

select set_config('hmt.migration', '', false);
