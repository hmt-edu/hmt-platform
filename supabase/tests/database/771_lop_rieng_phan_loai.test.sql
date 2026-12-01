-- Mig 771 (anh Trường 01/12): lớp riêng cũng chia Cơ bản / Nâng cao. Cột app.class.private_type_code (CB/NC, chỉ khi class_type_code = LR);
-- app.create_class nhận trường này, app.get_class_record trả về. Lớp chung bỏ qua trường. Dữ liệu giả.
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
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm1'), ('gv1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d771.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d771.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('gv1', 'TEACHER')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code in ('CS1', 'CS5')
  on conflict (module_code, branch_id) do update set enabled = true$$);
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
create function pg_temp.first() returns date language sql stable as $$ select (date_trunc('week', current_date) + interval '14 days')::date $$;
create temp table cl (key text primary key, id uuid);
grant all on cl to public;
create function pg_temp.c(p_key text) returns uuid language sql stable as $$ select id from cl where key = p_key $$;
create function pg_temp.mk(p_type text, p_private text) returns uuid language plpgsql as $$
declare v jsonb;
begin
  v := app.create_class(jsonb_build_object('branch_id', pg_temp.cs('CS1'), 'year_code', '2627', 'subject_code', 'TOAN', 'grade_code', 'K08',
    'class_type_code', p_type, 'level_code', case when p_type = 'LR' then null else 'A' end, 'private_type_code', p_private,
    'max_students', 0, 'start_date', pg_temp.first(), 'total_sessions', 4,
    'slots', jsonb_build_array(jsonb_build_object('weekday', 1, 'start_time', '18:00', 'end_time', '19:30', 'repeat_weeks', 1,
                                                  'first_date', pg_temp.first(), 'teacher_id', pg_temp.uid('gv1')))));
  return (v ->> 'id')::uuid;
end $$;
create function pg_temp.col(p_key text) returns text language sql stable security definer as $$
  select private_type_code from app.class where id = (select id from cl where key = p_key) $$;
-- Ghi thẳng cột bằng quyền chủ để thử ràng buộc bảng.
create function pg_temp.setpriv(p_key text, p_val text) returns void language plpgsql security definer as $$
begin
  update app.class set private_type_code = p_val where id = (select id from cl where key = p_key);
end $$;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');

-- Lớp riêng Nâng cao: lưu NC; hồ sơ lớp trả mã và tên; hình thức tổ chức vẫn LR, không trình độ.
insert into cl values ('rieng_nc', pg_temp.mk('LR', 'NC'));
select is(pg_temp.col('rieng_nc'), 'NC', 'lớp riêng lưu phân loại Nâng cao');
select is(app.get_class_record(pg_temp.c('rieng_nc')) ->> 'private_type_code', 'NC', 'get_class_record trả private_type_code');
select is(app.get_class_record(pg_temp.c('rieng_nc')) ->> 'private_type_name', 'Nâng cao', 'get_class_record trả tên phân loại');
select is(app.get_class_record(pg_temp.c('rieng_nc')) ->> 'class_type_code', 'LR', 'hình thức tổ chức vẫn là lớp riêng (LR)');
select is(app.get_class_record(pg_temp.c('rieng_nc')) ->> 'level_code', null, 'lớp riêng vẫn không có trình độ');

-- Lớp riêng Cơ bản.
insert into cl values ('rieng_cb', pg_temp.mk('LR', 'CB'));
select is(pg_temp.col('rieng_cb'), 'CB', 'lớp riêng lưu phân loại Cơ bản');

-- Lớp chung gửi kèm trường này thì bỏ qua.
insert into cl values ('chung', pg_temp.mk('NC', 'CB'));
select is(pg_temp.col('chung'), null, 'lớp chung không lưu private_type_code');
select is(app.get_class_record(pg_temp.c('chung')) ->> 'private_type_code', null, 'lớp chung trả private_type_code rỗng');

-- Lớp riêng không gửi trường (nơi khác tạo lớp, vd. nạp dữ liệu) vẫn tạo được, để trống.
insert into cl values ('rieng_trong', pg_temp.mk('LR', null));
select is(pg_temp.col('rieng_trong'), null, 'lớp riêng không gửi phân loại vẫn tạo được');

-- Ràng buộc bảng: chỉ CB/NC, và chỉ với lớp riêng; giá trị lạ khi tạo cũng bị chặn.
select is(pg_temp.err($$select pg_temp.setpriv('rieng_cb', 'LR')$$), '23514', 'private_type_code chỉ nhận CB hoặc NC');
select is(pg_temp.err($$select pg_temp.setpriv('chung', 'CB')$$), '23514', 'lớp chung không được có private_type_code');
select is(pg_temp.err($$select pg_temp.mk('LR', 'XX')$$), '23514', 'tạo lớp riêng với phân loại lạ bị chặn');

select * from finish();
rollback;
