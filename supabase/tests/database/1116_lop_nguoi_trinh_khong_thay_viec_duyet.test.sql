-- Migration 1116: người trình lớp không thấy lớp của mình ở «Việc chờ tôi duyệt» (nên không nhận thông báo chờ duyệt), hồ sơ lớp trả
-- self_approval_blocked cho menu Hành động. Cùng điều kiện luật 973: trừ Admin, trừ khi cơ sở bật class_self_approval_allowed. Dữ liệu giả.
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

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('gv1'), ('bm1'), ('bm1b');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d1116.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d1116.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, case u.key when 'admin' then 'ADMIN' when 'gv1' then 'TEACHER' else 'BRANCH_MANAGER' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);
-- Tham số mặc định Không (seed local/CI bật Có cho bài cũ): đặt lại Không để thử luật.
update app.setting_def set value = 'false' where key = 'class_self_approval_allowed';
delete from app.setting_branch where setting_key = 'class_self_approval_allowed';

create temp table c (key text primary key, id uuid);
grant all on c to public;
create function pg_temp.c(p_key text) returns uuid language sql stable as $$ select id from c where key = p_key $$;
create function pg_temp.mkc(p_key text, p_wd integer) returns void language plpgsql as $$
begin
  insert into c select p_key, (app.create_class(jsonb_build_object('branch_id', (select id from app.branch where code = 'CS1'), 'year_code', '2627',
    'subject_code', 'TOAN', 'grade_code', 'K08', 'class_type_code', 'CB', 'level_code', 'A', 'max_students', 0,
    'start_date', (date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh')::date) + interval '21 days')::date, 'total_sessions', 2,
    'slots', jsonb_build_array(jsonb_build_object('weekday', p_wd, 'start_time', '08:00', 'end_time', '09:30', 'repeat_weeks', 1,
       'first_date', (date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh')::date) + interval '21 days')::date + (p_wd - 1), 'teacher_id', pg_temp.uid('gv1'))))) ->> 'id')::uuid;
end $$;
-- Lớp x có trong «Việc chờ tôi duyệt» của người đang đăng nhập không.
-- my_approval_items không cấp cho authenticated (gọi qua hàm danh sách): đọc bằng security definer, auth.uid() vẫn là người đang đăng nhập.
create function pg_temp.thay(p_key text) returns boolean language sql stable security definer as $$
  select exists (select from app.my_approval_items() i where i.kind = 'LOP' and i.ref_id = pg_temp.c(p_key)) $$;
create function pg_temp.co(p_key text) returns boolean language sql stable as $$
  select (app.get_class_record(pg_temp.c(p_key)) ->> 'self_approval_blocked')::boolean $$;
grant execute on all functions in schema pg_temp to public;

-- bm1 tạo và trình lớp x (Đã trình, chờ Xác nhận).
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
set local role authenticated;
select pg_temp.mkc('x', 2);
select app.transition_class(pg_temp.c('x'), 'DA_TRINH');
select is(pg_temp.thay('x'), false, '1116 chặn: người trình không thấy lớp mình trình ở Việc chờ tôi duyệt');
select is(pg_temp.co('x'), true, '1116: hồ sơ lớp báo người trình bị chặn tự xác nhận (menu bỏ Xác nhận)');
reset role;

-- Người duyệt khác của cơ sở thấy lớp, không bị chặn.
select pg_temp.claims(pg_temp.uid('bm1b'), 'aal1');
set local role authenticated;
select is(pg_temp.thay('x'), true, '1116: người duyệt khác của cơ sở thấy lớp chờ xác nhận');
select is(pg_temp.co('x'), false, '1116: người duyệt khác không bị chặn');
select app.transition_class(pg_temp.c('x'), 'DA_XAC_NHAN');
reset role;

-- Đã xác nhận, chờ Duyệt: người trình vẫn không thấy.
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
set local role authenticated;
select is(pg_temp.thay('x'), false, '1116 chặn: người trình không thấy lớp mình ở bước Duyệt');
reset role;

-- Admin (cả khi chính Admin trình): thấy và không bị chặn.
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
select is(pg_temp.thay('x'), true, '1116: Admin thấy lớp chờ duyệt');
select pg_temp.mkc('a', 3);
select app.transition_class(pg_temp.c('a'), 'DA_TRINH');
select is(pg_temp.thay('a'), true, '1116: Admin trình lớp vẫn thấy lớp của mình (luật 973 cho Admin tự duyệt)');
select is(pg_temp.co('a'), false, '1116: Admin không bị chặn tự duyệt');
reset role;

-- Cơ sở bật tham số: người trình thấy lớp mình và không bị chặn.
insert into app.setting_branch (setting_key, branch_id, value) select 'class_self_approval_allowed', id, 'true' from app.branch where code = 'CS1'
  on conflict (setting_key, branch_id) do update set value = 'true';
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
set local role authenticated;
select is(pg_temp.thay('x'), true, '1116: cơ sở bật tham số thì người trình thấy lớp mình');
select is(pg_temp.co('x'), false, '1116: cơ sở bật tham số thì người trình không bị chặn');
reset role;

-- Thân hàm giữ các bản vá trước (1080: planned_teacher_name; 1013: expected_end_date).
select ok(pg_get_functiondef('app.get_class_record(uuid)'::regprocedure) like '%planned_teacher_name%'
          and pg_get_functiondef('app.get_class_record(uuid)'::regprocedure) like '%expected_end_date%', '1116 giữ bản vá 1013, 1080 của hồ sơ lớp');

select * from finish();
rollback;
