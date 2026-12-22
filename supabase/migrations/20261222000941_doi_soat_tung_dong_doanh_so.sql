-- Migration 941 (việc 16.7 phần sau, Chat 13:17 22/12): thêm loại doanh_so vào đối soát từng dòng (mig 935), sau khi bảng
-- app.legacy_revenue (mig 934, doanh số lịch sử) đã gộp.
-- Làm gì:
--   (1) app.legacy_fp_doanh_so: mỗi dòng app.legacy_revenue của cơ sở một dòng {ref: băm legacy_ref (mã dòng cũ ma_dong_cu), h: {trường: [mã băm]}}.
--       Trường (Chat 11:40): so_tien (amount, kiểu số), ngay (revenue_on, kiểu ngày), loai (sale_kind; nhận cả mã MOI/TAI_TUC và chữ Mới/Tái tục).
--   (2) app.legacy_row_fingerprints: chép nguyên bản mig 935, chỉ thêm loại doanh_so vào luật loại và vào phần ghép trang.
-- Quyền, phạm vi, môi trường, muối: giữ nguyên mig 935. Hàm con thu quyền như các hàm con khác.
-- Chỉ mục: không thêm. legacy_revenue có chỉ mục (branch_id, revenue_on) của mig 934; trang lọc branch_id rồi sắp theo mã băm như bốn loại kia.

select set_config('hmt.migration', 'on', false);

create or replace function app.legacy_fp_doanh_so(p_branch uuid, p_salt text, p_after text, p_limit integer)
returns table (ref text, h jsonb)
language sql
stable
set search_path = ''
as $$
  select r.k, jsonb_build_object(
           'so_tien', app.legacy_hset(p_salt, 'so_tien', 'so', array[r.amount::text]),
           'ngay', app.legacy_hset(p_salt, 'ngay', 'ngay', array[r.revenue_on::text]),
           -- Loại: file nạp ghi mã (MOI, TAI_TUC); nhận thêm chữ hiển thị để file gốc ghi «Mới», «Tái tục» cũng khớp.
           'loai', app.legacy_hset(p_salt, 'loai', 'chu',
                     case r.sale_kind when 'MOI' then array['MOI', 'Mới'] else array['TAI_TUC', 'Tái tục'] end))
    from (select x.*, app.legacy_hash(p_salt, 'ref', x.legacy_ref) k from app.legacy_revenue x
           where x.branch_id = p_branch
             and (p_after is null or app.legacy_hash(p_salt, 'ref', x.legacy_ref) > p_after)
           order by k limit p_limit) r
   order by r.k
$$;

-- Hàm chính (gọi qua rpc). Trả {kind, co_so, rows: [{ref: băm mã cũ, h: {trường: [mã băm]}}], next_after, con_nua} (cùng kiểu trang mig 870).
create or replace function app.legacy_row_fingerprints(
  p_kind text, p_branch_code text, p_salt text, p_after text default null, p_limit integer default 500) -- allow-number: trần trang như mig 870
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_kind text := lower(btrim(coalesce(p_kind, '')));
  v_branch uuid;
  v_limit integer := least(greatest(coalesce(p_limit, 500), 1), 500); -- allow-number: trần trang như mig 870
  v_rows jsonb;
  v_last text;
  v_more boolean;
begin
  -- Luật quyền: chỉ Admin.
  if not app.has_permission('ADMIN', 'XEM') then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Chỉ quản trị viên xuất mã băm đối soát.');
  end if;
  select id into v_branch from app.branch where code = upper(btrim(coalesce(p_branch_code, '')));
  if v_branch is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy cơ sở.');
  end if;
  -- Luật phạm vi: quản trị phạm vi cơ sở chỉ lấy mã băm của cơ sở mình.
  if not app.can_see_branch('ADMIN', 'XEM', v_branch) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn chỉ xuất mã băm đối soát của cơ sở mình.');
  end if;
  -- Luật môi trường: staging, hoặc tham số cho phép bật.
  if not coalesce((select e.env_code = 'STAGING' from app.deployment_env e), false)
     and not coalesce(app.get_setting('legacy_fingerprint_enabled', null)::boolean, false) then
    perform app.raise_error('HMT_DOI_SOAT_CHUA_BAT', 'Chưa bật đối soát từng dòng trên môi trường này (tham số legacy_fingerprint_enabled).');
  end if;
  -- Luật loại.
  if v_kind not in ('hoc_sinh', 'lop', 'ghi_danh', 'co_hoi', 'doanh_so') then
    perform app.raise_error('HMT_NAP_LOAI_SAI', 'Loại phải là hoc_sinh, lop, ghi_danh, co_hoi hoặc doanh_so.');
  end if;
  -- Luật muối.
  if p_salt is null or char_length(p_salt) < 16 then -- allow-number: độ dài tối thiểu của muối
    perform app.raise_error('HMT_NAP_SO_SAI', 'Cần chuỗi muối từ 16 ký tự để băm.');
  end if;

  -- Trang theo mã băm mã cũ: mỗi hàm con chỉ băm từng trường cho đúng các dòng của trang (tránh băm cả cơ sở mỗi lần gọi).
  with page as (
    select * from app.legacy_fp_hoc_sinh(v_branch, p_salt, p_after, v_limit + 1) where v_kind = 'hoc_sinh'
    union all select * from app.legacy_fp_lop(v_branch, p_salt, p_after, v_limit + 1) where v_kind = 'lop'
    union all select * from app.legacy_fp_ghi_danh(v_branch, p_salt, p_after, v_limit + 1) where v_kind = 'ghi_danh'
    union all select * from app.legacy_fp_co_hoi(v_branch, p_salt, p_after, v_limit + 1) where v_kind = 'co_hoi'
    union all select * from app.legacy_fp_doanh_so(v_branch, p_salt, p_after, v_limit + 1) where v_kind = 'doanh_so'),
  numbered as (
    select page.ref k, page.h, row_number() over (order by page.ref) rn from page)
  select coalesce(jsonb_agg(jsonb_build_object('ref', k, 'h', h) order by k) filter (where rn <= v_limit), '[]'::jsonb),
         max(k) filter (where rn <= v_limit), count(*) > v_limit
    into v_rows, v_last, v_more
    from numbered;

  return jsonb_build_object('kind', v_kind, 'co_so', upper(btrim(p_branch_code)), 'rows', v_rows,
                            'next_after', case when v_more then v_last end, 'con_nua', v_more);
end;
$$;

revoke execute on function app.legacy_fp_doanh_so(uuid, text, text, integer), app.legacy_row_fingerprints(text, text, text, text, integer)
  from public, anon, authenticated;
grant execute on function app.legacy_row_fingerprints(text, text, text, text, integer) to authenticated;

select set_config('hmt.migration', '', false);
