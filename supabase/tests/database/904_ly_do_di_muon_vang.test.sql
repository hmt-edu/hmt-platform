-- Migration 904: lý do đi muộn, vắng do giáo viên chọn (R-DD-08, R-DD-05, R-HT-04, R-GV-08, R-GV-13, R-GV-23). Phần dựng như bài 872. Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create function pg_temp.claims(p_user uuid, p_aal text) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$
begin execute p_sql; end $$;
create function pg_temp.err(p_sql text) returns text language plpgsql as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return null;
exception when others then
  get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
  return case when v_hint like 'HMT\_%' then v_hint else v_state end;
end $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('gv1'), ('ta1'), ('gv2'), ('cskh1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p904.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, case u.key when 'ta1' then 'Lê Thu Hà (giả)' else 'Giả ' || u.key end, u.key || '@p904.hoamatoan.invalid',
       (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, case u.key when 'admin' then 'ADMIN' when 'ta1' then 'TA' when 'cskh1' then 'CSKH' else 'TEACHER' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;

-- Lớp (tạo bằng hàm nghiệp vụ, bắt đầu 2 tuần sau để không sinh buổi trong quá khứ), rồi chèn buổi và dòng điểm danh thẳng bằng quyền cao.
create temp table cl (id uuid);
grant all on cl to public;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
insert into cl select (app.create_class(jsonb_build_object('branch_id', (select id from app.branch where code = 'CS1'), 'year_code', '2627',
  'subject_code', 'TOAN', 'grade_code', 'K08', 'class_type_code', 'CB', 'level_code', 'A', 'max_students', 0,
  'start_date', (date_trunc('week', current_date) + interval '14 days')::date, 'total_sessions', 5,
  'slots', jsonb_build_array(jsonb_build_object('weekday', 1, 'start_time', '18:00', 'end_time', '19:30', 'repeat_weeks', 1,
     'first_date', (date_trunc('week', current_date) + interval '14 days')::date, 'teacher_id', pg_temp.uid('gv1'))))) ->> 'id')::uuid;
reset role;
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PH904A', 'Phụ huynh giả S05', '0900109041', (select id from app.branch where code = 'CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HS904' || n, (select id from app.parent where code = 'PH904A'), 'Em giả 904 ' || n, 2012, (select id from app.branch where code = 'CS1') from generate_series(1, 3) n$$);
-- p_start, p_end: giờ buổi; ba buổi cùng ngày cùng người dạy nên để giờ khác nhau (808: tránh trùng giờ giáo viên).
create function pg_temp.mk(p_no integer, p_status text, p_type text, p_start time default '18:00', p_end time default '19:30') returns uuid language plpgsql security definer as $$
declare v_id uuid;
begin
  insert into app.class_session (class_id, branch_id, session_no, session_date, start_time, end_time, teacher_id, assistant_id, status_code, type_code)
  values ((select id from cl), (select id from app.branch where code = 'CS1'), p_no, current_date - 1, p_start, p_end, pg_temp.uid('gv1'), pg_temp.uid('ta1'), p_status, p_type)
  returning id into v_id;
  return v_id;
end $$;
create temp table se (key text primary key, id uuid);
grant all on se to public;
select pg_temp.sudo($$insert into se values ('chot', pg_temp.mk(101, 'DA_CHOT', 'CHINH')), ('nhap', pg_temp.mk(102, 'NHAP', 'CHINH', '14:00', '15:30')), ('done', pg_temp.mk(103, 'DONE', 'CHINH', '16:00', '17:30'))$$);
create function pg_temp.sid(p_key text) returns uuid language sql stable as $$ select id from se where key = p_key $$;
create function pg_temp.stid(p_n integer) returns uuid language sql stable security definer as $$ select id from app.student where code = 'HS904' || p_n $$;
-- Dòng điểm danh: buổi chốt và buổi done có em 1, 2, 3 (em 3 là học thử); buổi nháp chưa có dòng.
select pg_temp.sudo($$insert into app.session_attendance (session_id, class_id, branch_id, student_id, is_trial)
  select pg_temp.sid(k), (select id from cl), (select id from app.branch where code = 'CS1'), pg_temp.stid(n), n = 3
    from unnest(array['chot', 'done']) k, generate_series(1, 3) n$$);
create function pg_temp.marked(p_n integer) returns text language sql stable security definer as $$
  select teacher_marked_at::text from app.session_attendance where session_id = pg_temp.sid('chot') and student_id = pg_temp.stid(p_n) $$;
create function pg_temp.status(p_n integer) returns text language sql stable security definer as $$
  select teacher_status_code from app.session_attendance where session_id = pg_temp.sid('chot') and student_id = pg_temp.stid(p_n) $$;

grant execute on all functions in schema pg_temp to public;


create function pg_temp.ghi(p_n integer, p_extra jsonb, p_key text default 'chot') returns integer language sql as $$
  select app.set_attendance_teacher_note(pg_temp.sid(p_key), jsonb_build_array(jsonb_build_object('student_id', pg_temp.stid(p_n)) || p_extra)) $$;
create function pg_temp.loi(p_n integer, p_extra jsonb, p_key text default 'chot') returns text language sql as $$
  select pg_temp.err(format('select pg_temp.ghi(%s, %L, %L)', p_n, p_extra, p_key)) $$;
create function pg_temp.diem(p_n integer, p_status text) returns integer language sql as $$
  select app.set_attendance_teacher(pg_temp.sid('chot'), jsonb_build_array(jsonb_build_object('student_id', pg_temp.stid(p_n), 'status_code', p_status))) $$;
-- «mã lý do|ghi chú» đang lưu.
create function pg_temp.luu(p_n integer) returns text language sql stable security definer as $$
  select coalesce(teacher_reason_code, '-') || '|' || coalesce(teacher_note, '-') from app.session_attendance
   where session_id = pg_temp.sid('chot') and student_id = pg_temp.stid(p_n) $$;
create function pg_temp.em(p_n integer) returns jsonb language sql as $$
  select x from jsonb_array_elements(app.teacher_attendance_sheet(pg_temp.sid('chot')) -> 'students') x where x ->> 'student_id' = pg_temp.stid(p_n)::text $$;
grant execute on all functions in schema pg_temp to public;

-- ---------- Danh mục ----------
select is((select string_agg(name, ', ' order by sort_order) from app.catalog_item where catalog_code = 'ATTENDANCE_ABSENCE_REASON' and is_active),
  'Tan học muộn, Tắc đường, Ốm, Việc gia đình, Thi ở trường, Khác', 'Danh mục lý do đi muộn, vắng: sáu mục (chờ Q-56)');
select is((select string_agg(code, ',') from app.catalog_item where catalog_code = 'ATTENDANCE_ABSENCE_REASON' and requires_note), 'KHAC',
  'R-HT-04: chỉ «Khác» bắt buộc ghi chú');

-- ---------- Giáo viên của buổi ----------
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select is(jsonb_array_length(app.teacher_attendance_sheet(pg_temp.sid('chot')) -> 'reasons'), 6, 'Bảng điểm danh trả sáu lý do để chọn');
select is(jsonb_array_length(app.teacher_attendance_sheet(pg_temp.sid('nhap')) -> 'reasons'), 6, 'Buổi Nháp vẫn trả danh sách lý do');
select is(app.teacher_attendance_sheet(pg_temp.sid('chot')) ->> 'ops_synced_at', null, 'Vận hành chưa tích ô nào: không có giờ đồng bộ');
select is(pg_temp.loi(1, '{"reason_code": "OM"}'), 'HMT_LY_DO_SAI_TRANG_THAI', 'R-DD-08: em chưa điểm danh thì chưa chọn lý do được');
select pg_temp.diem(1, 'CO_MAT');
select is(pg_temp.loi(1, '{"reason_code": "OM"}'), 'HMT_LY_DO_SAI_TRANG_THAI', 'R-DD-08: em Có mặt không có lý do');
select pg_temp.diem(1, 'DI_MUON');
select is(pg_temp.ghi(1, '{"reason_code": "TAC_DUONG"}'), 1, 'R-DD-08: em Đi muộn chọn được lý do, không cần ghi chú');
select is(pg_temp.luu(1), 'TAC_DUONG|-', 'Lý do đã lưu');
select is(pg_temp.em(1) ->> 'teacher_reason_name', 'Tắc đường', 'Bảng điểm danh trả tên lý do');
select is(pg_temp.ghi(1, '{"note": "Muộn 10 phút"}'), 1, 'Chỉ gửi ghi chú (giao diện bản cũ)');
select is(pg_temp.luu(1), 'TAC_DUONG|Muộn 10 phút', 'Chỉ gửi ghi chú thì lý do giữ nguyên');
select is(pg_temp.ghi(1, '{"reason_code": "TAN_HOC_MUON"}'), 1, 'Chỉ gửi lý do');
select is(pg_temp.luu(1), 'TAN_HOC_MUON|Muộn 10 phút', 'Chỉ gửi lý do thì ghi chú giữ nguyên');

select pg_temp.diem(2, 'VANG_CO_PHEP');
select is(pg_temp.loi(2, '{"reason_code": "KHAC"}'), 'HMT_CAN_GHI_CHU', 'R-HT-04: «Khác» thiếu ghi chú bị chặn');
select is(pg_temp.loi(2, '{"reason_code": "KHAC", "note": "  "}'), 'HMT_CAN_GHI_CHU', 'R-HT-04: ghi chú toàn khoảng trắng vẫn là thiếu');
select is(pg_temp.ghi(2, '{"reason_code": "KHAC", "note": "Đi thi đấu"}'), 1, '«Khác» có ghi chú thì lưu được');
select is(pg_temp.loi(2, '{"note": ""}'), 'HMT_CAN_GHI_CHU', 'R-HT-04: đang là «Khác» thì không xoá riêng ghi chú');
select is(pg_temp.loi(2, '{"reason_code": "KHONG_CO_MA_NAY"}'), 'HMT_DANH_MUC_KHONG_CO', 'Mã không có trong danh mục bị chặn');
select is(pg_temp.ghi(2, '{"reason_code": "", "note": ""}'), 1, 'Bỏ chọn lý do: không bắt buộc');
select is(pg_temp.luu(2), '-|-', 'Đã xoá cả lý do và ghi chú');

-- Đổi trạng thái.
select pg_temp.diem(1, 'VANG_KHONG_PHEP');
select is(pg_temp.luu(1), 'TAN_HOC_MUON|Muộn 10 phút', 'Đi muộn đổi sang Vắng: giữ lý do');
select pg_temp.diem(1, 'CO_MAT');
select is(pg_temp.luu(1), '-|Muộn 10 phút', 'R-DD-08: về Có mặt thì bỏ lý do, giữ ghi chú');
select pg_temp.diem(1, 'DI_MUON');
select pg_temp.ghi(1, '{"reason_code": "TAC_DUONG"}');
select pg_temp.diem(1, null);
select is(pg_temp.luu(1), '-|Muộn 10 phút', 'R-DD-08: xoá điểm danh (Làm lại) thì bỏ lý do');

-- Buổi không cho sửa.
select is(pg_temp.loi(1, '{"reason_code": "OM"}', 'done'), 'HMT_BUOI_DA_DONE', 'R-GV-23: buổi Done không sửa lý do');
select is(pg_temp.loi(1, '{"reason_code": "OM"}', 'nhap'), 'HMT_BUOI_CHUA_CHOT', 'Buổi Nháp chưa chọn lý do được');
select is(pg_temp.err(format('update app.session_attendance set teacher_reason_code = %L where session_id = %L', 'OM', pg_temp.sid('chot'))), '42501',
  'Không ghi thẳng được cột lý do');

-- Mục đã Ngừng.
select pg_temp.diem(3, 'VANG_CO_PHEP');
select pg_temp.ghi(3, '{"reason_code": "OM"}');
reset role;
select pg_temp.sudo($$update app.catalog_item set is_active = false where catalog_code = 'ATTENDANCE_ABSENCE_REASON' and code = 'OM'$$);
set local role authenticated;
select is(jsonb_array_length(app.teacher_attendance_sheet(pg_temp.sid('chot')) -> 'reasons'), 5, 'Mục đã Ngừng không còn trong danh sách chọn');
select is(pg_temp.em(3) ->> 'teacher_reason_name', 'Ốm', 'Dòng cũ dùng mục đã Ngừng vẫn hiện đúng tên');
select is(pg_temp.ghi(3, '{"note": "Sốt"}'), 1, 'Dòng cũ dùng mục đã Ngừng vẫn sửa được ghi chú');
select pg_temp.diem(2, 'VANG_CO_PHEP');
select is(pg_temp.loi(2, '{"reason_code": "OM"}'), 'HMT_DANH_MUC_KHONG_CO', 'Không chọn mới mục đã Ngừng');
reset role;

-- ---------- Vận hành ----------
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
set local role authenticated;
select is((select x ->> 'teacher_reason_name' from jsonb_array_elements(app.attendance_board(jsonb_build_object('from', current_date - 1, 'to', current_date - 1)) -> 'rows') x
            where x ->> 'session_id' = pg_temp.sid('chot')::text and x ->> 'student_id' = pg_temp.stid(3)::text), 'Ốm',
  'R-DD-05: CSKH xem được lý do giáo viên chọn');
select isnt(pg_temp.loi(3, '{"reason_code": "TAC_DUONG"}'), null, 'R-DD-05: CSKH không sửa được lý do của giáo viên');
select app.set_attendance_ops(pg_temp.sid('chot'), jsonb_build_array(jsonb_build_object('student_id', pg_temp.stid(1), 'status_code', 'CO_MAT')));
reset role;

-- ---------- Giờ đồng bộ và người khác ----------
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select isnt(app.teacher_attendance_sheet(pg_temp.sid('chot')) ->> 'ops_synced_at', null, 'Vận hành đã tích: có giờ đồng bộ của buổi');
select ok(not (pg_temp.em(1) ?| array['ops_marked_at', 'ops_marked_by', 'ops_note', 'contact_reason_code']),
  'R-GV-13: không trả giờ, người ghi từng em, ghi chú và lý do liên hệ phụ huynh');
select is(pg_temp.err('select app.attendance_board()'), 'HMT_KHONG_CO_QUYEN', 'Giáo viên không gọi được bảng Điểm danh của CRM');
reset role;
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
set local role authenticated;
select is(pg_temp.loi(3, '{"reason_code": "TAC_DUONG"}'), 'HMT_KHONG_CO_QUYEN', 'R-GV-08: giáo viên không được phân công không ghi được lý do');
select is((select count(teacher_reason_code)::int from app.session_attendance where session_id = pg_temp.sid('chot')), 0, 'Giáo viên khác không đọc được lý do');
reset role;

select * from finish();
rollback;
