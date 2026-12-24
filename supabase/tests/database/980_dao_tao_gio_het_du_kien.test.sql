-- Migration 980 (Soi UX Đào tạo DT-L4): hết giờ dự kiến MỘT cách cho GD-01, GD-02, GD-07, LOP-03 (lịch buổi thật, thiếu thì Time Table,
-- không có thì trống); Quỹ giờ có ô Điều chỉnh; GD-07 sắp theo Giờ còn; LOP-03 cờ dưới ngưỡng. Dữ liệu giả; phần dựng chép từ bài 968.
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
insert into u (key) values ('admin'), ('bm1'), ('bm5'), ('cskh1'), ('sales1'), ('gv1'), ('gv2'), ('gv5');  -- gv5: giáo viên CS5 (808: tránh trùng giờ giáo viên)
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d980.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d980.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('bm5', 'CS5'), ('cskh1', 'CS1'), ('sales1', 'CS1'), ('gv1', 'CS1'), ('gv2', 'CS1'), ('gv5', 'CS5')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('bm5', 'BRANCH_MANAGER'), ('cskh1', 'CSKH'),
  ('sales1', 'SALES'), ('gv1', 'TEACHER'), ('gv2', 'TEACHER'), ('gv5', 'TEACHER')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select m, id, true from app.branch, (values ('VAN_HANH_LOP'), ('CHUYEN_LOP'), ('SAP_HET_GIO')) v (m) where code in ('CS1', 'CS5')
  on conflict (module_code, branch_id) do update set enabled = true$$);
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
create function pg_temp.mon() returns date language sql stable as $$ select (date_trunc('week', current_date) + interval '14 days')::date $$;
create temp table cl (key text primary key, id uuid);
grant all on cl to public;
create function pg_temp.c(p_key text) returns uuid language sql stable as $$ select id from cl where key = p_key $$;
-- Lớp: p_wd thứ trong tuần (1 = Hai), p_first ngày buổi đầu, p_rep lặp mỗi N tuần, sĩ số tối đa.
create function pg_temp.mkclass(p_key text, p_branch text, p_wd integer, p_first date, p_rep integer, p_max integer, p_subject text default 'TOAN', p_teacher text default 'gv1') returns void language plpgsql as $$
declare v jsonb;
begin
  v := app.create_class(jsonb_build_object('branch_id', pg_temp.cs(p_branch), 'year_code', '2627', 'subject_code', p_subject, 'grade_code', 'K08',
    'class_type_code', 'CB', 'level_code', 'A', 'max_students', p_max, 'start_date', pg_temp.mon(), 'total_sessions', 4,
    'slots', jsonb_build_array(jsonb_build_object('weekday', p_wd, 'start_time', '18:00', 'end_time', '19:30', 'repeat_weeks', p_rep,
                                                  'first_date', p_first, 'teacher_id', pg_temp.uid(p_teacher)))));
  insert into cl values (p_key, (v ->> 'id')::uuid);
end $$;
create function pg_temp.approve(p_key text) returns void language plpgsql as $$
begin
  perform app.transition_class(pg_temp.c(p_key), 'DA_TRINH');
  perform app.transition_class(pg_temp.c(p_key), 'DA_XAC_NHAN');
  perform app.transition_class(pg_temp.c(p_key), 'DA_DUYET');
end $$;
grant execute on all functions in schema pg_temp to public;

-- Hồ sơ giả: một phụ huynh, năm học sinh.
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHD980', 'Phụ huynh giả D980', '0900210001', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSD980' || n, (select id from app.parent where code = 'PHD980'), 'Em giả D980 ' || n, 2012, pg_temp.cs('CS1') from generate_series(1, 5) n$$);
create function pg_temp.st(p_n integer) returns uuid language sql stable security definer as $$ select id from app.student where code = 'HSD980' || p_n $$;
create temp table en (key text primary key, id uuid);
grant all on en to public;
create function pg_temp.e(p_key text) returns uuid language sql stable as $$ select id from en where key = p_key $$;
-- Ghi danh giả (không qua đơn): p_key, học sinh số n.
create function pg_temp.mke(p_key text, p_n integer) returns void language plpgsql security definer as $$
declare v_id uuid;
begin
  insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code)
  values ('GDT' || p_key, pg_temp.st(p_n), (select parent_id from app.student where id = pg_temp.st(p_n)), pg_temp.cs('CS1'), 'TOAN')
  returning id into v_id;
  insert into en values (p_key, v_id);
end $$;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.mkclass('a', 'CS1', 1, pg_temp.mon(), 1, 0);              -- thứ Hai 18:00–19:30 (1,5 giờ), 4 buổi
select pg_temp.mkclass('z', 'CS1', 2, pg_temp.mon() + 1, 1, 0, 'TOAN', 'gv2'); -- lớp sẽ tắt Time Table và huỷ buổi (như lớp nạp cũ)
select pg_temp.approve('a');
select pg_temp.approve('z');
-- Ghi danh giả: xếp lớp, giờ trong sổ.
select pg_temp.sudo($$create function pg_temp.put(p_key text, p_n integer, p_class text, p_hours numeric) returns void language plpgsql security definer as '
begin
  perform pg_temp.mke(p_key, p_n);
  update app.enrollment set status_code = ''DA_XEP_LOP'' where id = pg_temp.e(p_key);
  insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date) values (pg_temp.e(p_key), pg_temp.c(p_class), pg_temp.cs(''CS1''), pg_temp.mon());
  insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours) values (pg_temp.e(p_key), pg_temp.cs(''CS1''), ''CAP_MUA'', p_hours);
end'$$);
select pg_temp.sudo($$grant execute on all functions in schema pg_temp to public$$);
select pg_temp.sudo($$select pg_temp.put('1', 1, 'a', 3)$$);    -- 3 giờ: hết ở buổi 2 (lịch thật)
select pg_temp.sudo($$select pg_temp.put('2', 2, 'a', 20)$$);   -- 20 giờ: lịch 4 buổi không đủ, ước tính Time Table
select pg_temp.sudo($$select pg_temp.put('3', 3, 'z', 10)$$);   -- lớp không có lịch
select pg_temp.sudo($$update app.class_slot set is_active = false where class_id = pg_temp.c('z')$$);
select pg_temp.sudo($$update app.class_session set status_code = 'HUY_KHONG_PHI' where class_id = pg_temp.c('z')$$);
select pg_temp.sudo($$insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours, reason_code, note) values (pg_temp.e('1'), pg_temp.cs('CS1'), 'DIEU_CHINH', 0.5, 'SUA_SAI_DANH_SACH_DIEM_DANH', 'giả')$$);
-- Ngưỡng upsale cao để cả ba em vào danh sách Sắp hết giờ.
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value) select k, pg_temp.cs('CS1'), '50' from unnest(array['upsale_hours_left_threshold', 'renew_hours_private', 'renew_hours_group_low', 'renew_hours_group_high']) k -- 1086: ngưỡng theo loại lớp, khối
  on conflict (setting_key, branch_id) do update set value = '50'$$);

create function pg_temp.rec(p_key text) returns date language sql as $$ select (app.enrollment_record(pg_temp.e(p_key)) -> 'enrollment' ->> 'expected_end_date')::date $$;
create function pg_temp.lst(p_key text) returns date language sql as $$
  select (r ->> 'expected_end')::date from jsonb_array_elements(app.enrollment_list('{}'::jsonb, 'code_desc', 100, 0) -> 'rows') r where (r ->> 'id')::uuid = pg_temp.e(p_key) $$;
create function pg_temp.exp(p_n integer) returns jsonb language sql as $$
  select r from jsonb_array_elements(app.list_expiring_enrollments('{}'::jsonb, 100, 0) -> 'rows') r where (r ->> 'student_id')::uuid = pg_temp.st(p_n) $$;
create function pg_temp.cls(p_class text, p_n integer) returns jsonb language sql as $$
  select r from jsonb_array_elements(app.list_class_students(pg_temp.c(p_class), '{}'::jsonb, 'name_asc', 100, 0) -> 'rows') r where (r ->> 'student_id')::uuid = pg_temp.st(p_n) $$;
-- Thứ tự của em n trong danh sách Sắp hết giờ (dữ liệu khác của CS1 có thể xen giữa: so tương đối).
create function pg_temp.pos(p_filters jsonb, p_n integer) returns bigint language sql as $$
  select o from jsonb_array_elements(app.list_expiring_enrollments(p_filters, 100, 0) -> 'rows') with ordinality x (r, o)
   where (r ->> 'student_id')::uuid = pg_temp.st(p_n) $$;
create function pg_temp.sdate(p_class text, p_no integer) returns date language sql security definer as $$
  select session_date from app.class_session where class_id = pg_temp.c(p_class) and session_no = p_no $$;
grant execute on all functions in schema pg_temp to public;

-- Lịch buổi thật: 3 giờ (cộng 0,5 điều chỉnh) = 3,5 giờ, hết ở buổi 3 (1,5 giờ mỗi buổi).
select is(pg_temp.rec('1'), pg_temp.sdate('a', 3), '980: GD-02 lấy ngày theo lịch buổi thật');
select is((pg_temp.exp(1) ->> 'projected_end')::date, pg_temp.rec('1'), '980: GD-07 ra CÙNG ngày với GD-02 (lịch buổi thật)');
select is(pg_temp.lst('1'), pg_temp.rec('1'), '980: GD-01 ra cùng ngày với GD-02');
select is((pg_temp.cls('a', 1) ->> 'expected_end')::date, pg_temp.rec('1'), '980: LOP-03 ra cùng ngày với GD-02');
-- Lịch hiện có chưa đủ giờ: ước tính Time Table (20 giờ / 1,5 giờ mỗi tuần).
select is(pg_temp.rec('2'), (now() at time zone 'Asia/Ho_Chi_Minh')::date + ceil(20 / 1.5 * 7)::integer, '980: lịch thiếu giờ thì ước tính theo Time Table');
select is((pg_temp.exp(2) ->> 'projected_end')::date, pg_temp.rec('2'), '980: GD-07 ra CÙNG ngày với GD-02 (Time Table)');
select is((pg_temp.cls('a', 2) ->> 'expected_end')::date, pg_temp.rec('2'), '980: LOP-03 cùng ngày khi ước tính Time Table');
-- Không có lịch, không có Time Table: trống ở mọi màn (giao diện ghi «Chưa có lịch»).
select ok(pg_temp.rec('3') is null and pg_temp.exp(3) ->> 'projected_end' is null and pg_temp.lst('3') is null, '980: lớp không có lịch thì trống ở mọi màn');
-- Quỹ giờ: Cấp + Tặng − Học ± Điều chỉnh = Còn lại.
select is((app.enrollment_record(pg_temp.e('1')) -> 'hours' ->> 'adjusted')::numeric, 0.5, '980: Quỹ giờ có ô Điều chỉnh');
select ok((select (h ->> 'granted')::numeric + (h ->> 'gifted')::numeric - (h ->> 'used')::numeric + (h ->> 'adjusted')::numeric = (h ->> 'remaining')::numeric
             from (select app.enrollment_record(pg_temp.e('1')) -> 'hours' as h) x), '980: Cấp + Tặng − Học ± Điều chỉnh = Còn lại');
-- Sắp xếp GD-07 theo Giờ còn.
select ok(pg_temp.pos('{}', 1) < pg_temp.pos('{}', 2), '980: GD-07 mặc định Giờ còn tăng dần');
select ok(pg_temp.pos('{"sort": "hours_desc"}', 2) < pg_temp.pos('{"sort": "hours_desc"}', 1), '980: GD-07 sắp Giờ còn giảm dần');
-- LOP-03: cờ dưới ngưỡng theo cơ sở lớp.
select pg_temp.sudo($$update app.setting_branch set value = '5' where setting_key = any (array['upsale_hours_left_threshold', 'renew_hours_private', 'renew_hours_group_low', 'renew_hours_group_high']) and branch_id = pg_temp.cs('CS1')$$);
select is((pg_temp.cls('a', 1) ->> 'below_threshold')::boolean, true, '980: LOP-03 giờ còn 3,5 ≤ ngưỡng 5 thì cảnh báo');
select is((pg_temp.cls('a', 2) ->> 'below_threshold')::boolean, false, '980: LOP-03 giờ còn 20 > ngưỡng thì không');
-- Chặn: không gọi thẳng hàm trong.
select is(pg_temp.err($$select app.enrollment_projected_end(pg_temp.e('1'))$$), '42501', '980 chặn: không gọi thẳng app.enrollment_projected_end');
select is(pg_temp.err($$select app.class_member_projected_end(pg_temp.st(1), pg_temp.c('a'))$$), '42501', '980 chặn: không gọi thẳng app.class_member_projected_end');
select pg_temp.claims(pg_temp.uid('bm5'), 'aal1');
select is(pg_temp.err($$select app.enrollment_record(pg_temp.e('1'))$$), 'HMT_KHONG_TIM_THAY', '980 chặn: Trưởng cơ sở khác không đọc ghi danh CS1');

select * from finish();
rollback;
