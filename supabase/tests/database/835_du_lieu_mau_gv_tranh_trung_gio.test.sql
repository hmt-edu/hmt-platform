-- Migration 835: bộ dữ liệu mẫu cho giáo viên khi người tạo đã có buổi trùng giờ (Ra soát 00:49 14/12). Dữ liệu giả.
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
create temp table s0 (id uuid);
grant all on s0 to public;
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

-- Người dạy đã có sẵn buổi cùng giờ: bộ của CSKH (mig 668) gán gv5 làm giáo viên các buổi chưa dạy, trong đó một buổi hôm nay đúng giờ lịch lớp mẫu.
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
insert into s0 select app.create_demo_data_set();
-- Bộ của chính giáo viên: lớp mẫu mới có buổi hôm nay cùng giờ với buổi trên (đúng ca gv.cs5 gặp).
select pg_temp.claims(pg_temp.uid('gv5'), 'aal1');
insert into s1 select app.create_demo_data_set();

reset role;
create function pg_temp.cnt(p_sql text) returns bigint language plpgsql security definer as $$
declare v bigint; begin execute p_sql into v; return v; end $$;
grant execute on all functions in schema pg_temp to public;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('gv5'), 'aal1');

select is(pg_temp.cnt($$select count(*) from app.demo_data_set where id = (select id from s0)$$), 1::bigint, '835: bộ của CSKH có trước (giáo viên đã có buổi)');
-- (1) Giáo viên vẫn nhận đủ ba buổi của mình dù đã có buổi trùng giờ.
select is(pg_temp.cnt($$select count(*) from app.class_session s where s.is_demo and s.teacher_id = pg_temp.uid('gv5') and s.status_code = 'DA_CHOT'
   and s.class_id in (select entity_id from app.demo_data_item where entity_type = 'CLASS' and set_id = (select id from s1))$$), 3::bigint,
  '835 (1): người tạo bộ có buổi thật trùng giờ vẫn nhận đủ 3 buổi Đã chốt của lớp mẫu mình');
-- Không buổi nào của giáo viên chồng giờ buổi khác (luật R-LOP-08 giữ nguyên).
select is(pg_temp.cnt($$select count(*) from app.class_session a join app.class_session b on a.id < b.id and a.session_date = b.session_date
   and a.start_time < b.end_time and b.start_time < a.end_time
   where a.teacher_id = pg_temp.uid('gv5') and b.teacher_id = pg_temp.uid('gv5') and a.status_code in ('NHAP', 'DA_CHOT', 'DONE') and b.status_code in ('NHAP', 'DA_CHOT', 'DONE')$$),
  0::bigint, '835 luật trùng giờ: không có hai buổi của giáo viên chồng giờ');
-- (2) Mảnh 668 không bị nuốt lỗi: notice không báo «buổi dạy hôm nay».
select is(pg_temp.cnt($$select count(*) from app.demo_data_set where id = (select id from s1) and notice like '%buổi dạy hôm nay%'$$), 0::bigint,
  '835 (2): mảnh buổi dạy hôm nay không bị bỏ qua dù một buổi trùng giờ');
-- (3) Thông báo chỉ trỏ tới buổi thuộc người nhận.
select is(pg_temp.cnt($$select count(*) from app.notification n join app.class_session s on n.entity_type = 'CLASS_SESSION' and n.entity_id = s.id
   where n.user_id = pg_temp.uid('gv5') and n.title like '[MẪU]%' and s.teacher_id is distinct from pg_temp.uid('gv5')$$), 0::bigint,
  '835 (3): thông báo mẫu không trỏ tới buổi không thuộc người nhận');
select is((select count(*) from app.notification where user_id = pg_temp.uid('gv5') and title like '[MẪU]%'), 4::bigint, '835 (3): đủ bốn thông báo khi cả ba buổi đã đặt');
-- Chặn: hàm con không gọi thẳng được.
select is(pg_temp.err($$select app.demo_place_slot(gen_random_uuid(), current_date, null, null, gen_random_uuid(), true, interval '1 hour')$$), '42501', '835 chặn: hàm đặt buổi mẫu không gọi thẳng được');

select * from finish();
rollback;
