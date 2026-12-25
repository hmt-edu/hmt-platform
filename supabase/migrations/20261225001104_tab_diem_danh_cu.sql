-- Migration 1104 (Code F, Chat cấp 12:16 25/12/2026): tab «Điểm danh cũ» của hồ sơ học sinh (khung SOI2_KH05_diem_danh_cu, Q-196).
-- Làm gì:
--   (1) hai tham số: ký hiệu tính Có mặt (mặc định X) và ký hiệu tính Nghỉ (mặc định P,KP) của tệp điểm danh cũ;
--   (2) app.legacy_attendance_state(ký hiệu): CO_MAT | NGHI | null (ký hiệu khác giữ nguyên chữ, không tính vào tổng);
--   (3) app.student_legacy_attendance_tab: đọc cho tab, có lọc Tháng (cả hai bảng) và Môn (chỉ bảng Lớp riêng),
--       hai bảng phân trang riêng, tổng tách Lớp riêng / Lớp chung (Chat 12:16 mục 3: không cộng lẫn).
-- Quyền như app.student_legacy_attendance (mig 1102): nhân sự có STUDENT · Xem Toàn hệ thống, hoặc Cơ sở theo cơ sở HIỆN TẠI của học sinh.
-- Không trừ giờ, không vào tiền, báo cáo. Bảng app.legacy_attendance_history giữ nguyên. SQL động: không.

select set_config('hmt.migration', 'on', false);

-- (1) Tham số. Không ghi đè theo cơ sở (tệp cũ dùng chung một bộ ký hiệu).
insert into app.setting_def
  (key, name, value_type, unit, min_value, max_value, value, allow_branch_override, module, legacy_ref, description)
values
  ('legacy_attendance_present_symbols', 'Ký hiệu điểm danh cũ tính Có mặt', 'TEXT', null, null, null, 'X', false, 'ADMIN', null,
   'Ký hiệu trong tệp điểm danh của hệ thống cũ được hiện là «Có mặt» và cộng vào số buổi có mặt ở tab Điểm danh cũ của hồ sơ học sinh. Cách nhau bằng dấu phẩy, không phân biệt hoa thường.'),
  ('legacy_attendance_absent_symbols', 'Ký hiệu điểm danh cũ tính Nghỉ', 'TEXT', null, null, null, 'P,KP', false, 'ADMIN', null,
   'Ký hiệu trong tệp điểm danh của hệ thống cũ được hiện là «Nghỉ (ký hiệu)» và cộng vào số buổi nghỉ ở tab Điểm danh cũ. Cách nhau bằng dấu phẩy, không phân biệt hoa thường. Ký hiệu không nằm ở hai tham số này hiện nguyên chữ và không tính vào tổng.')
on conflict (key) do nothing;

-- (2) Trạng thái của một ký hiệu cũ. Ai gọi: hàm đọc tab (không cấp cho người dùng).
-- Đầu vào: ký hiệu như trong tệp. Kết quả: CO_MAT, NGHI, hoặc null khi không thuộc hai tham số.
-- Luật: so không phân biệt hoa thường, bỏ khoảng trắng; ký hiệu nằm ở cả hai tham số thì tính Có mặt.
create or replace function app.legacy_attendance_state(p_symbol text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case
           when upper(btrim(p_symbol)) = any (array(select upper(btrim(x))
                                                     from unnest(string_to_array(coalesce(app.get_setting('legacy_attendance_present_symbols'), ''), ',')) x
                                                    where btrim(x) <> '')) then 'CO_MAT'
           when upper(btrim(p_symbol)) = any (array(select upper(btrim(x))
                                                     from unnest(string_to_array(coalesce(app.get_setting('legacy_attendance_absent_symbols'), ''), ',')) x
                                                    where btrim(x) <> '')) then 'NGHI'
         end;
$$;
revoke execute on function app.legacy_attendance_state(text) from public, anon, authenticated;

-- (3) Đọc cho tab Điểm danh cũ.
-- Ai gọi: như app.student_legacy_attendance (mig 1102). Giáo viên (Được phân công), phụ huynh, học sinh: chặn.
-- Đầu vào: p_student_id; p_month (ngày bất kỳ trong tháng, null = tất cả tháng, lọc cả hai bảng); p_subject (mã Môn, null = tất cả,
--   chỉ lọc bảng Lớp riêng); p_private_limit/offset, p_shared_limit/offset: phân trang từng bảng (mặc định, tối đa theo tham số danh sách).
-- Kết quả: {first_month, kinds {private, shared}, months[], subjects[{code, name}],
--   totals_all {private {present, absent}, shared {present, absent}}, totals_filtered (cùng dạng, theo bộ lọc),
--   private {total, rows[{id, session_date, start_time, subject_code, subject_name, session_kind, teacher_text, class_name_legacy, symbol, state, note}]},
--   shared {total, rows[{id, year_month, class_name_legacy, present_count, absent_count}]}}.
--   Không trả mã học sinh cũ, tên tệp.
create or replace function app.student_legacy_attendance_tab(
  p_student_id uuid,
  p_month date default null,
  p_subject text default null,
  p_private_limit integer default null,
  p_private_offset integer default 0,
  p_shared_limit integer default null,
  p_shared_offset integer default 0)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_branch uuid;
  v_scope text := app.permission_scope('STUDENT', 'XEM');
  v_month date := date_trunc('month', p_month)::date;
  v_subject text := nullif(btrim(p_subject), '');
  v_default integer := app.get_setting_int('list_page_size_default');
  v_max integer := app.get_setting_int('list_page_size_max');
  v_p_limit integer;
  v_s_limit integer;
begin
  select branch_id into v_branch from app.student where id = p_student_id;
  if v_branch is null then
    perform app.raise_error('HMT_KHONG_TIM_THAY', 'Không tìm thấy học sinh.');
  end if;
  -- Luật quyền (Q-196, như mig 1102): chỉ nhân sự; Toàn hệ thống, hoặc Cơ sở theo cơ sở hiện tại của học sinh.
  --   Phạm vi rỗng (NULL) là chặn: coalesce để NULL không lọt qua câu if.
  if not coalesce(app.is_staff(), false)
     or not coalesce(v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and v_branch = any (app.my_branch_ids()::uuid[])), false) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem lịch sử điểm danh cũ của học sinh này.');
  end if;
  -- Luật phân trang: mỗi bảng mặc định và tối đa theo tham số danh sách.
  v_p_limit := least(greatest(coalesce(p_private_limit, v_default), 1), v_max);
  v_s_limit := least(greatest(coalesce(p_shared_limit, v_default), 1), v_max);

  return (
    with h as (
      select x.*, app.legacy_attendance_state(x.symbol) as state
        from app.legacy_attendance_history x
       where x.student_id = p_student_id
    ),
    -- Luật lọc: Tháng áp cho cả hai bảng; Môn chỉ áp cho Lớp riêng (Lớp chung không có cột môn).
    fp as (
      select * from h
       where h.record_kind = 'BUOI'
         and (v_month is null or date_trunc('month', h.session_date)::date = v_month)
         and (v_subject is null or h.subject_code = v_subject)
    ),
    fs as (
      select * from h
       where h.record_kind = 'THANG'
         and (v_month is null or h.year_month = v_month)
    )
    select jsonb_build_object(
      'first_month', (select min(date_trunc('month', h.occurred_on))::date from h),
      -- Số dòng mỗi loại trên mọi dòng của em: giao diện biết em có bảng Lớp riêng, Lớp chung hay không (khung _chi_lop_chung).
      'kinds', jsonb_build_object('private', (select count(*) from h where h.record_kind = 'BUOI'),
                                  'shared', (select count(*) from h where h.record_kind = 'THANG')),
      'months', (select coalesce(jsonb_agg(m order by m desc), '[]'::jsonb)
                   from (select distinct date_trunc('month', h.occurred_on)::date as m from h) t),
      'subjects', (select coalesce(jsonb_agg(jsonb_build_object('code', t.code, 'name', t.name) order by t.sort_order, t.name), '[]'::jsonb)
                     from (select distinct h.subject_code as code, coalesce(ci.name, h.subject_code) as name, ci.sort_order
                             from h left join app.catalog_item ci on ci.catalog_code = 'SUBJECT' and ci.code = h.subject_code
                            where h.record_kind = 'BUOI' and h.subject_code is not null) t),
      -- Tổng tách hai loại (Chat 12:16 mục 3): Lớp riêng đếm buổi theo ký hiệu; Lớp chung cộng số buổi đi, nghỉ của tháng.
      'totals_all', jsonb_build_object(
        'private', (select jsonb_build_object('present', count(*) filter (where h.state = 'CO_MAT'),
                                              'absent', count(*) filter (where h.state = 'NGHI'))
                      from h where h.record_kind = 'BUOI'),
        'shared', (select jsonb_build_object('present', coalesce(sum(h.present_count), 0), 'absent', coalesce(sum(h.absent_count), 0))
                     from h where h.record_kind = 'THANG')),
      'totals_filtered', jsonb_build_object(
        'private', (select jsonb_build_object('present', count(*) filter (where fp.state = 'CO_MAT'),
                                              'absent', count(*) filter (where fp.state = 'NGHI')) from fp),
        'shared', (select jsonb_build_object('present', coalesce(sum(fs.present_count), 0), 'absent', coalesce(sum(fs.absent_count), 0)) from fs)),
      'private', jsonb_build_object(
        'total', (select count(*) from fp),
        'rows', (select coalesce(jsonb_agg(to_jsonb(r) order by r.session_date desc, r.start_time desc nulls last, r.id), '[]'::jsonb)
                   from (select fp.id, fp.session_date, fp.start_time, fp.subject_code,
                                (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = fp.subject_code) as subject_name,
                                fp.session_kind, fp.teacher_text, fp.class_name_legacy, fp.symbol, fp.state, fp.note
                           from fp
                          order by fp.session_date desc, fp.start_time desc nulls last, fp.id
                          limit v_p_limit offset greatest(coalesce(p_private_offset, 0), 0)) r)),
      'shared', jsonb_build_object(
        'total', (select count(*) from fs),
        'rows', (select coalesce(jsonb_agg(to_jsonb(r) order by r.year_month desc, r.class_name_legacy, r.id), '[]'::jsonb)
                   from (select fs.id, fs.year_month, fs.class_name_legacy, fs.present_count, fs.absent_count
                           from fs
                          order by fs.year_month desc, fs.class_name_legacy, fs.id
                          limit v_s_limit offset greatest(coalesce(p_shared_offset, 0), 0)) r)))
  );
end;
$$;
revoke execute on function app.student_legacy_attendance_tab(uuid, date, text, integer, integer, integer, integer) from public, anon;
grant execute on function app.student_legacy_attendance_tab(uuid, date, text, integer, integer, integer, integer) to authenticated;

select set_config('hmt.migration', '', false);
