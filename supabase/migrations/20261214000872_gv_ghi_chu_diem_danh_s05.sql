-- S05 (Code C, 14/12/2026, Chat giao 11:20, anh chốt 11:32): hai ô ghi chú ở bảng điểm danh của giáo viên.
-- Luật: R-DD-05 (giáo viên thấy phía vận hành, chỉ xem; không thấy cột Liên hệ phụ huynh; mỗi bên chỉ sửa cột của mình), R-GV-13 (không lộ thông tin phụ huynh),
-- R-GV-08 (chỉ người được phân công), R-GV-23 (Done rồi thì giáo viên không sửa).
-- Làm gì:
--   1. Cột mới app.session_attendance.teacher_note: ghi chú của giáo viên cho từng em trong buổi (giáo viên sửa).
--   2. Cột mới app.session_attendance.ops_visible_note: «Ghi chú gửi giáo viên» do vận hành nhập, giáo viên chỉ xem.
--      KHÔNG phải ops_note: ops_note đi kèm lý do liên hệ phụ huynh nên vẫn ẩn với giáo viên (mig 763).
--   3. Hàm app.set_attendance_teacher_note, app.set_attendance_ops_visible_note: mỗi bên ghi cột của mình.
--   4. app.teacher_attendance_sheet trả thêm ops_visible_note và teacher_note (chép bản 20261130000734, chỉ thêm hai khoá).
-- Chỉ mục: không thêm, hai cột chỉ đọc theo buổi qua chỉ mục buổi sẵn có của session_attendance.

alter table app.session_attendance
  add column teacher_note text check (teacher_note is null or btrim(teacher_note) <> ''),
  add column ops_visible_note text check (ops_visible_note is null or btrim(ops_visible_note) <> '');
comment on column app.session_attendance.teacher_note is 'Ghi chú của giáo viên cho em trong buổi (S05, R-DD-05). Giáo viên sửa; vận hành chỉ xem.';
comment on column app.session_attendance.ops_visible_note is 'Ghi chú gửi giáo viên do vận hành nhập (S05, R-DD-05). Giáo viên chỉ xem. Khác ops_note (ẩn với giáo viên).';

-- Mig 763 cấp quyền đọc theo cột: cấp thêm hai cột mới (được phép đọc).
grant select (teacher_note, ops_visible_note) on app.session_attendance to authenticated;

-- app.set_attendance_teacher_note(buổi, [{student_id, note}]): giáo viên (hoặc trợ giảng, hoặc nhập thay) ghi ghi chú từng em.
-- Luật R-DD-05: chỉ cột của giáo viên; R-GV-23: buổi Done thì chặn; điểm danh chỉ có khi buổi Đã chốt. note rỗng = xoá ghi chú.
create or replace function app.set_attendance_teacher_note(p_session_id uuid, p_entries jsonb)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  e jsonb;
  v_note text;
  v_n integer := 0;
begin
  s := app.assert_session_access(p_session_id, 'ATTENDANCE', 'SUA');
  perform app.assert_teacher_or_proxy(s);
  if s.status_code = 'DONE' then
    perform app.raise_error('HMT_BUOI_DA_DONE', 'Buổi đã Done: giáo viên không sửa ghi chú. Nhờ quản lý cơ sở sửa kèm lý do.');
  end if;
  if s.status_code <> 'DA_CHOT' then
    perform app.raise_error('HMT_BUOI_CHUA_CHOT', 'Buổi chưa chốt danh sách nên chưa ghi chú được.');
  end if;
  for e in select * from jsonb_array_elements(coalesce(p_entries, '[]'::jsonb)) loop
    v_note := nullif(btrim(coalesce(e ->> 'note', '')), '');
    if char_length(coalesce(v_note, '')) > 500 then -- allow-number: giới hạn độ dài một ghi chú
      perform app.raise_error('HMT_GHI_CHU_QUA_DAI', 'Ghi chú tối đa 500 ký tự.');
    end if;
    update app.session_attendance set teacher_note = v_note
     where session_id = p_session_id and student_id = (e ->> 'student_id')::uuid and is_active;
    if not found then
      perform app.raise_error('HMT_EM_KHONG_TRONG_DANH_SACH', 'Có em không nằm trong danh sách buổi này.');
    end if;
    v_n := v_n + 1;
  end loop;
  return v_n;
end;
$$;
revoke all on function app.set_attendance_teacher_note(uuid, jsonb) from public, anon;
grant execute on function app.set_attendance_teacher_note(uuid, jsonb) to authenticated;

-- app.set_attendance_ops_visible_note(buổi, [{student_id, note}]): vận hành ghi «Ghi chú gửi giáo viên».
-- Luật R-DD-05: chỉ cột của vận hành, cùng quyền với app.set_attendance_ops (Điểm danh · Sửa, phạm vi rộng hơn giáo viên); giáo viên không gọi được.
create or replace function app.set_attendance_ops_visible_note(p_session_id uuid, p_entries jsonb)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  e jsonb;
  v_note text;
  v_n integer := 0;
begin
  s := app.assert_session_access(p_session_id, 'ATTENDANCE', 'SUA', true);
  if s.status_code <> 'DA_CHOT' then
    perform app.raise_error('HMT_BUOI_CHUA_CHOT', 'Chỉ ghi ghi chú gửi giáo viên khi buổi Đã chốt, chưa Done.');
  end if;
  for e in select * from jsonb_array_elements(coalesce(p_entries, '[]'::jsonb)) loop
    v_note := nullif(btrim(coalesce(e ->> 'note', '')), '');
    if char_length(coalesce(v_note, '')) > 500 then -- allow-number: giới hạn độ dài một ghi chú
      perform app.raise_error('HMT_GHI_CHU_QUA_DAI', 'Ghi chú tối đa 500 ký tự.');
    end if;
    update app.session_attendance set ops_visible_note = v_note
     where session_id = p_session_id and student_id = (e ->> 'student_id')::uuid and is_active;
    if not found then
      perform app.raise_error('HMT_EM_KHONG_TRONG_DANH_SACH', 'Có em không nằm trong danh sách buổi này.');
    end if;
    v_n := v_n + 1;
  end loop;
  return v_n;
end;
$$;
revoke all on function app.set_attendance_ops_visible_note(uuid, jsonb) from public, anon;
grant execute on function app.set_attendance_ops_visible_note(uuid, jsonb) to authenticated;

-- app.teacher_attendance_sheet(buổi): chép bản 20261130000734, thêm hai khoá ops_visible_note, teacher_note trong mỗi em.
create or replace function app.teacher_attendance_sheet(p_session_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  s app.class_session;
  v_session jsonb;
  v_statuses jsonb;
begin
  -- Luật R-GV-08, R-GV-13: chỉ người được phân công vào buổi (hoặc người có quyền rộng hơn) xem được.
  s := app.assert_session_access(p_session_id, 'ATTENDANCE', 'XEM');

  select jsonb_build_object(
           'id', s.id, 'status_code', s.status_code, 'type_code', s.type_code, 'session_no', s.session_no,
           'session_date', s.session_date, 'start_time', to_char(s.start_time, 'HH24:MI'), 'end_time', to_char(s.end_time, 'HH24:MI'),
           'class_code', c.code, 'subject_name', sub.name, 'class_type_name', ct.name, 'level_name', lv.name)
    into v_session
    from app.class c
    join app.catalog_item sub on sub.catalog_code = c.subject_catalog and sub.code = c.subject_code
    join app.catalog_item ct on ct.catalog_code = c.class_type_catalog and ct.code = c.class_type_code
    left join app.catalog_item lv on lv.catalog_code = c.level_catalog and lv.code = c.level_code
   where c.id = s.class_id;

  -- Luật R-DD-01: các trạng thái lấy từ danh mục (đổi tên được), không viết cứng ở giao diện.
  select coalesce(jsonb_agg(jsonb_build_object('code', ci.code, 'name', ci.name) order by ci.sort_order), '[]'::jsonb) into v_statuses
    from app.catalog_item ci where ci.catalog_code = 'ATTENDANCE_STATUS' and ci.is_active;

  -- Luật R-GIO-08: chưa Đã chốt thì chưa có danh sách.
  if s.status_code not in ('DA_CHOT', 'DONE') then
    return jsonb_build_object('session', v_session, 'statuses', v_statuses, 'listed', false, 'students', '[]'::jsonb);
  end if;

  return jsonb_build_object('session', v_session, 'statuses', v_statuses, 'listed', true, 'students', coalesce((
    select jsonb_agg(jsonb_build_object(
             'student_id', st.id, 'student_code', st.code, 'full_name', st.full_name, 'is_trial', sa.is_trial,
             -- Luật R-DD-05: ô phía vận hành chỉ để xem; giáo viên không ghi được (R-DD-02, R-DD-03).
             'ops_status_code', sa.ops_status_code,
             -- Luật R-DD-05: «Ghi chú gửi giáo viên» của vận hành (chỉ xem) và ghi chú của chính giáo viên. KHÔNG trả ops_note, contact_reason_code (R-GV-13).
             'ops_visible_note', sa.ops_visible_note, 'teacher_note', sa.teacher_note,
             'teacher_status_code', sa.teacher_status_code, 'teacher_marked_at', sa.teacher_marked_at,
             'has_review', exists (select from app.session_review_score sc where sc.attendance_id = sa.id and sc.state = 'DA_DANH_GIA')
                           or exists (select from app.exam_score es where es.attendance_id = sa.id and es.graded))
           order by st.full_name, st.id)
      from app.session_attendance sa
      join app.student st on st.id = sa.student_id
     where sa.session_id = s.id and sa.is_active), '[]'::jsonb));
end;
$$;
