-- Migration 968 (Q-135): bảo lưu theo ngày bắt đầu và ngày học lại; lịch hằng ngày; danh sách buổi loại bảo lưu phủ ngày.
-- Luật: R-GD-09 (tối đa reservation_max_months, giữ giờ), Q-135 (lùi tối đa reservation_backdate_max_days, không trước buổi có mặt gần nhất),
-- R-GIO-03 (bảo lưu không vào danh sách buổi). Dữ liệu giả; phần dựng chép từ bài 234.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d968.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d968.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('bm5', 'CS5'), ('cskh1', 'CS1'), ('sales1', 'CS1'), ('gv1', 'CS1'), ('gv2', 'CS1'), ('gv5', 'CS5')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('bm5', 'BRANCH_MANAGER'), ('cskh1', 'CSKH'),
  ('sales1', 'SALES'), ('gv1', 'TEACHER'), ('gv2', 'TEACHER'), ('gv5', 'TEACHER')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select m, id, true from app.branch, (values ('VAN_HANH_LOP'), ('CHUYEN_LOP')) v (m) where code in ('CS1', 'CS5')
  on conflict (module_code, branch_id) do update set enabled = true$$);
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
create function pg_temp.mon() returns date language sql stable as $$ select (date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh')::date) + interval '14 days')::date $$;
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
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHD210', 'Phụ huynh giả D210', '0900210001', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSD210' || n, (select id from app.parent where code = 'PHD210'), 'Em giả D210 ' || n, 2012, pg_temp.cs('CS1') from generate_series(1, 5) n$$);
create function pg_temp.st(p_n integer) returns uuid language sql stable security definer as $$ select id from app.student where code = 'HSD210' || p_n $$;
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

-- Từ đây chạy với vai trò đăng nhập thật (RLS và quyền gọi hàm có hiệu lực).
set local role authenticated;
-- Hai gói giả: Toán khối 8 và Lý khối 8 (seed chỉ có gói khối 9).
select pg_temp.sudo($$insert into app.sales_package (code, name, package_type_code, subject_code, grade_from_code, grade_to_code)
  values ('LC-TOAN-K08', 'Toán lớp 8 giả', 'LC', 'TOAN', 'K08', null), ('LC-LY-K08', 'Lý lớp 8 giả', 'LC', 'LY', 'K08', null)$$);
select pg_temp.sudo($$create function pg_temp.withhours(p_class uuid) returns text[] language sql security definer as 'select app.class_students_with_hours(p_class)'$$);
select pg_temp.sudo($$grant execute on function pg_temp.withhours(uuid) to public$$);
-- ---------- Lớp mẫu ----------
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.mkclass('a', 'CS1', 1, pg_temp.mon(), 1, 2);          -- thứ Hai, hàng tuần, tối đa 2
select pg_temp.mkclass('b', 'CS1', 1, pg_temp.mon(), 1, 0, 'TOAN', 'gv2');  -- cùng giờ với A: trùng (808: giáo viên khác để tránh trùng giờ giáo viên)
select pg_temp.mkclass('c', 'CS1', 2, pg_temp.mon() + 1, 1, 0);      -- thứ Ba
select pg_temp.mkclass('d', 'CS1', 3, pg_temp.mon() + 2, 2, 0, 'DAI');  -- luân phiên: thứ Tư, 2 tuần, bắt đầu tuần 1
select pg_temp.mkclass('e', 'CS1', 3, pg_temp.mon() + 9, 2, 0, 'HINH'); -- luân phiên: thứ Tư, 2 tuần, bắt đầu tuần 2
select pg_temp.mkclass('n', 'CS1', 4, pg_temp.mon() + 3, 1, 0);      -- lớp Nháp (chưa duyệt)
select pg_temp.approve('a');
select pg_temp.approve('b');
select pg_temp.approve('c');
select pg_temp.approve('d');
select pg_temp.approve('e');
select pg_temp.claims(pg_temp.uid('bm5'), 'aal1');
select pg_temp.mkclass('x5', 'CS5', 1, pg_temp.mon(), 1, 0, 'TOAN', 'gv5');  -- (808: tránh trùng giờ giáo viên)
select pg_temp.approve('x5');

-- ================= Mã ghi danh =================
select pg_temp.sudo($$create function pg_temp.gdcode() returns text language sql security definer as 'select app.issue_enrollment_code()'$$);
select pg_temp.sudo($$grant execute on function pg_temp.gdcode() to public$$);
select ok(pg_temp.gdcode() ~ '^GD\d{6}$', 'Mã ghi danh GD + 6 số (spec 02)');

-- ================= Chỗ còn lại, xếp lớp (R-GD-05, 06, 08) =================
select pg_temp.sudo($$select pg_temp.mke('1', 1)$$);
select pg_temp.sudo($$select pg_temp.mke('2', 2)$$);
select pg_temp.sudo($$select pg_temp.mke('3', 3)$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
create temp table tr (key text primary key, id uuid);
grant all on tr to public;
create function pg_temp.t(p_key text) returns uuid language sql stable as $$ select id from tr where key = p_key $$;
grant execute on all functions in schema pg_temp to public;

select pg_temp.sudo($$create function pg_temp.ah(p_enr uuid, p_months integer, p_reason text, p_ext uuid default null) returns uuid language sql security definer as 'select app.apply_enrollment_hold(p_enr, p_months, p_reason, null, ''PNV-TEST'', p_ext)'$$);
select pg_temp.sudo($$create function pg_temp.ac(p_enr uuid, p_to uuid, p_date date, p_kind text, p_reason text) returns uuid language sql security definer as 'select app.apply_class_transfer(p_enr, p_to, p_date, p_kind, p_reason, null, ''PNV-TEST'')'$$);
select pg_temp.sudo($$grant execute on function pg_temp.ah(uuid, integer, text, uuid), pg_temp.ac(uuid, uuid, date, text, text) to public$$);
create temp table ap (key text primary key, id uuid);
grant all on ap to public;
create function pg_temp.p(p_key text) returns uuid language sql stable as $$ select id from ap where key = p_key $$;
grant execute on function pg_temp.p(text) to public;
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');

select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
do $$
declare r record;
begin
  for r in select * from (values ('1', 'a', 0), ('2', 'a', 0), ('3', 'c', 1)) v (k, cls, plus) loop
    if (select status_code from app.enrollment where id = pg_temp.e(r.k)) = 'CHO_XEP_LOP' then
      perform app.assign_enrollment_class(pg_temp.e(r.k), pg_temp.c(r.cls), pg_temp.mon() + r.plus);
    end if;
  end loop;
end $$;

select pg_temp.sudo($$insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours)
  select pg_temp.e(k), (select id from app.branch where code = 'CS1'), 'DAU_KY', 5 from (values ('1'), ('2')) v (k)$$);


select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'BAO_LUU', id, true from app.branch where code in ('CS1', 'CS5') on conflict (module_code, branch_id) do update set enabled = true$$);
select pg_temp.sudo($$select pg_temp.mke('4', 4)$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select app.assign_enrollment_class(pg_temp.e('4'), pg_temp.c('c'), pg_temp.mon() + 1);

-- Hàm bọc chạy bằng quyền chủ (hàm 968 là nội bộ).
select pg_temp.sudo($$create function pg_temp.today() returns date language sql stable as 'select (now() at time zone ''Asia/Ho_Chi_Minh'')::date'$$);
select pg_temp.sudo($$create function pg_temp.ahd(p_enr uuid, p_start date, p_ret date, p_ext uuid default null) returns uuid language sql security definer
  as 'select app.apply_enrollment_hold_dates(p_enr, p_start, p_ret, ''BAN_THI'', null, ''PNV-968'', p_ext)'$$);
select pg_temp.sudo($$create function pg_temp.run() returns jsonb language sql security definer as 'select app.run_enrollment_hold_schedule()'$$);
select pg_temp.sudo($$create function pg_temp.est(p_enr uuid) returns text language sql stable security definer as 'select status_code from app.enrollment where id = p_enr'$$);
select pg_temp.sudo($$create function pg_temp.hs(p_id uuid) returns text language sql stable security definer
  as 'select status_code || ''/'' || coalesce(end_kind, '''') || ''/'' || coalesce(return_status_code, '''') from app.enrollment_hold where id = p_id'$$);
select pg_temp.sudo($$create function pg_temp.onhold(p_enr uuid, p_d date) returns boolean language sql stable security definer as 'select app.enrollment_on_hold_at(p_enr, p_d)'$$);
select pg_temp.sudo($$create function pg_temp.resume(p_enr uuid) returns uuid language sql security definer as 'select app.apply_enrollment_resume(p_enr, ''BAN_THI'', null, ''PNV-968'')'$$);
select pg_temp.sudo($$create function pg_temp.hset(p_id uuid, p_start date, p_end date) returns void language sql security definer
  as 'update app.enrollment_hold set start_date = p_start, end_date = p_end where id = p_id'$$);
select pg_temp.sudo($$create function pg_temp.jobs() returns integer language sql security definer as 'select count(*)::int from cron.job where jobname = ''hmt-enrollment-hold-daily'''$$);
select pg_temp.sudo($$create function pg_temp.lastrun() returns text language sql security definer
  as 'select concat_ws(''|'', count(*) filter (where finished_at is not null), count(*) filter (where jsonb_array_length(errors) > 0)) from app.enrollment_hold_run where started_at = now()'$$);
-- Chat 00:10 23/12: chỉ đếm lượt của chính bài này (started_at = thời điểm giao dịch của bài), không lẫn lượt lịch 00:05 thật đã ghi trong DB.
select pg_temp.sudo($$grant execute on all functions in schema pg_temp to public$$);
create temp table hd (key text primary key, id uuid);
grant all on hd to public;
create function pg_temp.h(p_key text) returns uuid language sql stable as $$ select id from hd where key = p_key $$;
grant execute on function pg_temp.h(text) to public;

-- ---------- Luật ngày ----------
select is(pg_temp.err($$select pg_temp.ahd(pg_temp.e('1'), pg_temp.today() + 10, pg_temp.today() + 10)$$), 'HMT_BAO_LUU_NGAY_SAI', '968 chặn: ngày học lại phải sau ngày bắt đầu');
select is(pg_temp.err($$select pg_temp.ahd(pg_temp.e('1'), pg_temp.today() - 5, pg_temp.today())$$), 'HMT_BAO_LUU_NGAY_SAI', '968 chặn: ngày học lại phải sau hôm nay');
select is(pg_temp.err($$select pg_temp.ahd(pg_temp.e('1'), pg_temp.today(), (pg_temp.today() + interval '7 months')::date)$$), 'HMT_BAO_LUU_QUA_THOI_GIAN', 'R-GD-09 chặn: quá reservation_max_months');
select is(pg_temp.err($$select pg_temp.ahd(pg_temp.e('1'), pg_temp.today() - 31, pg_temp.today() + 20)$$), 'HMT_BAO_LUU_LUI_QUA_XA', 'Q-135 chặn: lùi ngày bắt đầu quá 30 ngày');
-- Em 4 có mặt ở một buổi 5 ngày trước (dữ liệu giả).
select pg_temp.sudo($$update app.class_session set session_date = pg_temp.today() - 5 where id = (select id from app.class_session where class_id = pg_temp.c('c') order by session_date limit 1)$$);
select pg_temp.sudo($$insert into app.session_attendance (session_id, class_id, branch_id, student_id, enrollment_id, teacher_status_code)
  select s.id, s.class_id, s.branch_id, pg_temp.st(4), pg_temp.e('4'), 'CO_MAT' from app.class_session s where s.class_id = pg_temp.c('c') and s.session_date = pg_temp.today() - 5$$);
select is(pg_temp.err($$select pg_temp.ahd(pg_temp.e('4'), pg_temp.today() - 10, pg_temp.today() + 20)$$), 'HMT_BAO_LUU_TRUOC_BUOI_CO_MAT', 'Q-135 chặn: ngày bắt đầu trước buổi gần nhất em có mặt');

-- ---------- Lùi ngày: có hiệu lực ngay ----------
select lives_ok($$insert into hd select 'b4', pg_temp.ahd(pg_temp.e('4'), pg_temp.today() - 3, pg_temp.today() + 20)$$, 'Q-135: lùi ngày bắt đầu sau buổi có mặt gần nhất thì được');
select is(pg_temp.hs(pg_temp.h('b4')), 'DANG_BAO_LUU//DA_XEP_LOP', '968: bắt đầu đã qua thì Đang bảo lưu ngay, nhớ tình trạng cũ');
select is(pg_temp.est(pg_temp.e('4')), 'BAO_LUU', '968: ghi danh sang Bảo lưu ngay');
select is((select end_date from app.enrollment_hold where id = pg_temp.h('b4')), pg_temp.today() + 20, '968: hết hạn = ngày học lại');
select is((select months from app.enrollment_hold where id = pg_temp.h('b4')), null, '968: không còn số tháng');
-- Gia hạn: bắt đầu nối từ ngày học lại của bản đang chạy.
select lives_ok($$insert into hd select 'g4', pg_temp.ahd(pg_temp.e('4'), null, pg_temp.today() + 40, pg_temp.h('b4'))$$, '968: gia hạn chỉ chọn ngày học lại mới');
select is(pg_temp.hs(pg_temp.h('b4')), 'KET_THUC/GIA_HAN/DA_XEP_LOP', '968: bản cũ kết thúc kiểu gia hạn');
select is((select start_date from app.enrollment_hold where id = pg_temp.h('g4')), pg_temp.today() + 20, '968: bản gia hạn bắt đầu ở ngày học lại cũ');

-- ---------- Bắt đầu ở tương lai ----------
select lives_ok($$insert into hd select 'f1', pg_temp.ahd(pg_temp.e('1'), pg_temp.mon(), pg_temp.mon() + 14)$$, '968: bảo lưu bắt đầu ở tương lai');
select is(pg_temp.hs(pg_temp.h('f1')), 'CHO_BAT_DAU//', '968: bản ghi Chờ bắt đầu');
select is(pg_temp.est(pg_temp.e('1')), 'DA_XEP_LOP', '968: ghi danh giữ tình trạng tới ngày bắt đầu');
select ok(pg_temp.onhold(pg_temp.e('1'), pg_temp.mon() + 7) and not pg_temp.onhold(pg_temp.e('1'), pg_temp.mon() - 1) and not pg_temp.onhold(pg_temp.e('1'), pg_temp.mon() + 14),
          '968: bảo lưu phủ từ ngày bắt đầu tới trước ngày học lại');
select is(pg_temp.err($$select pg_temp.ahd(pg_temp.e('1'), pg_temp.mon() + 20, pg_temp.mon() + 30)$$), 'HMT_BAO_LUU_DANG_MO', '968 chặn: đã có bảo lưu chờ bắt đầu');
-- Danh sách buổi: buổi của lớp A trong khoảng bảo lưu không có em 1 (R-GIO-03), dù ghi danh chưa đổi tình trạng.
select pg_temp.sudo($$select app.build_session_roster((select id from app.class_session where class_id = pg_temp.c('a') and session_date = pg_temp.mon() + 7))$$);
select is((select count(*)::int from app.session_attendance
            where session_id = (select id from app.class_session where class_id = pg_temp.c('a') and session_date = pg_temp.mon() + 7)
              and enrollment_id = pg_temp.e('1') and is_active),
          0, 'R-GIO-03: bảo lưu đã duyệt phủ ngày buổi thì không vào danh sách');

-- ---------- Lịch hằng ngày ----------
select is((pg_temp.run() ->> 'started')::int, 0, '968: chưa tới ngày thì lịch không bắt đầu');
-- Lịch trễ 2 ngày: ngày bắt đầu đã qua 2 ngày.
select pg_temp.hset(pg_temp.h('f1'), pg_temp.today() - 2, pg_temp.today() + 14);
select is((pg_temp.run() ->> 'started')::int, 1, '968: lịch trễ vẫn bắt đầu bảo lưu ở lượt sau');
select is(pg_temp.hs(pg_temp.h('f1')) || ' ' || pg_temp.est(pg_temp.e('1')), 'DANG_BAO_LUU//DA_XEP_LOP BAO_LUU', '968: bắt đầu thì ghi danh Bảo lưu, nhớ tình trạng cũ');
select is(pg_temp.run() - 'errors', '{"ended": 0, "started": 0, "cancelled": 0}'::jsonb, '968: chạy hai lần không đổi kết quả');
-- Tới ngày học lại.
select pg_temp.hset(pg_temp.h('f1'), pg_temp.today() - 3, pg_temp.today());
select is((pg_temp.run() ->> 'ended')::int, 1, '968: tới ngày học lại thì lịch kết thúc bảo lưu');
select is(pg_temp.hs(pg_temp.h('f1')) || ' ' || pg_temp.est(pg_temp.e('1')), 'KET_THUC/HET_HAN/DA_XEP_LOP DA_XEP_LOP', '968: ghi danh về tình trạng trước bảo lưu');
-- Lịch trễ qua cả hai ngày: bắt đầu rồi kết thúc trong cùng lượt.
select lives_ok($$insert into hd select 'f2', pg_temp.ahd(pg_temp.e('3'), pg_temp.mon() + 1, pg_temp.mon() + 15)$$, '968: bảo lưu tương lai cho em 3');
select pg_temp.hset(pg_temp.h('f2'), pg_temp.today() - 5, pg_temp.today() - 1);
select is(pg_temp.run() - 'errors', '{"ended": 1, "started": 1, "cancelled": 0}'::jsonb, '968: lịch trễ qua cả ngày học lại thì bắt đầu rồi kết thúc trong một lượt');
select is(pg_temp.hs(pg_temp.h('f2')) || ' ' || pg_temp.est(pg_temp.e('3')), 'KET_THUC/HET_HAN/DA_XEP_LOP DA_XEP_LOP', '968: ghi danh em 3 về như cũ');
-- Chat 19:28 điểm 2: ghi danh rời Đang học/Đã xếp lớp thì bản Chờ bắt đầu bị huỷ ngay (trigger), kèm lý do.
select lives_ok($$insert into hd select 'f3', pg_temp.ahd(pg_temp.e('3'), pg_temp.mon() + 1, pg_temp.mon() + 15)$$, '968: bảo lưu tương lai thứ hai cho em 3');
select pg_temp.sudo($$update app.enrollment set status_code = 'DUNG' where id = pg_temp.e('3')$$);
select is(pg_temp.hs(pg_temp.h('f3')), 'HUY//', '968: ghi danh Dừng thì huỷ bản Chờ bắt đầu');
select ok((select note like '%Huỷ: ghi danh sang%' from app.enrollment_hold where id = pg_temp.h('f3')), '968: bản huỷ ghi lý do');
-- Lịch đêm gặp ghi danh không còn học (trigger không chạy, ví dụ dữ liệu sửa tay): huỷ, không kẹt.
select pg_temp.sudo($$update app.enrollment set status_code = 'DA_XEP_LOP' where id = pg_temp.e('3')$$);
select lives_ok($$insert into hd select 'f5', pg_temp.ahd(pg_temp.e('3'), pg_temp.mon() + 1, pg_temp.mon() + 15)$$, '968: bảo lưu tương lai thứ ba cho em 3');
select pg_temp.sudo($$alter table app.enrollment disable trigger enrollment_cancel_pending_holds$$);
select pg_temp.sudo($$update app.enrollment set status_code = 'CHO_XEP_LOP' where id = pg_temp.e('3')$$);
select pg_temp.sudo($$alter table app.enrollment enable trigger enrollment_cancel_pending_holds$$);
select pg_temp.hset(pg_temp.h('f5'), pg_temp.today(), pg_temp.today() + 14);
select is((pg_temp.run() ->> 'cancelled')::int, 1, '968: lịch đêm huỷ bản tới ngày mà ghi danh không còn học');
select is(pg_temp.hs(pg_temp.h('f5')), 'HUY//', '968: bản đó ở Huỷ, không kẹt Chờ bắt đầu');
select is(pg_temp.lastrun(), '6|0', '968: mỗi lượt (6 lượt) có nhật ký, không dòng lỗi');
-- Chuyển lớp xong thì huỷ bản Chờ bắt đầu.
select pg_temp.sudo($$select pg_temp.mke('6', 5)$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select app.assign_enrollment_class(pg_temp.e('6'), pg_temp.c('c'), pg_temp.mon() + 8);
select pg_temp.sudo($$insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours) values (pg_temp.e('6'), pg_temp.cs('CS1'), 'DAU_KY', 5)$$);
select lives_ok($$insert into hd select 'f6', pg_temp.ahd(pg_temp.e('6'), pg_temp.mon() + 20, pg_temp.mon() + 40)$$, '968: bảo lưu tương lai cho em 6');
select pg_temp.sudo($$select app.apply_class_transfer(pg_temp.e('6'), pg_temp.c('b'), pg_temp.mon() + 7, 'DOI_GIO', 'KHAC', null, 'PNV-968')$$);
select is(pg_temp.hs(pg_temp.h('f6')), 'HUY//', '968: chuyển lớp thì huỷ bản Chờ bắt đầu');

-- Chat 19:28 điểm 1: bản nạp dữ liệu cũ tới hạn thì lịch đêm KHÔNG tự kết thúc.
select pg_temp.sudo($$select pg_temp.mke('7', 1)$$);
select pg_temp.sudo($$update app.enrollment set status_code = 'BAO_LUU' where id = pg_temp.e('7')$$);
select pg_temp.sudo($$with x as (insert into app.enrollment_hold (enrollment_id, student_id, branch_id, kind_code, months, start_date, end_date,
  return_status_code, reason_code, note, status_code, approved_at, is_legacy_import)
  select id, student_id, branch_id, 'MOI', 3, pg_temp.today() - 100, pg_temp.today() - 1, 'DANG_HOC', 'KHAC', 'Nạp dữ liệu cũ', 'DANG_BAO_LUU', now(), true
    from app.enrollment where id = pg_temp.e('7') returning id) insert into hd select 'L7', id from x$$);
select is((pg_temp.run() ->> 'ended')::int, 0, '968: lịch đêm không tự kết thúc bản nạp dữ liệu cũ');
select is(pg_temp.hs(pg_temp.h('L7')) || ' ' || pg_temp.est(pg_temp.e('7')), 'DANG_BAO_LUU//DANG_HOC BAO_LUU', '968: bản nạp cũ và ghi danh giữ nguyên chờ CSKH xác nhận');

-- Chat 19:28 điểm 3: bảo lưu bắt đầu thì gỡ em khỏi buổi Đã chốt chưa Done trong khoảng (trả giờ giữ chỗ); buổi Done không đụng.
select pg_temp.sudo($$select pg_temp.mke('8', 2)$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select app.assign_enrollment_class(pg_temp.e('8'), pg_temp.c('c'), pg_temp.mon() + 8);
select pg_temp.sudo($$create temp table ss as select id, row_number() over (order by session_date) n from app.class_session where class_id = pg_temp.c('c') and session_date > pg_temp.today() order by session_date limit 2$$);
select pg_temp.sudo($$update app.class_session set session_date = pg_temp.today() + 2, status_code = 'DA_CHOT' where id = (select id from ss where n = 1)$$);
select pg_temp.sudo($$update app.class_session set session_date = pg_temp.today() + 3, status_code = 'DONE' where id = (select id from ss where n = 2)$$);
select pg_temp.sudo($$insert into app.session_attendance (session_id, class_id, branch_id, student_id, enrollment_id)
  select s.id, s.class_id, s.branch_id, pg_temp.st(2), pg_temp.e('8') from app.class_session s where s.id in (select id from ss)$$);
select pg_temp.sudo($$create function pg_temp.act(p_n integer) returns text language sql stable security definer
  as 'select concat_ws(''|'', is_active::text, excluded_reason) from app.session_attendance where enrollment_id = pg_temp.e(''8'') and session_id = (select id from ss where n = p_n)'$$);
select pg_temp.sudo($$grant execute on function pg_temp.act(integer) to public$$);
select lives_ok($$insert into hd select 'b8', pg_temp.ahd(pg_temp.e('8'), pg_temp.today(), pg_temp.today() + 20)$$, '968: bảo lưu bắt đầu hôm nay cho em 8');
select is(pg_temp.act(1), 'false|BAO_LUU', '968: gỡ em khỏi buổi Đã chốt chưa Done trong khoảng (trả giờ giữ chỗ)');
select is(pg_temp.act(2), 'true', '968: buổi Done không đụng');

-- ---------- Tiếp tục học khi chưa bắt đầu ----------
select lives_ok($$insert into hd select 'f4', pg_temp.ahd(pg_temp.e('1'), pg_temp.mon(), pg_temp.mon() + 14)$$, '968: bảo lưu tương lai cho em 1');
select is(pg_temp.resume(pg_temp.e('1')), pg_temp.h('f4'), '968: tiếp tục học huỷ bảo lưu chưa bắt đầu');
select is(pg_temp.hs(pg_temp.h('f4')) || ' ' || pg_temp.est(pg_temp.e('1')), 'KET_THUC/QUAY_LAI_SOM/ DA_XEP_LOP', '968: ghi danh không đổi');
select is((select count(*)::int from app.enrollment_class where enrollment_id = pg_temp.e('1') and end_date is null), 1, '968: không đóng dòng xếp lớp');

-- ---------- Quyền, lịch ----------
select is(pg_temp.err($$select app.apply_enrollment_hold_dates(pg_temp.e('1'), current_date, current_date + 10, 'BAN_THI')$$), '42501', '968 chặn: không gọi thẳng hàm áp dụng');
select is(pg_temp.err($$select app.run_enrollment_hold_schedule()$$), '42501', '968 chặn: người dùng không chạy lịch');
select is(pg_temp.err($$select app.hold_task_backdate_sessions(gen_random_uuid())$$), 'HMT_KHONG_TIM_THAY', '968: phiếu không có thì báo không tìm thấy');
select is(pg_temp.jobs(), 1, '968: có lịch hằng ngày 00:05 giờ Việt Nam');

select * from finish();
rollback;
