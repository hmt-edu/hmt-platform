-- C-30-05 (migration 731): cờ buổi «Đã xuất báo cáo lớp» (BA Cổng GV 7.5): người, lúc xuất lần cuối; xuất lại ghi đè, giữ nhật ký.
-- Ai xuất: giáo viên, trợ giảng của buổi; CSKH cùng cơ sở xuất thay. Dữ liệu giả; ngày tính từ hôm nay.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();
create function pg_temp.rev_avg(p uuid) returns numeric language sql security definer as $$ select app.review_average(p) $$;
create function pg_temp.rc_count(p text, p_like text default null) returns integer language sql security definer as $$ select count(*)::int from app.review_criteria_for_subject(p) where p_like is null or code like p_like $$;

-- Migration 577: hàm trợ giúp không cấp cho authenticated; bài kiểm gọi qua hàm bọc chạy bằng quyền chủ (pg_temp).
create function pg_temp.session_pending_reason(p uuid) returns text language sql security definer as $$ select app.session_pending_reason(p) $$;
grant execute on function pg_temp.session_pending_reason(uuid) to public;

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
-- Q-198: đặt rõ nhánh Bật (không dựa vào mặc định): Done cần nhận xét, điểm.
select pg_temp.sudo($$update app.setting_def set value = 'true' where key = 'session_done_requires_review'$$);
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
create function pg_temp.st(p_n integer) returns uuid language sql stable security definer as $$ select id from app.student where code = 'HSC3005' || p_n $$;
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

-- Từ đây chạy với vai trò đăng nhập thật (RLS và quyền gọi hàm có hiệu lực).
set local role authenticated;

-- ---------- Hồ sơ giả ----------
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHC3005', 'Phụ huynh giả D2', '0900731002', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSC3005' || n, (select id from app.parent where code = 'PHC3005'), 'Em giả D2 ' || n, 2012, pg_temp.cs('CS1') from generate_series(1, 6) n$$);
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
-- Buổi 4 (quá khứ) để Nháp; lớp f một buổi tương lai: dùng cho ca chặn theo trạng thái và giờ buổi.
select pg_temp.mkclass('p', 'CB', pg_temp.past(), 4);
select pg_temp.mkclass('f', 'CB', pg_temp.fut(), 1);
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

create function pg_temp.mark(p_n integer) returns jsonb language sql as $$ select app.mark_class_report_exported(pg_temp.s('p', p_n)) $$;
grant execute on function pg_temp.mark(integer) to public;

-- ================= Chưa xuất =================
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is((select count(*)::int from app.session_class_report where session_id = pg_temp.s('p', 1)), 0, 'Chưa xuất: buổi không có cờ Đã xuất báo cáo lớp');

-- ================= Giáo viên của buổi xuất =================
select is((pg_temp.mark(1) ->> 'export_count')::int, 1, 'Đúng: giáo viên của buổi xuất báo cáo lớp, lần 1');
select is((select last_exported_by from app.session_class_report where session_id = pg_temp.s('p', 1)), pg_temp.uid('gv1'), 'Cờ buổi ghi người xuất');
select isnt((select last_exported_at from app.session_class_report where session_id = pg_temp.s('p', 1)), null, 'Cờ buổi ghi lúc xuất');
select is((select count(*)::int from app.session_class_report_export where session_id = pg_temp.s('p', 1)), 1, 'Mỗi lần xuất một dòng nhật ký');
select is((select count(*)::int from app.session_student_review where session_id = pg_temp.s('p', 1) and exported), 0,
          'Xuất báo cáo lớp không bật cờ Đã xuất từng em (cờ từng em chỉ để theo dõi)');

-- ================= CSKH cùng cơ sở xuất thay: ghi đè lần cuối, giữ nhật ký =================
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select is((pg_temp.mark(1) ->> 'export_count')::int, 2, 'Đúng: CSKH cùng cơ sở xuất thay (lần 2)');
select is((select last_exported_by from app.session_class_report where session_id = pg_temp.s('p', 1)), pg_temp.uid('cskh1'), 'Xuất lại: ghi đè người xuất lần cuối');
select is((select count(*)::int from app.session_class_report_export where session_id = pg_temp.s('p', 1)), 2, 'Xuất lại: nhật ký giữ cả hai lần');
-- Trong bài kiểm thử cả hai lần cùng một giao dịch nên cùng now(): so tập hợp người xuất, không so thứ tự.
select is((select array_agg(u.key order by u.key) from app.session_class_report_export e join pg_temp.u u on u.id = e.exported_by
            where e.session_id = pg_temp.s('p', 1)), array['cskh1', 'gv1'], 'Nhật ký ghi đúng người từng lần');
select is((select count(*)::int from app.session_class_report), 1, 'CSKH cùng cơ sở đọc được cờ buổi');

-- ================= Bị chặn =================
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is(pg_temp.err($$select pg_temp.mark(1)$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: giáo viên không được phân công buổi không xuất được');
select is((select count(*)::int from app.session_class_report), 0, 'RLS: giáo viên khác không đọc được cờ buổi');
select is((select count(*)::int from app.session_class_report_export), 0, 'RLS: giáo viên khác không đọc được nhật ký xuất');
select pg_temp.claims(pg_temp.uid('bm5'), 'aal1');
select is(pg_temp.err($$select pg_temp.mark(1)$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: quản lý cơ sở khác không xuất được');
select is(pg_temp.err($$select app.mark_class_report_exported(gen_random_uuid())$$), 'HMT_KHONG_TIM_THAY', 'Chặn: buổi không có');

-- ================= Chặn theo trạng thái và giờ buổi (R-GV-22) =================
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.err($$select pg_temp.mark(4)$$), 'HMT_BUOI_CHUA_XUAT_DUOC', 'Chặn: buổi Nháp chưa xuất báo cáo lớp');
select pg_temp.sudo($$update app.class_session set status_code = 'HUY_CO_PHI' where id = pg_temp.s('p', 4)$$);
select is(pg_temp.err($$select pg_temp.mark(4)$$), 'HMT_BUOI_CHUA_XUAT_DUOC', 'Chặn: buổi Huỷ không xuất báo cáo lớp');
select pg_temp.sudo($$update app.class_session set status_code = 'DA_CHOT' where id = pg_temp.s('f', 1)$$);
select is(pg_temp.err($$select app.mark_class_report_exported(pg_temp.s('f', 1))$$), 'HMT_BUOI_CHUA_XUAT_DUOC',
          'Chặn: buổi Đã chốt nhưng chưa tới giờ học');
select is((select count(*)::int from app.session_class_report where session_id in (pg_temp.s('p', 4), pg_temp.s('f', 1))), 0,
          'Buổi bị chặn không có cờ Đã xuất báo cáo lớp');
select is((select count(*)::int from app.session_class_report_export where session_id in (pg_temp.s('p', 4), pg_temp.s('f', 1))), 0,
          'Buổi bị chặn không có dòng nhật ký xuất');
select pg_temp.sudo($$update app.class_session set session_date = current_date - 1 where id = pg_temp.s('f', 1)$$);
-- Mig 884: buổi phải còn ít nhất một em đang học mới xuất được báo cáo lớp; lớp f chưa ghi danh nên thêm một em giả.
select pg_temp.sudo($$insert into app.session_attendance (session_id, class_id, branch_id, student_id)
  values (pg_temp.s('f', 1), pg_temp.c('f'), pg_temp.cs('CS1'), pg_temp.st(4))$$);
select is((app.mark_class_report_exported(pg_temp.s('f', 1)) ->> 'export_count')::int, 1, 'Đúng: buổi Đã chốt đã tới giờ xuất được');
select is(pg_temp.err($$insert into app.session_class_report_export (session_id, branch_id, exported_by) values (pg_temp.s('p', 1), pg_temp.cs('CS1'), pg_temp.uid('bm5'))$$),
          '42501', 'Chặn: không ghi thẳng vào nhật ký xuất (chỉ qua hàm)');
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select is(pg_temp.err($$update app.session_class_report set export_count = 9 where session_id = pg_temp.s('p', 1)$$), '42501', 'Chặn: không sửa thẳng cờ buổi');

select * from finish();
rollback;
