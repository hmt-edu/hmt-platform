-- Migration 833: xoá bộ dữ liệu mẫu gỡ người dạy khỏi buổi mẫu nên hết khỏi Lịch dạy, Trang chủ giáo viên (lỗi Ra soát 13/12). Phần dựng chép từ bài 668. Dữ liệu giả.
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

create temp table u (key text primary key, role_code text not null, id uuid not null default gen_random_uuid());
insert into u (key, role_code) values ('admin', 'ADMIN'), ('cskh5', 'CSKH'), ('ketoan', 'ACCOUNTANT'), ('gv5', 'TEACHER'), ('tg5', 'TA');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@dm.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@dm.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, role_code from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
grant execute on all functions in schema pg_temp to public;

create temp table s1 (id uuid);
grant all on s1 to public;
create function pg_temp.items(p_set uuid, p_type text) returns bigint language sql security definer as $$
  select count(*) from app.demo_data_item where set_id = p_set and entity_type = p_type $$;
create function pg_temp.sql_count(p_sql text) returns bigint language plpgsql security definer as $$
declare v bigint; begin execute p_sql into v; return v; end $$;
create function pg_temp.sql_text(p_sql text) returns text language plpgsql security definer as $$
declare v text; begin execute p_sql into v; return v; end $$;
grant execute on function pg_temp.items(uuid, text), pg_temp.sql_count(text), pg_temp.sql_text(text) to public;

-- Hạn mức mặc định sau migration 666 (đọc trước khi bài test đặt lại).

set local role authenticated;
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
select pg_temp.sudo($$update app.setting_def set value = 'true' where key = 'demo_data_enabled'$$);
select pg_temp.sudo($$insert into app.deployment_env (env_code) values ('STAGING')$$);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select m, b.id, true from app.branch b, unnest(array['AFTERSALE', 'VAN_HANH_LOP', 'BAO_LUU', 'HOAN_PHI', 'BAN_HANG']) m where b.code = 'CS5' on conflict (module_code, branch_id) do update set enabled = true$$);

insert into s1 select app.create_demo_data_set();
reset role;
create function pg_temp.mine(p_set uuid) returns bigint language sql security definer as $$
  select count(*) from app.class_session s where s.is_demo and s.teacher_id = pg_temp.uid('gv5')
     and (s.class_id in (select entity_id from app.demo_data_item where set_id = p_set and entity_type = 'CLASS')
          or s.id in (select entity_id from app.demo_data_item where set_id = p_set and entity_type = 'SESSION')) $$;
create function pg_temp.all_sessions(p_set uuid) returns bigint language sql security definer as $$
  select count(*) from app.class_session s where s.is_demo
     and (s.class_id in (select entity_id from app.demo_data_item where set_id = p_set and entity_type = 'CLASS')
          or s.id in (select entity_id from app.demo_data_item where set_id = p_set and entity_type = 'SESSION')) $$;
grant execute on all functions in schema pg_temp to public;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');

select cmp_ok(pg_temp.mine((select id from s1)), '>', 0::bigint, 'Trước khi xoá: giáo viên có buổi mẫu của bộ 1');
select pg_temp.claims(pg_temp.uid('gv5'), 'aal1');
select cmp_ok((select count(*) from app.class_session where is_demo), '>', 0::bigint, 'Trước khi xoá: giáo viên thấy buổi mẫu');

-- Chặn: giáo viên không phải chủ bộ không xoá được.
select is(pg_temp.err($$select app.delete_demo_data_set((select id from s1))$$), 'HMT_DEMO_KHONG_DU_QUYEN', 'Chặn: người không phải chủ bộ');

select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
select app.delete_demo_data_set((select id from s1));
select is(pg_temp.mine((select id from s1)), 0::bigint, 'Xoá bộ: buổi mẫu của bộ hết người dạy');
select cmp_ok(pg_temp.all_sessions((select id from s1)), '>', 0::bigint, 'Không xoá cứng: buổi mẫu vẫn còn, giữ cờ mẫu');
select is(pg_temp.sql_count($$select count(*) from app.class_session s where s.is_demo and s.status_code in ('HUY_KHONG_PHI', 'DA_THAY') and s.class_id in (select entity_id from app.demo_data_item where entity_type = 'CLASS' and set_id = (select id from s1))$$),
          0::bigint, 'Không đổi trạng thái buổi (không hiện Huỷ)');
select is(pg_temp.sql_count($$select count(*) from app.class_slot sl where (sl.teacher_id is not null or sl.assistant_id is not null) and sl.class_id in (select entity_id from app.demo_data_item where entity_type = 'CLASS' and set_id = (select id from s1))$$),
          0::bigint, 'Khung giờ lớp mẫu cũng hết người dạy');
select pg_temp.claims(pg_temp.uid('gv5'), 'aal1');
select is((select count(*) from app.class_session where is_demo and id in (select entity_id from app.demo_data_item where set_id = (select id from s1) and entity_type = 'SESSION')),
          0::bigint, 'Giáo viên không còn thấy buổi mẫu của bộ đã xoá');
select is(pg_temp.err($$select app.demo_detach_set_staff((select id from s1))$$), '42501', 'Chặn: hàm con không gọi thẳng được');
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
select is(pg_temp.err($$select app.delete_demo_data_set((select id from s1))$$), 'HMT_DEMO_DA_XOA', 'Chặn: xoá lần hai');

select * from finish();
rollback;
