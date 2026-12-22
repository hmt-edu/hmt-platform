-- Migration 943 (lỗi Soi UX 22/12 LOP-02 Huỷ lớp): buổi huỷ theo lớp có cờ cancelled_with_class, tên «Huỷ · Theo lớp»; huỷ lớp bắt buộc lý do. Dữ liệu giả.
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
  return 'KHONG_LOI';
exception when others then
  get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
  return case when v_hint like 'HMT\_%' then v_hint else v_state end;
end $$;
create function pg_temp.today() returns date language sql stable as $$ select (now() at time zone 'Asia/Ho_Chi_Minh')::date $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('gv1'), ('cskh1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@hl943.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@hl943.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, case u.key when 'admin' then 'ADMIN' when 'gv1' then 'TEACHER' else 'CSKH' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;

-- Lớp khai giảng 14 ngày nữa.
create temp table cl (id uuid);
grant all on cl to public;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
insert into cl select (app.create_class(jsonb_build_object('branch_id', (select id from app.branch where code = 'CS1'), 'year_code', '2627',
  'subject_code', 'TOAN', 'grade_code', 'K08', 'class_type_code', 'CB', 'level_code', 'A', 'max_students', 0,
  'start_date', pg_temp.today() + 14, 'total_sessions', 3,
  'slots', jsonb_build_array(jsonb_build_object('weekday', extract(isodow from pg_temp.today() + 14)::int, 'start_time', '18:00', 'end_time', '19:30',
     'repeat_weeks', 1, 'first_date', pg_temp.today() + 14, 'teacher_id', pg_temp.uid('gv1'))))) ->> 'id')::uuid;
reset role;

-- Buổi giả: hai buổi chưa Done, một buổi đã huỷ lẻ.
create function pg_temp.mk(p_no integer, p_date date, p_status text) returns uuid language plpgsql security definer as $$
declare v_id uuid;
begin
  insert into app.class_session (class_id, branch_id, session_no, session_date, start_time, end_time, teacher_id, status_code)
  values ((select id from cl), (select id from app.branch where code = 'CS1'), p_no, p_date, '06:00', '06:30', pg_temp.uid('gv1'), p_status)
  returning id into v_id;
  return v_id;
end $$;
create temp table se (key text primary key, id uuid);
grant all on se to public;
select pg_temp.sudo($$insert into se values ('b1', pg_temp.mk(931, pg_temp.today() + 20, 'NHAP')),
                                            ('b2', pg_temp.mk(932, pg_temp.today() + 27, 'DA_CHOT')),
                                            ('le', pg_temp.mk(933, pg_temp.today() + 34, 'NHAP'))$$);
-- Buổi «le» huỷ lẻ (trung tâm huỷ, R-BUOI-06) TRƯỚC khi huỷ lớp: không phải huỷ theo lớp.
select pg_temp.sudo($$update app.class_session set status_code = 'HUY_KHONG_PHI' where id = (select id from se where key = 'le')$$);
create function pg_temp.sid(p_key text) returns uuid language sql stable as $$ select id from se where key = p_key $$;
grant execute on all functions in schema pg_temp to public;

select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
-- ===== Xem trước hậu quả =====
select ok((app.class_cancel_preview((select id from cl)) ->> 'sessions')::int >= 2, 'Xem trước: đếm các buổi chưa Hoàn thành sẽ huỷ');
-- ===== Luật: huỷ lớp bắt buộc lý do =====
select is(pg_temp.err($$select app.transition_class((select id from cl), 'HUY')$$), 'HMT_LOP_CAN_LY_DO', 'Chặn: huỷ lớp không ghi lý do');
select is(pg_temp.err($$select app.transition_class((select id from cl), 'HUY', '   ')$$), 'HMT_LOP_CAN_LY_DO', 'Chặn: lý do chỉ có khoảng trắng');
reset role;
select is((select status_code from app.class where id = (select id from cl)), 'NHAP', 'Bị chặn thì lớp giữ tình trạng');
set local role authenticated;
select is(pg_temp.err($$select app.transition_class((select id from cl), 'HUY', 'Lớp giả không mở nữa')$$), 'KHONG_LOI', 'Đúng: huỷ lớp có lý do');
reset role;

-- ===== Buổi huỷ theo lớp =====
select is((select status_code || '/' || cancelled_with_class from app.class_session where id = pg_temp.sid('b1')), 'HUY_KHONG_PHI/true',
          'Buổi Nháp: Huỷ không tính phí, có cờ huỷ theo lớp');
select is((select status_code || '/' || cancelled_with_class from app.class_session where id = pg_temp.sid('b2')), 'HUY_KHONG_PHI/true',
          'Buổi Chốt lịch: Huỷ không tính phí, có cờ huỷ theo lớp');
select is((select cancelled_with_class from app.class_session where id = pg_temp.sid('le')), false,
          'Buổi đã huỷ lẻ trước đó: không gắn cờ (vẫn là «Được tạo lại»)');

-- ===== Tên hiện ra =====
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
set local role authenticated;
select is(app.session_record(pg_temp.sid('b1')) -> 'session' ->> 'status_name', 'Huỷ · Theo lớp', 'Bản ghi buổi: tên «Huỷ · Theo lớp»');
select is((app.session_record(pg_temp.sid('b1')) -> 'session' ->> 'cancelled_with_class')::boolean, true, 'Bản ghi buổi trả cờ');
select is(app.session_record(pg_temp.sid('le')) -> 'session' ->> 'status_name',
          (select name from app.catalog_item where catalog_code = 'SESSION_STATUS' and code = 'HUY_KHONG_PHI'),
          'Buổi huỷ lẻ giữ tên danh mục');
select is((select r ->> 'status_name' from jsonb_array_elements(
             app.session_list(jsonb_build_object('class_id', (select id from cl), 'status', jsonb_build_array('HUY_KHONG_PHI'),
                                                 'date_from', pg_temp.today(), 'date_to', pg_temp.today() + 60), 'time_asc', 50, 0) -> 'rows') r
            where (r ->> 'id')::uuid = pg_temp.sid('b2')), 'Huỷ · Theo lớp', 'Danh sách buổi: tên «Huỷ · Theo lớp»');
reset role;

select * from finish();
rollback;
