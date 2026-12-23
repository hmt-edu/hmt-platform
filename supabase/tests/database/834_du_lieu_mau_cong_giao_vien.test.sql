-- Migration 834: dữ liệu mẫu cho cổng Giáo viên (buổi đến giờ điểm danh, buổi gần hạn hoàn tất, buổi kiểm tra chờ chấm, thông báo). Phần dựng chép từ bài 668. Dữ liệu giả.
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

-- Bộ do GIÁO VIÊN tạo (người tạo là người dạy các buổi mẫu).
select pg_temp.claims(pg_temp.uid('gv5'), 'aal1');
insert into s1 select app.create_demo_data_set();

reset role;
create function pg_temp.sess_where(p_where text) returns uuid language plpgsql security definer as $$
declare v uuid;
begin
  execute format($q$select s.id from app.class_session s where s.is_demo and s.class_id in
      (select entity_id from app.demo_data_item where entity_type = 'CLASS' and set_id = (select id from s1)) and %s order by s.session_date, s.start_time limit 1$q$, p_where) into v;
  return v;
end $$;
grant execute on all functions in schema pg_temp to public;
create function pg_temp.dl(p uuid) returns text language sql stable security definer as $$
  select app.session_deadline_field(s) ->> 'code' from app.class_session s where s.id = p $$;
create function pg_temp.cnt(p_sql text) returns bigint language plpgsql security definer as $$
declare v bigint; begin execute p_sql into v; return v; end $$;
grant execute on all functions in schema pg_temp to public;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('gv5'), 'aal1');

-- (a) Buổi hôm nay đang trong giờ điểm danh: đồng hồ «Đến giờ».
select is(app.session_attendance_clock(pg_temp.sess_where($$s.status_code = 'DA_CHOT' and s.session_date = (now() at time zone 'Asia/Ho_Chi_Minh')::date and s.type_code <> 'KIEM_TRA' and s.attendance_done_at is null$$)) ->> 'state',
          'DEN_GIO', '834 (a): buổi hôm nay đang trong giờ điểm danh (Đến giờ)');
-- (b) Buổi đã kết thúc, gần hạn hoàn tất, chưa xong.
select is(pg_temp.dl(pg_temp.sess_where($$s.status_code = 'DA_CHOT' and s.attendance_done_at is not null and s.type_code <> 'KIEM_TRA'$$)),
          'SAP_QUA_HAN', '834 (b): buổi đã kết thúc còn hạn hoàn tất ngắn (Sắp quá hạn)');
-- (c) Buổi kiểm tra đã chốt, em có mặt, chưa chấm.
select isnt(pg_temp.sess_where($$s.type_code = 'KIEM_TRA' and s.status_code = 'DA_CHOT'$$), null, '834 (c): có buổi kiểm tra đã chốt');
select is(pg_temp.cnt($$select count(*) from app.session_attendance a where a.teacher_status_code = 'CO_MAT' and a.session_id = pg_temp.sess_where($q$s.type_code = 'KIEM_TRA' and s.status_code = 'DA_CHOT'$q$)$$),
          3::bigint, '834 (c): ba em mẫu có mặt');
select is(pg_temp.cnt($$select count(*) from app.exam_score where graded and session_id = pg_temp.sess_where($q$s.type_code = 'KIEM_TRA' and s.status_code = 'DA_CHOT'$q$)$$),
          0::bigint, '834 (c): chưa chấm điểm, đang chờ chấm');
select is(pg_temp.cnt($$select count(*) from app.session_exam where session_id = pg_temp.sess_where($q$s.type_code = 'KIEM_TRA'$q$)$$), 1::bigint, '834 (c): có cấu hình kiểm tra');
-- Giáo viên là người dạy cả ba buổi.
select is(pg_temp.cnt($$select count(*) from app.class_session s where s.is_demo and s.teacher_id = pg_temp.uid('gv5') and s.status_code = 'DA_CHOT'$$),
          3::bigint, '834: người tạo bộ dạy ba buổi mới (đến giờ, gần hạn, kiểm tra)');
-- Số buổi khớp thứ tự ngày.
select is(pg_temp.cnt($$select count(*) from (select session_no, row_number() over (order by session_date, start_time, id) rn from app.class_session
          where is_demo and class_id in (select entity_id from app.demo_data_item where entity_type = 'CLASS' and set_id = (select id from s1))
            and status_code in ('NHAP', 'DA_CHOT', 'DONE', 'HUY_CO_PHI')) x where x.session_no is distinct from x.rn$$), 0::bigint, '834: số buổi khớp thứ tự ngày giờ');
-- (d) Thông báo cho người tạo bộ.
select is((select count(*) from app.notification where user_id = pg_temp.uid('gv5') and title like '[MẪU]%'), 4::bigint, '834 (d): bốn thông báo mẫu cho người tạo');
select is((select count(*) from app.notification where user_id = pg_temp.uid('gv5') and title like '[MẪU]%' and read_at is null), 3::bigint, '834 (d): một thông báo đã đọc, ba chưa đọc');
select is((select count(distinct kind) from app.notification where user_id = pg_temp.uid('gv5') and title like '[MẪU]%'), 2::bigint, '834 (d): hai loại thông báo có sẵn');
-- Mọi bản ghi mới thuộc bộ nên «Xoá bộ» gỡ được (mig 833).
select app.delete_demo_data_set((select id from s1));
select is(pg_temp.cnt($$select count(*) from app.class_session s where s.is_demo and s.teacher_id = pg_temp.uid('gv5')
          and s.class_id in (select entity_id from app.demo_data_item where entity_type = 'CLASS' and set_id = (select id from s1))$$),
          0::bigint, '834: xoá bộ gỡ giáo viên khỏi cả các buổi mẫu mới');
-- Chặn: hàm con không gọi thẳng được.
select is(pg_temp.err($$select app.demo_make_teacher_portal(gen_random_uuid(), gen_random_uuid())$$), '42501', '834 chặn: hàm con không gọi thẳng được');

select * from finish();
rollback;
