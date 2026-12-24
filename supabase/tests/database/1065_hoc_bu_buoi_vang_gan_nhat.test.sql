-- Buổi vắng gần nhất từng em cho biểu mẫu học bù (migration 1065, Soi UX Đào tạo dòng 121).
-- Luật: vắng theo ô giáo viên (R-DD-02), bỏ buổi huỷ/đã thay và dòng đã loại; quyền SESSION · Tạo trong cơ sở của lớp. Dữ liệu giả.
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
create function pg_temp.uid(p_key text) returns uuid language plpgsql stable as $$ begin return (select id from pg_temp.u where key = p_key); end $$;
grant execute on all functions in schema pg_temp to public;

-- ---------- Người dùng giả ----------
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm1'), ('bm_khac');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p1065.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p1065.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('bm_khac', 'CS5')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('bm_khac', 'BRANCH_MANAGER')) as v (key, role) on v.key = u.key;

-- Bật phân hệ Vận hành lớp ở CS1 (CI mặc định tắt), như bài 181.
insert into app.feature_flag (module_code, branch_id, enabled)
select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS1'
on conflict (module_code, branch_id) do update set enabled = true;

-- Lớp thử riêng của bài (dữ liệu mẫu CI không có lớp): CS1, ca thứ Hai, giáo viên bm1; duyệt thì sinh 4 buổi.
create temp table k (class_id uuid, branch_id uuid);
grant all on k to public;
create function pg_temp.mkclass() returns void language plpgsql as $$
declare v jsonb; v_mon date := (date_trunc('week', current_date) + interval '14 days')::date;
begin
  v := app.create_class(jsonb_build_object('branch_id', (select id from app.branch where code = 'CS1'), 'year_code', '2627', 'subject_code', 'TOAN',
    'grade_code', 'K09', 'class_type_code', 'CB', 'level_code', 'A', 'max_students', 5, 'start_date', v_mon, 'total_sessions', 4,
    'slots', jsonb_build_array(jsonb_build_object('weekday', 1, 'start_time', '18:00', 'end_time', '19:30', 'repeat_weeks', 1,
                                                  'first_date', v_mon, 'teacher_id', pg_temp.uid('bm1')))));
  perform app.transition_class((v ->> 'id')::uuid, 'DA_TRINH');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_XAC_NHAN');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_DUYET');
  insert into pg_temp.k select (v ->> 'id')::uuid, (select id from app.branch where code = 'CS1');
end $$;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.mkclass();
reset role;

-- Ba em giả; buổi 1..4 theo ngày. Em 1 vắng buổi 1 và 3 (có phép, không phép); em 2 vắng buổi 2 nhưng buổi 2 bị huỷ,
-- và vắng buổi 4 nhưng dòng đã loại; em 3 chỉ có mặt. Ô vận hành ghi vắng nhưng ô giáo viên có mặt thì không tính.
insert into app.parent (code, full_name, phone, branch_id) values ('PH1065', 'Phụ huynh giả 1065', '0900106501', (select branch_id from k));
insert into app.student (code, parent_id, full_name, birth_year, branch_id)
select 'HS1065' || n, (select id from app.parent where code = 'PH1065'), 'Em giả 1065 ' || n, 2012, (select branch_id from k) from generate_series(1, 3) n;
create temp table ss as select id, session_date, row_number() over (order by session_date) as no from app.class_session where class_id = (select class_id from k);
grant select on ss to public;
create function pg_temp.st(n int) returns uuid language sql stable as $$ select id from app.student where code = 'HS1065' || n $$;
create function pg_temp.ses(n int) returns uuid language sql stable as $$ select id from pg_temp.ss where no = n $$;
grant execute on all functions in schema pg_temp to public;
insert into app.session_attendance (session_id, class_id, branch_id, student_id, is_active, teacher_status_code, ops_status_code)
values (pg_temp.ses(1), (select class_id from k), (select branch_id from k), pg_temp.st(1), true, 'VANG_CO_PHEP', null),
       (pg_temp.ses(3), (select class_id from k), (select branch_id from k), pg_temp.st(1), true, 'VANG_KHONG_PHEP', null),
       (pg_temp.ses(2), (select class_id from k), (select branch_id from k), pg_temp.st(2), true, 'VANG_CO_PHEP', null),
       (pg_temp.ses(4), (select class_id from k), (select branch_id from k), pg_temp.st(2), false, 'VANG_CO_PHEP', null),
       (pg_temp.ses(1), (select class_id from k), (select branch_id from k), pg_temp.st(3), true, 'CO_MAT', 'VANG_CO_PHEP');
update app.class_session set status_code = 'HUY_KHONG_PHI' where id = pg_temp.ses(2);

create temp table r (v jsonb);
grant all on r to public;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
insert into r select app.class_last_absences((select class_id from k));

select is(jsonb_array_length((select v from r)), 1, 'Chỉ em có buổi vắng tính được mới có dòng');
select is((select v from r) -> 0 ->> 'student_id', pg_temp.st(1)::text, 'Em vắng hai buổi có dòng');
select is(((select v from r) -> 0 ->> 'session_date')::date, (select session_date from ss where no = 3), 'Lấy buổi vắng gần nhất (buổi 3, không phải buổi 1)');
select ok(not exists (select from jsonb_array_elements((select v from r)) x where x ->> 'student_id' = pg_temp.st(2)::text),
  'Buổi huỷ và dòng điểm danh đã loại không tính là vắng');
select ok(not exists (select from jsonb_array_elements((select v from r)) x where x ->> 'student_id' = pg_temp.st(3)::text),
  'Ô giáo viên có mặt thì không tính vắng dù ô vận hành ghi vắng (R-DD-02)');

-- ---- Bị chặn ----
select is(pg_temp.err(format('select app.class_last_absences(%L)', gen_random_uuid())), 'HMT_KHONG_TIM_THAY', 'Lớp không có thật thì báo không tìm thấy');
select pg_temp.claims(pg_temp.uid('bm_khac'), 'aal1');
select is(pg_temp.err(format('select app.class_last_absences(%L)', (select class_id from k))), 'HMT_KHONG_CO_QUYEN', 'Trưởng cơ sở khác không xem được lớp CS1');

select * from finish();
rollback;
