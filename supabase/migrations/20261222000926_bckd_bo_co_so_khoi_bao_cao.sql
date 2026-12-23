-- Migration 926 (Code E, Chat cấp 01:49 22/12/2026, mức CAO): báo cáo Khối Kinh doanh bỏ các cơ sở ở tham số bc_excluded_branches.
-- Anh Trường chốt 00:49 22/12: báo cáo KD không có Hội sở CS3. CS3 là cơ sở dạy học thường (R-V2-10, mig 064 bỏ cờ is_office), nên
-- không lọc được theo is_office; dùng tham số mới (luật Cấu hình: không viết cứng mã cơ sở).
--   (1) tham số bc_excluded_branches (TEXT, mã cơ sở cách nhau bằng dấu phẩy, mặc định «CS3»), phân hệ BAO_CAO;
--   (2) app.bckd_report_branches(): cơ sở đang dùng, không thuộc tham số, theo thứ tự cơ sở; không cấp cho ai;
--   (3) app.bckd_scope: phạm vi Toàn hệ thống lẫn Cơ sở đều bỏ các cơ sở này (Tổng quan không có cột, Chi tiết cơ sở chặn HMT_KHONG_CO_QUYEN);
--   (4) app.report_business: v_all (TB hệ thống của mig 917, 921, 924) = app.bckd_report_branches().
-- Quyền gốc giữ nguyên: người thuộc Hội sở có phạm vi Toàn hệ thống vẫn xem đủ cơ sở kinh doanh. Không đổi ma trận quyền, không đổi bảng.
-- Giới hạn (ghi PR): các số «hệ thống» của phần Tái tục, Lớp (mig 918, gọi hàm con với p_branches null) vẫn tính mọi cơ sở; đổi các hàm đó là PR riêng.
select set_config('hmt.migration', 'on', false);

-- (1) Tham số. Không ghi đè theo cơ sở (một danh sách chung).
insert into app.setting_def
  (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('bc_excluded_branches', 'Cơ sở không đưa vào báo cáo Khối Kinh doanh', 'TEXT', null, null, null, 'CS3', false, 'BAO_CAO', null,
   'Mã cơ sở cách nhau bằng dấu phẩy (ví dụ CS3); không bỏ cơ sở nào thì ghi KHONG. Các cơ sở này không có ở Tổng quan công ty, Chi tiết cơ sở, bộ lọc Cơ sở và trung bình hệ thống của báo cáo Khối Kinh doanh.')
on conflict (key) do nothing;

-- (2) Cơ sở trong báo cáo Khối Kinh doanh. Ai gọi: bckd_scope, report_business. Đầu vào: không. Kết quả: mảng id cơ sở theo thứ tự.
-- Luật: cơ sở đang dùng (is_active), mã không nằm trong tham số bc_excluded_branches (so không phân biệt hoa thường, bỏ khoảng trắng).
create or replace function app.bckd_report_branches()
returns uuid[]
language sql
stable
security definer
set search_path = ''
as $$
  select array(
    select b.id from app.branch b
     where b.is_active
       and upper(b.code) <> all (array(select upper(btrim(x))
                                         from unnest(string_to_array(coalesce(app.get_setting('bc_excluded_branches'), ''), ',')) x
                                        where btrim(x) <> ''))
     order by b.sort_order, b.code);
$$;
revoke execute on function app.bckd_report_branches() from public, anon, authenticated;

-- (3) app.bckd_scope: chép mig 917, thêm luật (3). Đầu vào, lỗi giữ nguyên.
create or replace function app.bckd_scope(p_tier text, p_branch uuid)
returns uuid[]
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text;
  v_all uuid[];
begin
  if p_tier not in ('T1', 'T2') or p_tier is null then
    perform app.raise_error('HMT_BAO_CAO_TANG_SAI', 'Loại báo cáo không hợp lệ: chọn Tổng quan công ty hoặc Chi tiết cơ sở.');
  end if;
  v_scope := app.permission_scope(case p_tier when 'T1' then 'BC_KD_TONG_QUAN' else 'BC_KD_CO_SO' end, 'XEM');

  -- Luật: chỉ hai phạm vi Toàn hệ thống và Cơ sở.
  if v_scope = 'TOAN_HE_THONG' then
    v_all := app.bckd_report_branches();
  elsif v_scope = 'CO_SO' then
    v_all := coalesce((select app.my_branch_ids()), '{}');
  else
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem báo cáo này.');
  end if;

  -- Luật mig 926 (anh Trường 00:49 22/12): báo cáo Khối Kinh doanh không có cơ sở ở tham số bc_excluded_branches (mặc định Hội sở CS3),
  -- kể cả với người thuộc phạm vi Cơ sở; giữ thứ tự cơ sở.
  v_all := array(select x.id from unnest(v_all) with ordinality as x(id, ord)
                  where x.id = any (app.bckd_report_branches()) order by x.ord);

  if p_tier = 'T1' then
    return v_all;
  end if;
  -- Luật: Chi tiết cơ sở phải chọn một cơ sở thuộc phạm vi.
  if p_branch is null then
    perform app.raise_error('HMT_BAO_CAO_THIEU_CO_SO', 'Chọn một cơ sở để xem Chi tiết cơ sở.');
  end if;
  if not (p_branch = any (v_all)) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn chỉ xem được số liệu của cơ sở mình.');
  end if;
  return array[p_branch];
end;
$$;
revoke execute on function app.bckd_scope(text, uuid) from public, anon, authenticated;

-- (4) app.report_business: chép mig 924, chỉ đổi v_all.
create or replace function app.report_business(p_tier text, p_section text, p_from date, p_to date, p_branch uuid default null,
                                               p_cmp text default 'prev', p_skip_imported boolean default false)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branches uuid[] := app.bckd_scope(p_tier, p_branch);
  v_all uuid[];
  v_cf date;
  v_ct date;
  v_days record;
  v_res jsonb;
begin
  -- Luật: khoảng ngày bắt buộc, ngày đến không trước ngày từ.
  if p_from is null or p_to is null or p_to < p_from then
    perform app.raise_error('HMT_BAO_CAO_KHOANG_NGAY_SAI', 'Khoảng ngày không hợp lệ: ngày đến phải sau hoặc bằng ngày từ.');
  end if;
  -- Luật: chỉ hai kiểu so sánh.
  if coalesce(p_cmp, 'prev') not in ('prev', 'yoy') then
    perform app.raise_error('HMT_BAO_CAO_SO_SANH_SAI', 'Kiểu so sánh không hợp lệ: chọn kỳ trước hoặc cùng kỳ năm trước.');
  end if;
  select r.cmp_from, r.cmp_to into v_cf, v_ct from app.bckd_compare_range(p_from, p_to, coalesce(p_cmp, 'prev')) r;
  select * into v_days from app.bckd_days(p_from, p_to);
  -- Luật mig 926: TB hệ thống chỉ tính cơ sở trong báo cáo Khối Kinh doanh (bỏ cơ sở ở tham số bc_excluded_branches).
  v_all := app.bckd_report_branches();

  -- Luật: bốn phần; TAI_TUC và LOP do mig 918 cung cấp (app.bckd_section_e).
  if p_section = 'KET_QUA' then
    v_res := app.bckd_section_ket_qua(p_tier, p_from, p_to, v_cf, v_ct, v_branches, v_all);
  elsif p_section = 'TUYEN_SINH' then
    v_res := app.bckd_section_tuyen_sinh(p_tier, p_from, p_to, v_cf, v_ct, v_branches, v_all, coalesce(p_skip_imported, false));
  elsif p_section in ('TAI_TUC', 'LOP') then
    if to_regprocedure('app.bckd_section_e(text, date, date, date, date, uuid[], uuid, text[])') is null then
      perform app.raise_error('HMT_BAO_CAO_PHAN_CHUA_CO', 'Phần báo cáo này chưa có số liệu.');
    end if;
    v_res := app.bckd_section_e(p_tier, p_from, p_to, v_cf, v_ct, v_branches, p_branch, array[p_section]);
  else
    perform app.raise_error('HMT_BAO_CAO_PHAN_SAI', 'Phần báo cáo không hợp lệ.');
  end if;

  -- Luật mig 921 (anh Trường, Chat 20:32 21/12): Tầng 1 mỗi chỉ số phải so được giữa các cơ sở; thêm số theo từng cơ sở.
  if p_tier = 'T1' then
    v_res := app.bckd_t1_enrich(p_section, v_res, p_from, p_to, v_cf, v_ct, v_branches, coalesce(p_skip_imported, false));
  else
    -- Luật mig 924 (việc 14.7 mục B): Tầng 2 thêm số theo bản mẫu.
    v_res := app.bckd_t2_enrich(p_section, v_res, p_from, p_to, v_cf, v_ct, v_branches, v_all);
  end if;

  return jsonb_build_object(
    'meta', jsonb_build_object(
      'tier', p_tier, 'section', p_section, 'from', p_from, 'to', p_to, 'cmp_from', v_cf, 'cmp_to', v_ct,
      'as_of', (now() at time zone 'Asia/Ho_Chi_Minh')::date, 'days_total', v_days.days_total, 'days_elapsed', v_days.days_elapsed,
      'branches', (select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'code', b.code, 'name', b.name) order by x.ord), '[]'::jsonb)
                     from unnest(v_branches) with ordinality as x(id, ord) join app.branch b on b.id = x.id),
      'notes', coalesce(v_res -> 'notes', '[]'::jsonb)),
    'metrics', v_res - 'notes');
end;
$$;
revoke execute on function app.report_business(text, text, date, date, uuid, text, boolean) from public, anon;
grant execute on function app.report_business(text, text, date, date, uuid, text, boolean) to authenticated;

select set_config('hmt.migration', '', false);
