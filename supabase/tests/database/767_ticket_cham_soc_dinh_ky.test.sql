-- B-30-31 (migration 767): ticket chăm sóc định kỳ (R-CRM-30) cho tab «Chăm sóc» hồ sơ học sinh (KH05_cham_soc): tạo một kỳ, chống trùng kỳ,
-- đọc tab (Kỳ, Người phụ trách, Cơ sở, Hạn, Trạng thái, Tóm tắt phản hồi, Hài lòng, cảnh báo quá hạn), ghi kết quả; bị chặn theo vai (R-GV-13).
-- Phần dựng chép từ bài 799 (lớp p có ghi danh ở CS1), thêm Kế toán kt1, CSKH cơ sở 5 cskh5. Dữ liệu giả.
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
insert into u (key) values ('admin'), ('bm1'), ('bm5'), ('cskh1'), ('sales1'), ('gv1'), ('gv2'), ('noone'), ('ta1'), ('gv3'), ('kt1'), ('cskh5');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d1c.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d1c.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('bm5', 'CS5'), ('cskh1', 'CS1'), ('sales1', 'CS1'), ('gv1', 'CS1'), ('gv2', 'CS1'), ('noone', 'CS1'), ('ta1', 'CS1'), ('gv3', 'CS1'), ('kt1', 'CS1'), ('cskh5', 'CS5')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('bm5', 'BRANCH_MANAGER'), ('cskh1', 'CSKH'),
  ('sales1', 'SALES'), ('gv1', 'TEACHER'), ('gv2', 'TEACHER'), ('ta1', 'TA'), ('gv3', 'TEACHER'), ('kt1', 'ACCOUNTANT'), ('cskh5', 'CSKH')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code in ('CS1', 'CS5')
  on conflict (module_code, branch_id) do update set enabled = true$$);
-- Q-198: đặt rõ nhánh Bật (không dựa vào mặc định): Done cần nhận xét, điểm.
select pg_temp.sudo($$update app.setting_def set value = 'true' where key = 'session_done_requires_review'$$);
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
-- Thứ Hai 4 tuần trước (buổi quá khứ để Done được) và thứ Hai 2 tuần sau (buổi tương lai).
-- Thứ Hai đầu tiên của tháng trước (ba buổi hằng tuần và buổi +21 ngày đều nằm trong tháng trước, đã qua).
create function pg_temp.past() returns date language sql stable as $$
  select (date_trunc('week', (date_trunc('month', current_date) - interval '1 month')::date + 6))::date $$;
create function pg_temp.pm() returns date language sql stable as $$ select (date_trunc('month', current_date) - interval '1 month')::date $$;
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
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHC3008', 'Phụ huynh giả GV207', '0900738001', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSC3005' || n, (select id from app.parent where code = 'PHC3008'), 'Em giả GV207 ' || n, 2012, pg_temp.cs('CS1') from generate_series(1, 3) n$$);
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
-- Lớp p: gv1 dạy 3 buổi; lớp q: gv2 dạy, gv1 trợ giảng, 1 buổi (không em nào).
select pg_temp.mkclass('p', 'CB', pg_temp.past(), 3);
select pg_temp.mkclass('q', 'CB', pg_temp.past() + 21, 1, 'gv2');
select pg_temp.sudo($$update app.class_session set assistant_id = pg_temp.uid('gv1') where class_id = pg_temp.c('q')$$);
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

select pg_temp.sudo($$update app.class_slot set assistant_id = pg_temp.uid('ta1') where class_id = pg_temp.c('p')$$);
select pg_temp.sudo($$update app.class_session set teacher_id = pg_temp.uid('gv3') where id = pg_temp.s('p', 2)$$);

-- Kỳ tháng này và kỳ hai tháng trước (giờ Việt Nam).
create function pg_temp.kn() returns date language sql stable as $$ select date_trunc('month', (now() at time zone 'Asia/Ho_Chi_Minh')::date)::date $$;
create function pg_temp.kt() returns date language sql stable as $$ select (pg_temp.kn() - interval '2 months')::date $$;
create function pg_temp.care(p_student integer) returns jsonb language sql as $$ select app.list_student_care_tickets(pg_temp.st(p_student)) $$;
create temp table tk (key text primary key, id uuid);
grant all on tk to public;
create function pg_temp.t(p_key text) returns uuid language sql stable as $$ select id from tk where key = p_key $$;
create function pg_temp.row_of(p uuid) returns app.ticket language sql stable security definer as $$ select * from app.ticket where id = p $$;
create function pg_temp.redacted_period(p uuid) returns date language sql stable as $$
  select r.care_period from app.ticket_rows_redacted() r where r.id = p $$;
grant execute on all functions in schema pg_temp to public;

select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'AFTERSALE', id, true from app.branch where code in ('CS1', 'CS5')
  on conflict (module_code, branch_id) do update set enabled = true$$);
-- ================= Tạo ticket chăm sóc một kỳ (R-CRM-30) =================
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
insert into tk select 'now1', (app.create_care_ticket(pg_temp.st(1), pg_temp.kn()) ->> 'id')::uuid;
select ok((pg_temp.row_of(pg_temp.t('now1'))).code like 'CSK-CS1-%', 'Mã chứng từ ticket chăm sóc CSK-<cơ sở>-<YYMM>-<STT>');
select is((pg_temp.row_of(pg_temp.t('now1'))).assignee_id, pg_temp.uid('cskh1'), 'Người phụ trách mặc định là người tạo');
select is((pg_temp.row_of(pg_temp.t('now1'))).branch_id, pg_temp.cs('CS1'), 'Cơ sở có lớp chính của học sinh');
select is((pg_temp.row_of(pg_temp.t('now1'))).resolve_due_at,
          ((pg_temp.kn() + app.get_setting_int('care_due_day', pg_temp.cs('CS1'))::integer)::timestamp at time zone 'Asia/Ho_Chi_Minh'),
          'Hạn xử lý: cuối ngày care_due_day của tháng kỳ (tham số, không viết cứng)');
select is(pg_temp.err(format('select app.create_care_ticket(%L, %L)', pg_temp.st(1), pg_temp.kn() + 9)), 'HMT_CHAM_SOC_TRUNG_KY',
          'Chặn R-CRM-30: tháng đã có ticket chăm sóc thì không tạo thêm (ngày nào trong tháng cũng là cùng kỳ)');
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
insert into tk select 'old1', (app.create_care_ticket(pg_temp.st(1), pg_temp.kt(), pg_temp.uid('cskh1')) ->> 'id')::uuid;
select is((pg_temp.row_of(pg_temp.t('old1'))).assignee_id, pg_temp.uid('cskh1'), 'Quản lý cơ sở tạo và giao cho CSKH');

-- ================= Đọc tab Chăm sóc =================
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select is(jsonb_array_length(pg_temp.care(1) -> 'rows'), 2, 'Tab Chăm sóc: hai kỳ của học sinh');
select is(pg_temp.care(1) -> 'rows' -> 0 ->> 'period_label', to_char(pg_temp.kn(), 'MM/YYYY'), 'Kỳ mới nhất trước, nhãn MM/YYYY');
select is(pg_temp.care(1) -> 'rows' -> 0 ->> 'branch_code', 'CS1', 'Cột Cơ sở');
select is(pg_temp.care(1) -> 'rows' -> 0 ->> 'assignee_name', 'Giả cskh1', 'Cột Người phụ trách');
select is(pg_temp.care(1) -> 'overdue' ->> 'period_label', to_char(pg_temp.kt(), 'MM/YYYY'), 'Cảnh báo: kỳ hai tháng trước quá hạn');
select ok((pg_temp.care(1) -> 'overdue' ->> 'days')::int > 0, 'Cảnh báo có số ngày quá hạn');
select is(jsonb_array_length(pg_temp.care(2) -> 'rows'), 0, 'Học sinh chưa có ticket chăm sóc: danh sách rỗng');
select is(pg_temp.care(2) -> 'overdue', 'null'::jsonb, 'Không có kỳ quá hạn thì cảnh báo rỗng');

-- ================= Ghi kết quả một kỳ =================
select is(pg_temp.err(format('select app.record_care_result(%L, %L)', pg_temp.t('now1'), '  ')), 'HMT_THIEU_THONG_TIN', 'Chặn: thiếu tóm tắt, phản hồi');
select is(pg_temp.err(format('select app.record_care_result(%L, %L, 6)', pg_temp.t('now1'), 'Gọi điện')), 'HMT_HAI_LONG_SAI', 'Chặn: hài lòng ngoài 1..5');
select is(app.record_care_result(pg_temp.t('now1'), 'Gọi điện: phụ huynh hài lòng, muốn luyện thêm Hình học.', 4) ->> 'status_code', 'DA_DONG',
          'Hoàn thành: ghi tóm tắt, hài lòng 4, đóng ticket');
select is(pg_temp.care(1) -> 'rows' -> 0 ->> 'satisfaction', '4', 'Cột Hài lòng');
select is(pg_temp.care(1) -> 'rows' -> 0 ->> 'summary', 'Gọi điện: phụ huynh hài lòng, muốn luyện thêm Hình học.', 'Cột Tóm tắt, phản hồi');
select is(pg_temp.err(format('select app.record_care_result(%L, %L)', pg_temp.t('now1'), 'x')), 'HMT_TICKET_DA_DONG', 'Chặn: kỳ đã đóng không ghi lại');
select is(app.record_care_result(pg_temp.t('old1'), 'Chưa liên hệ được, hẹn gọi lại.', null, false) ->> 'status_code', 'DANG_XU_LY',
          'Ghi dở (chưa hoàn thành): chuyển Đang xử lý, không đóng');
select is(pg_temp.redacted_period(pg_temp.t('old1')), pg_temp.kt(), 'app.ticket_rows_redacted có cột kỳ chăm sóc (luật #917)');
select lives_ok(format('select app.get_ticket(%L)', pg_temp.t('old1')), 'Ticket chăm sóc mở được ở chi tiết ticket CRM');

-- ================= Bị chặn theo vai =================
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.err($$select pg_temp.care(1)$$), 'HMT_KHONG_CO_QUYEN', 'Chặn R-GV-13: giáo viên lớp của em không xem chăm sóc');
select is(pg_temp.err(format('select app.create_care_ticket(%L, %L)', pg_temp.st(2), pg_temp.kn())), 'HMT_KHONG_CO_QUYEN', 'Chặn: giáo viên không tạo');
select is(pg_temp.err(format('select app.record_care_result(%L, %L)', pg_temp.t('old1'), 'x')), 'HMT_KHONG_CO_QUYEN', 'Chặn: giáo viên không ghi kết quả');
select pg_temp.claims(pg_temp.uid('ta1'), 'aal1');
select is(pg_temp.err($$select pg_temp.care(1)$$), 'HMT_KHONG_CO_QUYEN', 'Chặn R-GV-13: trợ giảng');
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
select is(pg_temp.err($$select pg_temp.care(1)$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: CSKH cơ sở khác');
select is(pg_temp.err(format('select app.record_care_result(%L, %L)', pg_temp.t('old1'), 'x')), 'HMT_KHONG_CO_QUYEN', 'Chặn: CSKH cơ sở khác không ghi');
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is(pg_temp.err(format('select app.create_care_ticket(%L, %L)', pg_temp.st(2), pg_temp.kn())), 'HMT_KHONG_CO_QUYEN', 'Chặn: Sale không tạo ticket chăm sóc');
select diag('Sale đọc tab Chăm sóc: ' || coalesce(pg_temp.err($$select pg_temp.care(1)$$), 'ok'));
select pg_temp.claims(pg_temp.uid('kt1'), 'aal1');
select is(pg_temp.err(format('select app.create_care_ticket(%L, %L)', pg_temp.st(2), pg_temp.kn())), 'HMT_KHONG_CO_QUYEN', 'Chặn: Kế toán không tạo');
select diag('Kế toán đọc tab Chăm sóc: ' || coalesce(pg_temp.err($$select pg_temp.care(1)$$), 'ok'));
select pg_temp.claims(pg_temp.uid('noone'), 'aal1');
select is(pg_temp.err($$select pg_temp.care(1)$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: tài khoản không vai trò');
select pg_temp.claims(pg_temp.uid('admin'), 'aal1');
select is(jsonb_array_length(pg_temp.care(1) -> 'rows'), 2, 'Admin xem được');
select lives_ok(format('select app.create_care_ticket(%L, %L)', pg_temp.st(2), pg_temp.kn()), 'Admin tạo được');

-- ================= EXPLAIN trên dữ liệu giả lớn (20.000 ticket chăm sóc của học sinh khác) =================
select pg_temp.sudo($$set local session_replication_role = 'replica';
  insert into app.ticket (code, ticket_type, branch_id, title, description, channel_code, category_code, priority_code, parent_id, student_id,
                          care_period, response_due_at, resolve_due_at)
  select 'CSK-GIA-' || g, 'CSK', pg_temp.cs('CS1'), 'Chăm sóc giả ' || g, 'x', 'KHAC', 'CSK_01_01', 'THUONG',
         (select id from app.parent where code = 'PHC3008'), gen_random_uuid(), (pg_temp.kn() - make_interval(months => g % 24))::date, now(), now()
    from generate_series(1, 20000) g;
  set local session_replication_role = 'origin'$$);
select pg_temp.sudo($$analyze app.ticket$$);
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
create temp table plan (q text, line text);
grant all on plan to public;
create function pg_temp.explain(p_q text, p_sql text) returns void language plpgsql security definer as $$
declare r record;
begin
  for r in execute 'explain (analyze, costs off, timing off, summary on) ' || p_sql loop insert into plan values (p_q, r."QUERY PLAN"); end loop;
end $$;
grant execute on all functions in schema pg_temp to public;
select pg_temp.explain('list', format($q$select t.id from app.ticket t where t.student_id = %L and t.ticket_type = 'CSK'$q$, pg_temp.st(1)));
select diag(string_agg(line, E'\n')) from plan where q = 'list';
select ok((select bool_or(line ~ 'ticket_(care_period|student)_idx') from plan where q = 'list'), 'EXPLAIN tab Chăm sóc: đọc theo học sinh đi chỉ mục');
select pg_temp.explain('dup', format($q$select 1 from app.ticket t where t.student_id = %L and t.care_period = %L and t.status_code <> 'DA_HUY'$q$,
                                     pg_temp.st(1), pg_temp.kn()));
select diag(string_agg(line, E'\n')) from plan where q = 'dup';
select ok((select bool_or(line ~ 'ticket_(care_period|student)_idx') from plan where q = 'dup'), 'EXPLAIN chống trùng kỳ: đi chỉ mục');

select * from finish();
rollback;
