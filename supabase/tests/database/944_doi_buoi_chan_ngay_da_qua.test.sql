-- Migration 944 (lỗi Soi UX 22/12 BUOI-05): Dời buổi chặn ngày đã qua (giờ Việt Nam); trước ngày khai giảng chỉ cảnh báo. Dữ liệu giả.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@db944.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@db944.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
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

-- Buổi giả: một buổi tương lai (Nháp), một buổi hôm qua chưa Done (Chốt lịch).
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
select pg_temp.sudo($$insert into se values ('tuong_lai', pg_temp.mk(941, pg_temp.today() + 20, 'NHAP')),
                                            ('hom_qua', pg_temp.mk(942, pg_temp.today() - 1, 'DA_CHOT'))$$);
create function pg_temp.sid(p_key text) returns uuid language sql stable as $$ select id from se where key = p_key $$;
grant execute on all functions in schema pg_temp to public;

select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
set local role authenticated;

-- ===== Luật (1): chặn ngày đã qua =====
select is(pg_temp.err($$select app.move_session(pg_temp.sid('tuong_lai'), pg_temp.today() - 1, '06:00', '06:30')$$), 'HMT_BUOI_NGAY_DA_QUA',
          'Chặn: dời sang hôm qua');
select is((app.session_move_check(pg_temp.sid('tuong_lai'), pg_temp.today() - 1, '06:00', '06:30') ->> 'past_date')::boolean, true,
          'Kiểm trước: báo ngày đã qua để hộp khoá nút');
reset role;
select is((select session_date from app.class_session where id = pg_temp.sid('tuong_lai')), pg_temp.today() + 20, 'Bị chặn thì buổi giữ ngày cũ');
set local role authenticated;
select is(pg_temp.err($$select app.move_session(pg_temp.sid('tuong_lai'), pg_temp.today(), '23:00', '23:30')$$), 'KHONG_LOI',
          'Đúng: dời sang hôm nay được (không phải ngày đã qua)');
-- Buổi đã qua chưa Done: giữ nguyên ngày, chỉ đổi giờ thì vẫn được.
select is(pg_temp.err($$select app.move_session(pg_temp.sid('hom_qua'), pg_temp.today() - 1, '07:00', '07:30')$$), 'KHONG_LOI',
          'Đúng: buổi đã qua giữ nguyên ngày, chỉ đổi giờ thì được');
select is((app.session_move_check(pg_temp.sid('hom_qua'), pg_temp.today() - 1, '07:00', '07:30') ->> 'past_date')::boolean, false,
          'Kiểm trước: không đổi ngày thì không báo ngày đã qua');
select is(pg_temp.err($$select app.move_session(pg_temp.sid('hom_qua'), pg_temp.today() - 2, '07:00', '07:30')$$), 'HMT_BUOI_NGAY_DA_QUA',
          'Chặn: buổi đã qua dời sang một ngày đã qua khác');

-- ===== Luật (2): trước ngày khai giảng chỉ cảnh báo =====
select ok((select bool_or(w like '%trước ngày khai giảng%')
             from jsonb_array_elements_text(app.move_session(pg_temp.sid('tuong_lai'), pg_temp.today() + 3, '06:00', '06:30') -> 'warnings') w),
          'Trước khai giảng: vẫn dời được, kết quả có cảnh báo');
reset role;
select is((select session_date from app.class_session where id = pg_temp.sid('tuong_lai')), pg_temp.today() + 3, 'Trước khai giảng: buổi đã sang ngày mới');
set local role authenticated;
select isnt(app.session_move_check(pg_temp.sid('tuong_lai'), pg_temp.today() + 3, '06:00', '06:30') ->> 'before_start', null,
            'Kiểm trước: có câu cảnh báo trước khai giảng');
select is(app.session_move_check(pg_temp.sid('tuong_lai'), pg_temp.today() + 20, '06:00', '06:30') ->> 'before_start', null,
          'Kiểm trước: từ ngày khai giảng trở đi không cảnh báo');
reset role;

select * from finish();
rollback;
