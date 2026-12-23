-- Migration 973: Huỷ buổi lý do «Khác» của trung tâm, applies_to, buổi thay thế; kiểm trước Đóng lớp. Luật R-BUOI-06, R-LOP-04. Dữ liệu giả, phần dựng chép bài 123.
-- Ngày dựng dữ liệu dùng ngày Việt Nam (mig 998, Chat 00:36 23/12): trộn current_date (UTC) với ngày VN làm bài đỏ từ 00:00 tới 07:00.
-- Luật: R-BUOI-06, R-BUOI-07, R-BUOI-09, R-LOP-08, R-GIO-06, R-GV-05, R-GV-08, R-HT-07. Dữ liệu giả.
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
-- gv9: giáo viên khác dạy buổi ở phòng PBB1 ngày +11, để dời buổi vào chỗ chỉ trùng phòng (808: tránh trùng giờ giáo viên).
insert into u (key) values ('admin'), ('gv1'), ('cskh1'), ('cskh2'), ('sales1'), ('gv9');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d973.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d973.hoamatoan.invalid',
       (select id from app.branch where code = case u.key when 'cskh2' then 'CS2' else 'CS1' end), false from u;
insert into app.user_role (user_id, role_code)
select u.id, case when u.key = 'admin' then 'ADMIN' when u.key in ('gv1', 'gv9') then 'TEACHER' when u.key = 'sales1' then 'SALES' else 'CSKH' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code in ('CS1', 'CS2')
  on conflict (module_code, branch_id) do update set enabled = true$$);
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;

create temp table cl (id uuid);
grant all on cl to public;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
insert into cl select (app.create_class(jsonb_build_object('branch_id', (select id from app.branch where code = 'CS1'), 'year_code', '2627',
  'subject_code', 'TOAN', 'grade_code', 'K08', 'class_type_code', 'CB', 'level_code', 'A', 'max_students', 0,
  'start_date', (date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh')::date) + interval '14 days')::date, 'total_sessions', 5,
  'slots', jsonb_build_array(jsonb_build_object('weekday', 1, 'start_time', '18:00', 'end_time', '19:30', 'repeat_weeks', 1,
     'first_date', (date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh')::date) + interval '14 days')::date, 'teacher_id', pg_temp.uid('gv1'))))) ->> 'id')::uuid;
reset role;
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHBB1', 'Phụ huynh giả BB', '0900106001', (select id from app.branch where code = 'CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSBB' || n, (select id from app.parent where code = 'PHBB1'), 'Em giả BB ' || n, 2012, (select id from app.branch where code = 'CS1') from generate_series(1, 5) n$$);

-- Phòng giả của CS1 để thử trùng phòng.
select pg_temp.sudo($$insert into app.room (branch_id, code, name) values ((select id from app.branch where code = 'CS1'), 'PBB1', 'Phòng giả BB1')$$);
create function pg_temp.room() returns uuid language sql stable security definer as $$ select id from app.room where code = 'PBB1' $$;

create function pg_temp.mk(p_no integer, p_date date, p_status text, p_start time, p_end time, p_room uuid default null, p_teacher text default 'gv1') returns uuid language plpgsql security definer as $$
declare v_id uuid;
begin
  insert into app.class_session (class_id, branch_id, session_no, session_date, start_time, end_time, teacher_id, status_code, room_id)
  values ((select id from cl), (select id from app.branch where code = 'CS1'), p_no, p_date, p_start, p_end, pg_temp.uid(p_teacher), p_status, p_room)
  returning id into v_id;
  return v_id;
end $$;
create temp table se (key text primary key, id uuid);
grant all on se to public;
select pg_temp.sudo($$insert into se values
  -- Ngày hôm qua (giờ Việt Nam): đã kết thúc chắc chắn, kể cả chạy quanh nửa đêm.
  ('chot', pg_temp.mk(301, (now() at time zone 'Asia/Ho_Chi_Minh')::date - 1, 'DA_CHOT', '00:00', '00:30')),
  ('chua_bd', pg_temp.mk(302, (now() at time zone 'Asia/Ho_Chi_Minh')::date + 1, 'DA_CHOT', '18:00', '19:30')),
  ('nhap', pg_temp.mk(303, (now() at time zone 'Asia/Ho_Chi_Minh')::date + 3, 'NHAP', '18:00', '19:30')),
  ('huy_tt', pg_temp.mk(304, (now() at time zone 'Asia/Ho_Chi_Minh')::date + 5, 'DA_CHOT', '18:00', '19:30')),
  ('huy_hs', pg_temp.mk(305, (now() at time zone 'Asia/Ho_Chi_Minh')::date + 6, 'NHAP', '18:00', '19:30')),
  ('done', pg_temp.mk(306, (now() at time zone 'Asia/Ho_Chi_Minh')::date - 1, 'DONE', '18:00', '19:30')),
  ('phong_a', pg_temp.mk(307, (now() at time zone 'Asia/Ho_Chi_Minh')::date + 10, 'NHAP', '18:00', '19:30', pg_temp.room())),
  -- 808: buổi của giáo viên khác ở phòng PBB1 (chỉ trùng phòng, không trùng giáo viên) để thử dời buổi vẫn được khi chỉ có cảnh báo.
  ('phong_b', pg_temp.mk(308, (now() at time zone 'Asia/Ho_Chi_Minh')::date + 11, 'NHAP', '18:00', '19:30', pg_temp.room(), 'gv9'))$$);
create function pg_temp.sid(p_key text) returns uuid language sql stable as $$ select id from se where key = p_key $$;
grant execute on all functions in schema pg_temp to public;

-- ================= Dòng 117: Huỷ buổi =================
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
set local role authenticated;
select is(pg_temp.err($$select app.cancel_session(pg_temp.sid('huy_tt'), null, 'TT_KHAC', null)$$), 'HMT_CAN_GHI_CHU', '973 chặn: lý do «Khác» của trung tâm cần ghi chú');
select is(app.cancel_session(pg_temp.sid('huy_tt'), null, 'TT_KHAC', 'Mất điện cả khu') ->> 'status', 'HUY_KHONG_PHI', '973: «Khác» của trung tâm là trung tâm huỷ (không tính phí)');
select ok(app.session_replacement(pg_temp.sid('huy_tt')) ->> 'id' is not null, '973: buổi huỷ có buổi thay thế');
reset role;
select is((select status_code from app.class_session where id = (app.session_replacement(pg_temp.sid('huy_tt')) ->> 'id')::uuid), 'NHAP', '973: buổi thay thế là buổi thêm vào cuối lịch');
-- applies_to quyết định, không theo tiền tố mã: lý do Admin tự thêm không có tiền tố TT_.
select pg_temp.sudo($$insert into app.catalog_item (catalog_code, code, name, sort_order, requires_note, applies_to)
  values ('SESSION_CANCEL_REASON', 'MAT_NUOC', 'Mất nước', 9, false, array['TRUNG_TAM'])$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
set local role authenticated;
select is(app.cancel_session(pg_temp.sid('chua_bd'), null, 'MAT_NUOC', null) ->> 'status', 'HUY_KHONG_PHI', '973: lý do tự thêm (applies_to trung tâm) huỷ như trung tâm');
select is(pg_temp.err($$select app.session_replacement(gen_random_uuid())$$), 'HMT_KHONG_TIM_THAY', '973: buổi không có thì báo không tìm thấy');
select is(app.session_replacement(pg_temp.sid('nhap')), null, '973: buổi chưa huỷ không có buổi thay thế');
reset role;
select pg_temp.claims(pg_temp.uid('cskh2'), 'aal1');
set local role authenticated;
select is(pg_temp.err($$select app.session_replacement(pg_temp.sid('huy_tt'))$$), 'HMT_KHONG_CO_QUYEN', '973 chặn: CSKH cơ sở khác không xem buổi thay thế');
reset role;

-- ================= Dòng 20: kiểm trước Đóng lớp =================
select pg_temp.sudo($$insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code, status_code)
  select 'GDD973' || n, s.id, s.parent_id, s.branch_id, 'TOAN', 'DANG_HOC' from app.student s cross join generate_series(1, 2) n
   where s.code = 'HSBB' || n$$);
select pg_temp.sudo($$insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date)
  select e.id, (select id from cl), e.branch_id, (now() at time zone 'Asia/Ho_Chi_Minh')::date from app.enrollment e where e.code like 'GDD973%'$$);
select pg_temp.sudo($$insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours)
  select e.id, e.branch_id, 'DAU_KY', 6 from app.enrollment e where e.code = 'GDD9731'$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
set local role authenticated;
select is(jsonb_array_length(app.class_close_check((select id from cl))), 1, '973: chỉ liệt kê em còn giờ (R-LOP-04)');
select is((app.class_close_check((select id from cl)) -> 0 ->> 'enrollment_code') || ' ' || (app.class_close_check((select id from cl)) -> 0 ->> 'hours'),
          'GDD9731 6.00', '973: có mã ghi danh và số giờ còn');
reset role;
select pg_temp.claims(pg_temp.uid('cskh2'), 'aal1');
set local role authenticated;
select is(pg_temp.err($$select app.class_close_check((select id from cl))$$), 'HMT_KHONG_CO_QUYEN', '973 chặn: cơ sở khác không xem');
reset role;
select is(has_function_privilege('anon', 'app.class_close_check(uuid)', 'execute'), false, '973 chặn: anon không gọi được');

-- ================= Dòng 119: người trình không tự duyệt lớp =================
insert into u (key) values ('bm1'), ('bm1b');
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d973.hoamatoan.invalid' from u where key in ('bm1', 'bm1b');
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d973.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u where key in ('bm1', 'bm1b');
insert into app.user_role (user_id, role_code) select id, 'BRANCH_MANAGER' from u where key in ('bm1', 'bm1b');
-- Tham số mặc định Không (seed local/CI bật Có cho bài cũ): bài này đặt lại Không để thử luật.
update app.setting_def set value = 'false' where key = 'class_self_approval_allowed';
create temp table c9 (key text primary key, id uuid);
grant all on c9 to public;
create function pg_temp.c9(p_key text) returns uuid language sql stable as $$ select id from c9 where key = p_key $$;
create function pg_temp.mkc(p_key text, p_wd integer) returns void language plpgsql as $$
begin
  insert into c9 select p_key, (app.create_class(jsonb_build_object('branch_id', (select id from app.branch where code = 'CS1'), 'year_code', '2627',
    'subject_code', 'TOAN', 'grade_code', 'K08', 'class_type_code', 'CB', 'level_code', 'A', 'max_students', 0,
    'start_date', (date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh')::date) + interval '21 days')::date, 'total_sessions', 2,
    'slots', jsonb_build_array(jsonb_build_object('weekday', p_wd, 'start_time', '08:00', 'end_time', '09:30', 'repeat_weeks', 1,
       'first_date', (date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh')::date) + interval '21 days')::date + (p_wd - 1), 'teacher_id', pg_temp.uid('gv1'))))) ->> 'id')::uuid;
end $$;
grant execute on all functions in schema pg_temp to public;
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
set local role authenticated;
select pg_temp.mkc('x', 2);
select pg_temp.mkc('y', 3);
select app.transition_class(pg_temp.c9('x'), 'DA_TRINH');
select app.transition_class(pg_temp.c9('y'), 'DA_TRINH');
select is(pg_temp.err($$select app.transition_class(pg_temp.c9('x'), 'DA_XAC_NHAN')$$), 'HMT_LOP_TU_DUYET', '973 chặn: người trình không tự xác nhận lớp của mình');
reset role;
select pg_temp.claims(pg_temp.uid('bm1b'), 'aal1');
set local role authenticated;
select lives_ok($$select app.transition_class(pg_temp.c9('x'), 'DA_XAC_NHAN')$$, '973: người duyệt khác của cơ sở xác nhận được');
reset role;
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
set local role authenticated;
select is(pg_temp.err($$select app.transition_class(pg_temp.c9('x'), 'DA_DUYET')$$), 'HMT_LOP_TU_DUYET', '973 chặn: người trình không tự duyệt lớp của mình');
reset role;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
select lives_ok($$select app.transition_class(pg_temp.c9('x'), 'DA_DUYET')$$, '973: Admin duyệt được');
reset role;
insert into app.setting_branch (setting_key, branch_id, value) select 'class_self_approval_allowed', id, 'true' from app.branch where code = 'CS1'
  on conflict (setting_key, branch_id) do update set value = 'true';
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
set local role authenticated;
select lives_ok($$select app.transition_class(pg_temp.c9('y'), 'DA_XAC_NHAN')$$, '973: cơ sở bật tham số thì người trình tự xác nhận được');
reset role;

-- Tái hiện lỗi Chat rút ký 22:14: bản 973 chép từ bản cũ làm mất luật 943. Hàm 973 phải giữ «Huỷ lớp cần lý do» và đánh dấu buổi huỷ theo lớp.
insert into app.class_session (class_id, branch_id, session_no, session_date, start_time, end_time, teacher_id, status_code)
values (pg_temp.c9('y'), (select id from app.branch where code = 'CS1'), 1, (now() at time zone 'Asia/Ho_Chi_Minh')::date + 7, '18:00', '19:30', pg_temp.uid('gv1'), 'NHAP');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
select is(pg_temp.err($$select app.transition_class(pg_temp.c9('y'), 'HUY')$$), 'HMT_LOP_CAN_LY_DO', '973 giữ luật 943: huỷ lớp không ghi lý do bị chặn');
select lives_ok($$select app.transition_class(pg_temp.c9('y'), 'HUY', 'Lý do giả')$$, '973 giữ luật 943: huỷ lớp có lý do thì được');
reset role;
select is((select array_agg(status_code || ':' || cancelled_with_class::text) from app.class_session where class_id = pg_temp.c9('y')),
          array['HUY_KHONG_PHI:true'], '973 giữ luật 943: buổi chưa Done của lớp huỷ thành Huỷ không phí, đánh dấu huỷ theo lớp');

select * from finish();
rollback;
