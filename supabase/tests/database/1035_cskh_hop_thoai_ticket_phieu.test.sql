-- Mig 1035 (thay 988) (Soi UX CSKH): lớp mới kèm lịch, giáo viên; xem trước hạn khi phân loại lại; người bị khiếu nại gồm giáo viên; người phụ trách theo đội. Dữ liệu giả. Phần dựng chép từ bài 226.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create function pg_temp.err(p_sql text) returns text language plpgsql as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return null;
exception when others then
  get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
  return case when v_hint like 'HMT\_%' then v_hint else v_state end;
end $$;
create function pg_temp.claims(p_user uuid, p_aal text) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$
begin execute p_sql; end $$;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('cskh5'), ('cskh1'), ('gv5'), ('gv5b'), ('qlcs5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p988.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p988.hoamatoan.invalid',
       (select id from app.branch where code = case when u.key = 'cskh1' then 'CS1' else 'CS5' end), false from u;
insert into app.user_role (user_id, role_code)
select id, case when key = 'admin' then 'ADMIN' when key like 'cskh%' then 'CSKH' when key like 'gv%' then 'TEACHER' else 'BRANCH_MANAGER' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PH98801', 'Phụ huynh giả ticket', '0900002001', (select id from app.branch where code = 'CS5'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  values ('HS98801', (select id from app.parent where code = 'PH98801'), 'Học sinh giả ticket', 2013, (select id from app.branch where code = 'CS5'))$$);
grant execute on all functions in schema pg_temp to public;

create function pg_temp.mk(p_type text, p_cat text, p_extra jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('ticket_type', p_type, 'branch_id', (select id from app.branch where code = 'CS5'), 'title', 'Tiêu đề giả', 'description', 'Mô tả giả',
    'channel_code', 'GOI_DIEN', 'category_code', p_cat, 'parent_id', (select id from app.parent where code = 'PH98801')) || p_extra $$;
grant execute on function pg_temp.mk(text, text, jsonb) to public;

select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'AFTERSALE', id, true from app.branch where code in ('CS5', 'CS1')
  on conflict (module_code, branch_id) do update set enabled = true$$);
set local role authenticated;
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
create temp table t1 (j jsonb);
grant all on t1 to public;
insert into t1 select app.create_ticket(pg_temp.mk('KN', 'KN_02_02'));

-- Ticket DN_04_01 (Cập nhật thông tin HS, PH) có học sinh; CSKH tạo.
create temp table pt1 (j jsonb);
grant all on pt1 to public;
insert into pt1 select app.create_ticket(pg_temp.mk('DN', 'DN_04_01', jsonb_build_object('student_id', (select id from app.student where code = 'HS98801'))));

-- Lớp đã duyệt ở CS5, giáo viên gv5 dạy 18:00–19:30 hằng tuần; học sinh đang học lớp này.
reset role;
select pg_temp.sudo($$insert into app.class (code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, start_date, total_sessions, status_code)
  select 'LOP98801', id, '2627', 'TOAN', 'K09', 'CB', 'A', current_date - 30, 40, 'DA_DUYET' from app.branch where code = 'CS5'$$);
select pg_temp.sudo($$insert into app.class_slot (class_id, branch_id, weekday, start_time, end_time, first_date, teacher_id)
  select c.id, c.branch_id, extract(isodow from current_date)::int, '18:00', '19:30', current_date, (select id from u where key = 'gv5') from app.class c where c.code = 'LOP98801'$$);
select pg_temp.sudo($$insert into app.enrollment (code, student_id, parent_id, branch_id, status_code, subject_code)
  select 'GD98801', s.id, s.parent_id, s.branch_id, 'DANG_HOC', 'TOAN' from app.student s where s.code = 'HS98801'$$);
select pg_temp.sudo($$insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date)
  select e.id, c.id, c.branch_id, current_date - 30 from app.enrollment e, app.class c where e.code = 'GD98801' and c.code = 'LOP98801'$$);
set local role authenticated;
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
create temp table kn (j jsonb);
grant all on kn to public;
insert into kn select app.create_ticket(pg_temp.mk('KN', 'KN_01_01', jsonb_build_object('student_id', (select id from app.student where code = 'HS98801'))));
create function pg_temp.kn() returns uuid language sql as $$ select (j ->> 'id')::uuid from kn $$;
grant execute on function pg_temp.kn() to public;

-- (1) Lớp mới kèm lịch, giáo viên.
select is((select c ->> 'teacher_names' from jsonb_array_elements(app.get_task_form_options(pg_temp.kn()) -> 'classes') c where c ->> 'code' = 'LOP98801'),
          'Giả gv5', '988: lớp mới trong hộp Tạo phiếu có tên giáo viên');
select ok((select c ->> 'schedule_text' from jsonb_array_elements(app.get_task_form_options(pg_temp.kn()) -> 'classes') c where c ->> 'code' = 'LOP98801') like '%18:00–19:30%',
          '988: lớp mới có lịch học');

-- (2) Xem trước hạn = hạn lưu thật.
select is(app.preview_ticket_reclass_due(pg_temp.kn(), 'KN', 'KN_01_01', (select priority_code from app.ticket where id = pg_temp.kn())) ->> 'resolve_due_at',
          to_jsonb((select resolve_due_at from app.ticket where id = pg_temp.kn())) #>> '{}', '988: giữ nguyên lựa chọn thì hạn xem trước bằng hạn hiện tại');
create temp table pv (j jsonb);
grant all on pv to public;
insert into pv select app.preview_ticket_reclass_due(pg_temp.kn(), 'KN', 'KN_01_01', 'KHAN');
select app.change_ticket_priority(pg_temp.kn(), 'KHAN');
select is((select (j ->> 'resolve_due_at')::timestamptz from pv), (select resolve_due_at from app.ticket where id = pg_temp.kn()),
          '988: hạn xử lý xem trước đúng bằng hạn sau khi đổi mức độ');
select is((select (j ->> 'response_due_at')::timestamptz from pv), (select response_due_at from app.ticket where id = pg_temp.kn()),
          '988: hạn phản hồi xem trước đúng bằng hạn sau khi đổi mức độ');
select is(app.preview_ticket_reclass_due(pg_temp.kn(), 'DN', 'KN_01_01', 'KHAN'), null, '988: nhóm con không thuộc loại thì không xem trước');

-- (3) Người bị khiếu nại gồm giáo viên, giáo viên của lớp học sinh xếp trước.
select is((select teaches_student from app.list_complaint_subjects(pg_temp.kn()) where id = pg_temp.uid('gv5')), true,
          '988: giáo viên dạy lớp của học sinh có trong danh sách người bị khiếu nại, đánh dấu dạy em');
select is((select id from app.list_complaint_subjects(pg_temp.kn()) limit 1), pg_temp.uid('gv5'), '988: giáo viên của lớp học sinh xếp đầu');
select ok(exists (select from app.list_complaint_subjects(pg_temp.kn()) where id = pg_temp.uid('cskh5')), '988: nhân viên văn phòng vẫn có');
select ok(not exists (select from app.list_complaint_subjects(pg_temp.kn()) where id = pg_temp.uid('cskh1')), '988: nhân sự cơ sở khác không có');
select lives_ok($$select app.update_ticket_complaint(pg_temp.kn(), jsonb_build_object('accused_user_id', pg_temp.uid('gv5')))$$,
                '988: lưu được giáo viên đã chọn làm người bị khiếu nại');

-- Tái hiện lỗi Tester bắt 23:05: hàm phải theo bản 863, 865 (thành viên cơ sở app.user_in_branch), không chỉ cơ sở chính.
reset role;
insert into app.branch_member (user_id, branch_id) select pg_temp.uid('cskh1'), id from app.branch where code = 'CS5';
set local role authenticated;
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
select ok(exists (select from app.list_complaint_subjects(pg_temp.kn()) where id = pg_temp.uid('cskh1')),
          '988: thành viên cơ sở (cơ sở chính khác) có trong danh sách người bị khiếu nại');
select ok(exists (select from app.list_ticket_assignees((select id from app.branch where code = 'CS5')) where id = pg_temp.uid('cskh1')),
          '988: thành viên cơ sở có trong danh sách người phụ trách (giữ luật bản 865)');
reset role;
update app.branch_member set is_active = false where user_id = pg_temp.uid('cskh1');
set local role authenticated;
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');

-- (4) Người phụ trách kèm mã vai trò; danh mục đội có vai trò.
select is((select role_codes from app.list_ticket_assignees((select id from app.branch where code = 'CS5')) where id = pg_temp.uid('cskh5')), array['CSKH'],
          '988: người phụ trách kèm mã vai trò');
reset role;
select is((select extra -> 'roles' from app.catalog_item where catalog_code = 'TICKET_TEAM' and code = 'KE_TOAN'), '["ACCOUNTANT"]'::jsonb,
          '988: đội Kế toán khai vai trò Kế toán');

-- Chặn.
select ok(not has_function_privilege('authenticated', 'app.ticket_reclass_due(app.ticket, text, text, text)', 'execute'), '988 chặn: không gọi thẳng hàm tính hạn');
set local role authenticated;
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select is(pg_temp.err($$select app.preview_ticket_reclass_due(pg_temp.kn(), 'KN', 'KN_01_01', 'THAP')$$), 'HMT_KHONG_CO_QUYEN', '988 chặn: CSKH cơ sở khác không xem trước hạn');
select is(pg_temp.err($$select * from app.list_complaint_subjects(pg_temp.kn())$$), 'HMT_KHONG_CO_QUYEN', '988 chặn: CSKH cơ sở khác không xem danh sách người bị khiếu nại');
select pg_temp.claims(pg_temp.uid('gv5'), 'aal1');
select is(pg_temp.err($$select * from app.list_complaint_subjects(pg_temp.kn())$$), 'HMT_KHONG_CO_QUYEN', '988 chặn: giáo viên không có quyền sửa ticket');
reset role;

select * from finish();
rollback;
