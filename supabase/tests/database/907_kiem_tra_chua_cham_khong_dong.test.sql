-- Mig 907 (KHO 10.8, Q-59): buổi Kiểm tra không Hoàn thành khi còn em Đã làm bài chưa có điểm, kể cả khi tham số
-- session_done_requires_review Tắt (Q-198); buổi thường giữ nguyên. Luật: Q-59, R-GIO-06, R-V2-20. Dữ liệu giả; ngày tính từ hôm nay.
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
insert into u (key) values ('admin'), ('bm1'), ('bm5'), ('cskh1'), ('sales1'), ('gv1'), ('gv2');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d1c.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d1c.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('bm5', 'CS5'), ('cskh1', 'CS1'), ('sales1', 'CS1'), ('gv1', 'CS1'), ('gv2', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('bm5', 'BRANCH_MANAGER'), ('cskh1', 'CSKH'),
  ('sales1', 'SALES'), ('gv1', 'TEACHER'), ('gv2', 'TEACHER')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code in ('CS1', 'CS5')
  on conflict (module_code, branch_id) do update set enabled = true$$);
-- Q-198: đặt rõ nhánh Tắt như đang chạy: Done không đòi nhận xét, BTVN.
select pg_temp.sudo($$update app.setting_def set value = 'false' where key = 'session_done_requires_review'$$);
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
-- Thứ Hai 4 tuần trước (buổi quá khứ để Done được) và thứ Hai 2 tuần sau (buổi tương lai).
create function pg_temp.past() returns date language sql stable as $$ select (date_trunc('week', current_date) - interval '28 days')::date $$;
create function pg_temp.fut() returns date language sql stable as $$ select (date_trunc('week', current_date) + interval '14 days')::date $$;
create temp table cl (key text primary key, id uuid);
grant all on cl to public;
create function pg_temp.c(p_key text) returns uuid language sql stable as $$ select id from cl where key = p_key $$;
create function pg_temp.mkclass(p_key text, p_type text, p_first date, p_total integer, p_teacher text default 'gv1') returns void language plpgsql as $$
declare v jsonb;
begin
  v := app.create_class(jsonb_build_object('branch_id', pg_temp.cs('CS1'), 'year_code', '2627', 'subject_code', 'TOAN', 'grade_code', 'K08',
    'class_type_code', p_type, 'level_code', case when p_type = 'LR' then null else 'A' end, 'max_students', 0, 'start_date', p_first,
    'total_sessions', p_total,
    'slots', jsonb_build_array(jsonb_build_object('weekday', 1, 'start_time', '18:00', 'end_time', '19:30', 'repeat_weeks', 1,
                                                  'first_date', p_first, 'teacher_id', pg_temp.uid(p_teacher)))));
  insert into cl values (p_key, (v ->> 'id')::uuid);
  perform app.transition_class((v ->> 'id')::uuid, 'DA_TRINH');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_XAC_NHAN');
  perform app.transition_class((v ->> 'id')::uuid, 'DA_DUYET');
end $$;
-- Buổi thứ n (theo ngày) của lớp.
create function pg_temp.s(p_key text, p_n integer) returns uuid language sql stable security definer as $$
  select id from app.class_session where class_id = pg_temp.c(p_key) and session_no = p_n and status_code not in ('HUY_KHONG_PHI', 'DA_THAY') $$;
create temp table en (key text primary key, id uuid);
grant all on en to public;
create function pg_temp.e(p_key text) returns uuid language sql stable as $$ select id from en where key = p_key $$;
create function pg_temp.st(p_n integer) returns uuid language sql stable security definer as $$ select id from app.student where code = 'HSD1C0' || p_n $$;
-- Ghi danh giả; p_old = true thì lùi ngày tạo 60 ngày (tắt tạm trigger điền cột chuẩn) để vào được danh sách buổi quá khứ (R-GIO-02).
create function pg_temp.mke(p_key text, p_n integer, p_old boolean, p_hours numeric) returns void language plpgsql security definer as $$
declare v_id uuid;
begin
  insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code)
  values ('GDC' || p_key, pg_temp.st(p_n), (select parent_id from app.student where id = pg_temp.st(p_n)), pg_temp.cs('CS1'), 'TOAN')
  returning id into v_id;
  if p_old then
    alter table app.enrollment disable trigger enrollment_fill_standard;
    update app.enrollment set created_at = now() - interval '60 days' where id = v_id;
    alter table app.enrollment enable trigger enrollment_fill_standard;
  end if;
  insert into en values (p_key, v_id);
  if p_hours <> 0 then
    perform app.add_opening_hours(v_id, p_hours, 'DOT-D1C');
  end if;
end $$;
grant execute on all functions in schema pg_temp to public;

create function pg_temp.tt(p_s integer) returns text language sql stable security definer as $$
  select status_code from app.class_session where id = pg_temp.s('p', p_s) $$;
-- Ô vận hành bằng ô giáo viên (R-DD-04) để chỉ còn điều kiện nội dung và điểm quyết định.
create function pg_temp.khop() returns void language sql security definer as $$
  update app.session_attendance set ops_status_code = teacher_status_code
   where session_id in (select id from app.class_session where class_id = pg_temp.c('p')) $$;
create function pg_temp.lich() returns void language plpgsql security definer as $$
begin perform app.auto_complete_sessions(); end $$;
create function pg_temp.lydo(p_s integer) returns text language sql stable security definer as $$
  select app.session_pending_reason(pg_temp.s('p', p_s)) $$;
create function pg_temp.conthieu(p_s integer) returns text language sql stable security definer as $$
  select array_to_string(app.session_missing_items(x, app.session_progress(x)), ', ') from app.class_session x where x.id = pg_temp.s('p', p_s) $$;
create function pg_temp.nhac(p_s integer) returns text language sql stable security definer as $$
  select string_agg(i ->> 'text', '; ') from app.class_session x, lateral jsonb_array_elements(app.session_reminders(x)) i
   where x.id = pg_temp.s('p', p_s) and i ->> 'kind' = 'HOAN_TAT' $$;
grant execute on all functions in schema pg_temp to public;
-- Từ đây chạy với vai trò đăng nhập thật (RLS và quyền gọi hàm có hiệu lực).
set local role authenticated;

-- ---------- Hồ sơ giả ----------
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHD1C01', 'Phụ huynh giả D2', '0900101002', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSD1C0' || n, (select id from app.parent where code = 'PHD1C01'), 'Em giả D2 ' || n, 2012, pg_temp.cs('CS1') from generate_series(1, 6) n$$);
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.mkclass('p', 'CB', pg_temp.past(), 3);
select pg_temp.sudo($$select pg_temp.mke('a', 1, true, 10)$$);
select pg_temp.sudo($$select pg_temp.mke('b', 2, true, 10)$$);
select pg_temp.sudo($$select pg_temp.mke('c', 3, true, 10)$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select app.assign_enrollment_class(pg_temp.e('a'), pg_temp.c('p'), pg_temp.past());
select app.assign_enrollment_class(pg_temp.e('b'), pg_temp.c('p'), pg_temp.past());
select app.assign_enrollment_class(pg_temp.e('c'), pg_temp.c('p'), pg_temp.past());
select app.close_session(pg_temp.s('p', 1));
select app.close_session(pg_temp.s('p', 2));
select app.close_session(pg_temp.s('p', 3));
-- Buổi 2 và 3 là buổi Kiểm tra (R-V2-18, Q-176).
select pg_temp.sudo($$update app.class_session set type_code = 'KIEM_TRA' where id in (pg_temp.s('p', 2), pg_temp.s('p', 3))$$);
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select app.set_attendance_teacher(pg_temp.s('p', n), jsonb_build_array(jsonb_build_object('student_id', pg_temp.st(1), 'status_code', 'CO_MAT'),
  jsonb_build_object('student_id', pg_temp.st(2), 'status_code', 'DI_MUON'), jsonb_build_object('student_id', pg_temp.st(3), 'status_code', 'VANG_CO_PHEP')))
  from generate_series(1, 3) n;


-- Buổi 1 là buổi thường; buổi 2, 3 là buổi Kiểm tra. Em 1 Có mặt, em 2 Đi muộn, em 3 Vắng có phép.
create function pg_temp.cham(p_s integer, p_items jsonb) returns void language sql as $$
  select app.save_exam_grading(pg_temp.s('p', p_s), p_items, '[]', false) $$;
-- Nút chốt buổi của giáo viên: «Tiếp theo», «Về Buổi dạy» gọi hàm này với danh sách rỗng.
create function pg_temp.chot(p_s integer) returns void language sql as $$
  select app.save_attendance_teacher(pg_temp.s('p', p_s), '[]', true) $$;
grant execute on all functions in schema pg_temp to public;

select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select app.set_exam_config(pg_temp.s('p', 2), 'Chương 2', 10, 'TONG', 0, 0, 0);
select app.set_exam_config(pg_temp.s('p', 3), 'Chương 3', 10, 'TONG', 0, 0, 0);
select pg_temp.khop();
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');

-- ================= Tham số Tắt, buổi Kiểm tra chưa chấm: cả ba đường đều không đóng =================
select is(pg_temp.lydo(2), 'Giáo viên chưa chấm điểm kiểm tra 2 em.', 'Tham số Tắt: buổi Kiểm tra vẫn đòi điểm, không đòi nội dung');
select lives_ok($$select pg_temp.chot(2)$$, 'Giáo viên bấm chốt buổi khi chưa chấm: không báo lỗi');
select is(pg_temp.tt(2), 'DA_CHOT', 'Chặn: giáo viên chốt buổi khi chưa chấm thì buổi không đóng');
select is((select completion_stamped_at from app.class_session where id = pg_temp.s('p', 2)), null, 'Chưa chấm thì chưa đóng dấu hoàn tất');
select pg_temp.lich();
select is(pg_temp.tt(2), 'DA_CHOT', 'Chặn: lịch tự Hoàn thành không đóng buổi Kiểm tra chưa chấm');
select is(pg_temp.err($$select pg_temp.sudo($q$select app.mark_session_done(pg_temp.s('p', 2))$q$)$$), 'HMT_BUOI_CHUA_DONE_DUOC', 'Chặn: hàm Hoàn thành từ chối');
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is(app.finish_session(pg_temp.s('p', 2)), '{"done": false, "missing": ["Giáo viên chưa chấm điểm kiểm tra 2 em."]}'::jsonb, 'Chặn: quản lý bấm Hoàn thành tay cũng thấy lý do');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.conthieu(2), 'Điểm 0/2', 'Nhãn «Còn thiếu» nêu điểm dù tham số Tắt');
select is(pg_temp.nhac(2), 'Còn thiếu: Điểm 0/2', 'Việc nhắc giáo viên nêu điểm dù tham số Tắt');

-- ================= Chấm dở, rồi chấm đủ =================
select pg_temp.cham(2, jsonb_build_array(jsonb_build_object('student_id', pg_temp.st(1), 'total', 0)));
select pg_temp.lich();
select is(pg_temp.tt(2) || '|' || pg_temp.lydo(2), 'DA_CHOT|Giáo viên chưa chấm điểm kiểm tra 1 em.', 'Còn một em chưa có điểm thì chưa đóng; điểm 0 là đã chấm');
select pg_temp.cham(2, jsonb_build_array(jsonb_build_object('student_id', pg_temp.st(2), 'status_code', 'KIEM_TRA_BU')));
select is(pg_temp.lydo(2), null, 'Kiểm tra bù và Vắng không chặn');
select pg_temp.chot(2);
select is(pg_temp.tt(2), 'DONE', 'Đúng: chấm đủ thì giáo viên chốt là buổi Hoàn thành');

select pg_temp.cham(3, jsonb_build_array(jsonb_build_object('student_id', pg_temp.st(1), 'total', 8), jsonb_build_object('student_id', pg_temp.st(2), 'total', 7.5)));
select is(pg_temp.tt(3), 'DA_CHOT', 'Tự lưu điểm không đóng buổi (mig 822)');
select pg_temp.lich();
select is(pg_temp.tt(3), 'DONE', 'Đúng: chấm đủ thì lịch tự Hoàn thành đóng buổi');

-- ================= Buổi thường giữ nguyên Q-198 =================
select is(pg_temp.lydo(1), 'Giáo viên chưa nhập nội dung buổi.', 'Buổi thường, tham số Tắt: chỉ đòi nội dung, không đòi nhận xét');
select is(pg_temp.conthieu(1), 'Nội dung', 'Buổi thường: nhãn «Còn thiếu» không nêu nhận xét khi tham số Tắt');
select app.save_session_content(pg_temp.s('p', 1), array['Ôn tập'], null, null, null, false, 'KHONG_GIAO');
select pg_temp.lich();
select is(pg_temp.tt(1), 'DONE', 'Buổi thường có nội dung thì vẫn tự đóng, không chờ nhận xét');

-- ================= Quyền =================
select is(pg_temp.err($$select app.session_exam_missing(x) from app.class_session x where id = pg_temp.s('p', 2)$$), '42501', 'Hàm nội bộ không gọi được từ ngoài');

select * from finish();
rollback;
