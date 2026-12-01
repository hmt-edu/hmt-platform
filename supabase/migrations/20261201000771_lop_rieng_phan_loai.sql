-- Mig 771 (anh Trường 01/12 10:45, 11:24 «Cần nha»): lớp riêng CŨNG chia Cơ bản / Nâng cao.
-- Cách gọn trước demo, CHỈ THÊM: «Hình thức tổ chức» Lớp riêng vẫn là class_type_code = 'LR' (mã lớp, ràng buộc trình độ,
-- 7 hàm đang kiểm 'LR' KHÔNG đổi); thêm cột private_type_code giữ Cơ bản/Nâng cao của lớp riêng.
-- Lớp riêng đã có: đặt mặc định Cơ bản (anh: «để mặc định Cơ bản + Lớp riêng», staging là dữ liệu demo).
-- Hàm đổi: app.create_class (bản 589) nhận private_type_code; app.get_class_record (bản 689) trả private_type_code/_name.
-- Không sửa app.save_class_info: như Phân loại, trường này đặt lúc tạo lớp (biểu mẫu sửa lớp khoá ô).

alter table app.class add column if not exists private_type_code text;
alter table app.class add constraint class_private_type_code_check
  check (private_type_code is null or (class_type_code = 'LR' and private_type_code in ('CB', 'NC')));
comment on column app.class.private_type_code is 'Phân loại Cơ bản (CB) hoặc Nâng cao (NC) của lớp riêng (class_type_code = LR); lớp chung để trống.';

update app.class set private_type_code = 'CB' where class_type_code = 'LR' and private_type_code is null;

create or replace function app.create_class(p_data jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_branch uuid := (p_data ->> 'branch_id')::uuid;
  v_branch_code text;
  v_code text;
  v_id uuid;
  v_start date := (p_data ->> 'start_date')::date;
  v_slots jsonb;
  v_group app.class_group;
  v_cskh uuid := nullif(p_data ->> 'cskh_id', '')::uuid;
  v_mode text := coalesce(nullif(p_data ->> 'delivery_mode_code', ''), 'OFF');
begin
  perform app.assert_can('CLASS', 'TAO', v_branch);
  perform app.require_feature('VAN_HANH_LOP', v_branch);
  if v_start is null or coalesce((p_data ->> 'total_sessions')::integer, 0) <= 0 then
    perform app.raise_error('HMT_LOP_THIEU_THONG_TIN', 'Lớp cần ngày khai giảng và số buổi lớn hơn 0.');
  end if;
  -- Luật R-LOP-14 (anh uỷ quyền Chat 20/11): kiểm môn theo khối khi tạo lớp, sau tham số class_subject_grade_check_enabled (mặc định TẮT, Admin bật khi go-live).
  -- Khối từ algebra_geometry_split_grade trở lên không tạo lớp chung TOAN (đã tách Đại, Hình); khối dưới không tạo DAI, HINH. Lớp riêng (LR) được miễn (spec 02: loại lớp riêng).
  if app.get_setting_bool('class_subject_grade_check_enabled', v_branch) and p_data ->> 'class_type_code' is distinct from 'LR' then
    if substring(p_data ->> 'grade_code' from 2)::integer >= app.get_setting_int('algebra_geometry_split_grade', v_branch) -- allow-number: vị trí ký tự thứ hai trong mã khối KNN, không phải số nghiệp vụ
       and p_data ->> 'subject_code' = 'TOAN' then
      perform app.raise_error('HMT_LOP_MON_SAI_KHOI', 'Từ khối này Toán đã tách thành Đại số và Hình học: không tạo lớp chung Toán (trừ lớp riêng).');
    end if;
    if substring(p_data ->> 'grade_code' from 2)::integer < app.get_setting_int('algebra_geometry_split_grade', v_branch) -- allow-number: vị trí ký tự thứ hai trong mã khối KNN, không phải số nghiệp vụ
       and p_data ->> 'subject_code' in ('DAI', 'HINH') then
      perform app.raise_error('HMT_LOP_MON_SAI_KHOI', 'Khối này chưa tách Đại số, Hình học: không tạo lớp Đại số hoặc Hình học (trừ lớp riêng).');
    end if;
  end if;
  -- Hình thức học của lớp (Offline, Online, OMO): phải là mã đang dùng trong danh mục CLASS_DELIVERY.
  perform app.assert_catalog_code_active('CLASS_DELIVERY', v_mode);
  select code into v_branch_code from app.branch where id = v_branch;
  v_code := app.issue_class_code(v_branch_code, p_data ->> 'year_code', p_data ->> 'subject_code', p_data ->> 'grade_code',
                                 p_data ->> 'class_type_code', nullif(p_data ->> 'level_code', ''));
  -- Luật R-LOP-14: nhóm lớp cùng cơ sở, cùng khối, mỗi môn một lớp, chỉ môn DAI và HINH.
  if nullif(p_data ->> 'group_id', '') is not null then
    select * into v_group from app.class_group where id = (p_data ->> 'group_id')::uuid;
    if v_group.id is null or v_group.branch_id <> v_branch or v_group.grade_code <> p_data ->> 'grade_code'
       or p_data ->> 'subject_code' not in ('DAI', 'HINH') then
      perform app.raise_error('HMT_LOP_NHOM_SAI', 'Nhóm lớp phải cùng cơ sở, cùng khối và chỉ gồm lớp Đại hoặc Hình.');
    end if;
    if exists (select from app.class where group_id = v_group.id and subject_code = p_data ->> 'subject_code' and status_code <> 'HUY') then
      perform app.raise_error('HMT_LOP_NHOM_TRUNG_MON', 'Nhóm lớp này đã có một lớp cùng môn.');
    end if;
  end if;
  v_slots := app.class_normalize_slots(v_branch, v_start, coalesce(p_data -> 'slots', '[]'::jsonb));
  insert into app.class (code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, max_students,
                         start_date, total_sessions, curriculum_ref, start_lesson, cskh_id, group_id, legacy_ref, delivery_mode_code,
                         private_type_code)
  values (v_code, v_branch, p_data ->> 'year_code', p_data ->> 'subject_code', p_data ->> 'grade_code', p_data ->> 'class_type_code',
          nullif(p_data ->> 'level_code', ''), coalesce((p_data ->> 'max_students')::integer, 0), v_start,
          (p_data ->> 'total_sessions')::integer, nullif(p_data ->> 'curriculum_ref', ''), nullif(p_data ->> 'start_lesson', ''),
          v_cskh, nullif(p_data ->> 'group_id', '')::uuid, nullif(p_data ->> 'legacy_ref', ''), v_mode,
          -- Mig 771: phân loại Cơ bản/Nâng cao của lớp riêng (chỉ lớp LR; lớp chung bỏ qua trường này).
          case when p_data ->> 'class_type_code' = 'LR' then nullif(p_data ->> 'private_type_code', '') end)
  returning id into v_id;
  perform app.class_replace_slots(v_id, v_branch, v_slots);
  perform app.class_add_event(v_id, 'TAO', null, 'NHAP');
  return jsonb_build_object('id', v_id, 'code', v_code, 'warnings', '[]'::jsonb);
end;
$$;

create or replace function app.get_class_record(p_class_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_scope text := app.permission_scope('CLASS', 'XEM');
  c app.class;
begin
  select * into c from app.class where id = p_class_id;
  if c.id is null
     or v_scope is null
     or (v_scope = 'CO_SO' and c.branch_id is distinct from app.current_branch_id())
     or (v_scope = 'DUOC_PHAN_CONG' and not app.is_assigned_to_class(c.id)) then
    perform app.raise_error('HMT_KHONG_CO_QUYEN', 'Bạn không có quyền xem lớp này hoặc lớp không tồn tại.');
  end if;
  return jsonb_build_object(
    'id', c.id, 'code', c.code, 'legacy_ref', c.legacy_ref,
    'branch_code', (select b.code from app.branch b where b.id = c.branch_id), 'branch_id', c.branch_id,
    'year_code', c.year_code,
    'delivery_mode_code', c.delivery_mode_code,
    'delivery_mode_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_DELIVERY' and ci.code = c.delivery_mode_code),
    'subject_code', c.subject_code, 'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = c.subject_code),
    'grade_code', c.grade_code,
    'class_type_code', c.class_type_code, 'class_type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_TYPE' and ci.code = c.class_type_code),
    -- Mig 771: lớp riêng cũng có Cơ bản/Nâng cao (anh Trường 01/12).
    'private_type_code', c.private_type_code,
    'private_type_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_TYPE' and ci.code = c.private_type_code),
    'level_code', c.level_code, 'level_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'LEVEL' and ci.code = c.level_code),
    'status_code', c.status_code, 'status_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_STATUS' and ci.code = c.status_code),
    'operating_status', app.class_operating_status(c.id),
    'max_students', c.max_students, 'seats_left', app.class_seats_left(c.id),
    'start_date', c.start_date, 'total_sessions', c.total_sessions, 'expected_end_date', c.expected_end_date,
    'curriculum_ref', c.curriculum_ref, 'start_lesson', c.start_lesson, 'cskh_id', c.cskh_id, 'group_id', c.group_id,
    'group_name', (select cg.display_name from app.class_group cg where cg.id = c.group_id),
    'slots', coalesce((select jsonb_agg(jsonb_build_object(
               'id', sl.id, 'weekday', sl.weekday, 'start_time', sl.start_time, 'end_time', sl.end_time,
               'repeat_weeks', sl.repeat_weeks, 'first_date', sl.first_date,
               'teacher_id', sl.teacher_id, 'assistant_id', sl.assistant_id, 'room_id', sl.room_id,
               'teacher_name', app.staff_display_name(sl.teacher_id), 'assistant_name', app.staff_display_name(sl.assistant_id),
               'room_name', (select r.name from app.room r where r.id = sl.room_id)) order by sl.weekday, sl.start_time)
               from app.class_slot sl where sl.class_id = c.id and sl.is_active), '[]'::jsonb),
    'students', coalesce((select jsonb_agg(jsonb_build_object(
               'enrollment_id', e.id, 'enrollment_code', e.code, 'student_id', st.id, 'student_code', st.code, 'full_name', st.full_name,
               'start_date', ec.start_date, 'enrollment_status', e.status_code, 'hours_left', app.enrollment_hours_balance(e.id)) order by st.full_name, st.id)
               from app.enrollment_class ec join app.enrollment e on e.id = ec.enrollment_id join app.student st on st.id = e.student_id
              where ec.class_id = c.id and ec.end_date is null), '[]'::jsonb),
    'session_counts', coalesce((select jsonb_object_agg(x.status_code, x.n) from (
               select s.status_code, count(*) as n from app.class_session s where s.class_id = c.id and s.status_code <> 'DA_THAY' group by s.status_code) x), '{}'::jsonb),
    'sessions', coalesce((select jsonb_agg(jsonb_build_object(
               'id', y.id, 'session_no', y.session_no, 'session_date', y.session_date, 'start_time', y.start_time, 'end_time', y.end_time,
               'status_code', y.status_code, 'type_code', y.type_code, 'teacher_name', app.staff_display_name(y.teacher_id)) order by y.session_date, y.start_time)
               from (select * from app.class_session s where s.class_id = c.id and s.status_code <> 'DA_THAY'
                      order by s.session_date desc, s.start_time desc limit 100) y), '[]'::jsonb), -- allow-number: tối đa 100 buổi hiện trên hồ sơ lớp
    'clash_warnings', app.class_clash_warnings(c.id),
    -- LOP-02 (canvas 9933): «Lớp còn lại của nhóm» = các lớp KHÁC cùng nhóm lớp (R-LOP-14), mỗi lớp độc lập; chỉ liệt kê lớp người xem được (RLS theo cơ sở như danh sách).
    'group_classes', coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'code', o.code,
                                  'subject_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'SUBJECT' and ci.code = o.subject_code),
                                  'status_code', o.status_code,
                                  'status_name', (select ci.name from app.catalog_item ci where ci.catalog_code = 'CLASS_STATUS' and ci.code = o.status_code),
                                  'teacher_names', (select string_agg(distinct app.staff_display_name(sl.teacher_id), ', ') from app.class_slot sl
                                                     where sl.class_id = o.id and sl.is_active and sl.teacher_id is not null)) order by o.code)
                                 from app.class o
                                where c.group_id is not null and o.group_id = c.group_id and o.id <> c.id
                                  and (v_scope = 'TOAN_HE_THONG' or (v_scope = 'CO_SO' and o.branch_id = app.current_branch_id())
                                       or (v_scope = 'DUOC_PHAN_CONG' and app.is_assigned_to_class(o.id)))), '[]'::jsonb),
    'events', coalesce((select jsonb_agg(jsonb_build_object('event_code', z.event_code, 'created_at', z.created_at, 'note', z.note,
               'actor_name', app.staff_display_name(z.created_by)) order by z.created_at desc)
               from (select * from app.class_event ev where ev.class_id = c.id order by ev.created_at desc limit 20) z), '[]'::jsonb)); -- allow-number: 20 sự kiện mới nhất
end;
$$;
