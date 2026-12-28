-- Dashboard Vận hành, «Việc hôm nay» (migration 914): app.ops_today_tasks và bốn tham số ngưỡng. Luật: vắng liên tiếp (cùng cách đếm mig 831,
-- ngưỡng absence_streak_sessions), sắp hết giờ chưa có phiếu tái tục (luật GD-07), ticket quá hạn (công thức Việc của tôi), lớp dưới sĩ số
-- (ops_class_fill_low, bỏ lớp kèm riêng), quyền Báo cáo · Xem theo cơ sở. Dữ liệu giả.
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
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$ begin execute p_sql; end $$;
create function pg_temp.uid(p_key text) returns uuid language plpgsql stable as $$ begin return (select id from pg_temp.u where key = p_key); end $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
create function pg_temp.st(p_n integer) returns uuid language sql stable security definer as $$ select id from app.student where code = 'HS914-' || p_n $$;
create function pg_temp.cl(p_code text) returns uuid language sql stable security definer as $$ select id from app.class where code = p_code $$;
create function pg_temp.tasks(p_branch uuid default null, p_task text default null, p_limit integer default null, p_offset integer default 0)
  returns jsonb language sql as $$ select app.ops_today_tasks(p_branch, p_task, p_limit, p_offset) $$;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm1'), ('gv1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p914.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p914.hoamatoan.invalid', pg_temp.cs('CS1'), false from u;
insert into app.user_role (user_id, role_code)
select u.id, case u.key when 'admin' then 'ADMIN' when 'bm1' then 'BRANCH_MANAGER' else 'TEACHER' end from u;
grant execute on all functions in schema pg_temp to public;

-- Đặt rõ ngưỡng, không dựa vào giá trị đang có: vắng 2 buổi liên tiếp, sắp hết giờ khi còn ≤ 10 giờ; bật Sắp hết giờ ở CS1.
select pg_temp.sudo($$update app.setting_def set value = '2' where key = 'absence_streak_sessions'$$);
select pg_temp.sudo($$update app.setting_def set value = '10' where key = 'upsale_hours_left_threshold'$$);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'SAP_HET_GIO', id, true from app.branch where code in ('CS1', 'CS2')
  on conflict (module_code, branch_id) do update set enabled = true$$);

-- Lớp: A (CS1, sĩ số tối đa 10, đang chạy), K (kèm riêng, tối đa 1, không em), Z (chưa đặt sĩ số tối đa), N (Nháp, tối đa 10), B (CS2, tối đa 10).
select pg_temp.sudo($$insert into app.class (code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, start_date, total_sessions, max_students, status_code)
  select v.code, pg_temp.cs(v.br), '2627', 'TOAN', 'K09', v.t, case when v.t = 'LR' then null else 'A' end, (now() at time zone 'Asia/Ho_Chi_Minh')::date - 30, 10, v.mx, v.st
    from (values ('LOP914A', 'CS1', 'CB', 10, 'DA_DUYET'), ('LOP914K', 'CS1', 'LR', 1, 'DA_DUYET'), ('LOP914Z', 'CS1', 'CB', 0, 'DA_DUYET'),
                 ('LOP914N', 'CS1', 'CB', 10, 'NHAP'), ('LOP914B', 'CS2', 'CB', 10, 'DA_DUYET')) v (code, br, t, mx, st)$$);
-- Bốn em ở lớp A: em 4 đã rời lớp (dòng lớp kết thúc).
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PH914', 'Phụ huynh giả 914', '0900914000', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HS914-' || n, (select id from app.parent where code = 'PH914'), 'Em giả 914 số ' || n, 2012, pg_temp.cs('CS1') from generate_series(1, 4) n$$);
select pg_temp.sudo($$insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code, status_code)
  select 'GD914-' || n, pg_temp.st(n), (select id from app.parent where code = 'PH914'), pg_temp.cs('CS1'), 'TOAN', 'DANG_HOC' from generate_series(1, 4) n$$);
select pg_temp.sudo($$insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date, end_date, end_reason)
  select e.id, pg_temp.cl('LOP914A'), pg_temp.cs('CS1'), (now() at time zone 'Asia/Ho_Chi_Minh')::date - 30,
         case when n = 4 then (now() at time zone 'Asia/Ho_Chi_Minh')::date - 1 end, case when n = 4 then 'DUNG' end
    from generate_series(1, 4) n join app.enrollment e on e.code = 'GD914-' || n$$);
-- Giờ còn: em 1 còn 3 giờ (sắp hết), em 2 còn 40 giờ, em 3 hết giờ nhưng đã có phiếu tái tục đang mở.
select pg_temp.sudo($$select app.add_opening_hours(e.id, v.h, 'DOT-914') from (values (1, 3), (2, 40)) v (n, h) join app.enrollment e on e.code = 'GD914-' || v.n$$);
select pg_temp.sudo($$insert into app.upsale_ticket (code, branch_id, student_id, parent_id, class_id, stage_code, substage_code, origin_code)
  values ('TT914001', pg_temp.cs('CS1'), pg_temp.st(3), (select id from app.parent where code = 'PH914'), pg_temp.cl('LOP914A'), 'L2', null, 'HE_THONG')$$);
-- Ba buổi đã điểm danh (3, 2, 1 ngày trước). Em 1 có mặt buổi 1, vắng buổi 2, 3 (chuỗi 2); em 2 vắng buổi 3 (chuỗi 1);
-- em 3 vắng buổi 1 rồi có mặt (chuỗi 0); em 4 vắng buổi 2, 3 nhưng đã rời lớp.
select pg_temp.sudo($$insert into app.class_session (class_id, branch_id, session_no, session_date, start_time, end_time, status_code, type_code)
  select pg_temp.cl('LOP914A'), pg_temp.cs('CS1'), n, (now() at time zone 'Asia/Ho_Chi_Minh')::date - (4 - n), '18:00', '19:30', 'DA_CHOT', 'CHINH'
    from generate_series(1, 3) n$$);
select pg_temp.sudo($$insert into app.session_attendance (session_id, class_id, branch_id, student_id, teacher_status_code)
  select s.id, s.class_id, s.branch_id, pg_temp.st(v.n), v.st
    from (values (1, 1, 'CO_MAT'), (1, 2, 'VANG_CO_PHEP'), (1, 3, 'VANG_KHONG_PHEP'),
                 (2, 1, 'CO_MAT'), (2, 2, 'CO_MAT'), (2, 3, 'VANG_KHONG_PHEP'),
                 (3, 1, 'VANG_KHONG_PHEP'), (3, 2, 'CO_MAT'), (3, 3, 'CO_MAT'),
                 (4, 1, 'CO_MAT'), (4, 2, 'VANG_KHONG_PHEP'), (4, 3, 'VANG_KHONG_PHEP')) v (n, no, st)
    join app.class_session s on s.class_id = pg_temp.cl('LOP914A') and s.session_no = v.no$$);
-- Ticket: CS1 quá hạn 2 ngày, CS1 còn hạn, CS1 quá hạn nhưng Đã xử lý, CS2 quá hạn 1 ngày.
select pg_temp.sudo($$insert into app.ticket (code, ticket_type, branch_id, title, description, channel_code, category_code, priority_code, status_code, parent_id, response_due_at, resolve_due_at)
  select v.code, 'DN', pg_temp.cs(v.br), 'Ticket giả 914', 'Ticket giả cho bài kiểm', 'DIEN_THOAI', 'DN_02_01', 'THUONG', v.st,
         (select id from app.parent where code = 'PH914'), now() + v.due - interval '1 day', now() + v.due
    from (values ('TK914-1', 'CS1', 'MOI', interval '-2 days'), ('TK914-2', 'CS1', 'MOI', interval '2 days'),
                 ('TK914-3', 'CS1', 'DA_XU_LY', interval '-5 days'), ('TK914-4', 'CS2', 'DANG_XU_LY', interval '-1 days')) v (code, br, st, due)$$);

-- ---- Tham số M1 ----
select is((select value from app.setting_def where key = 'ops_class_fill_low'), '50', 'M1: tham số «Dashboard: lớp dưới sĩ số» mặc định 50%');
select is((select count(*)::int from app.setting_def where key in ('ops_class_fill_low', 'ops_class_fill_high', 'ops_learning_attention', 'ops_exam_low_score') and module = 'VAN_HANH_LOP' and allow_branch_override), 4,
          'M1: bốn tham số ngưỡng Dashboard ở nhóm Vận hành lớp, ghi đè được theo cơ sở');

-- ---- Admin, toàn hệ thống ----
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
create temp table r as select pg_temp.tasks() as j;
select is((select j -> 'counts' ->> 'VANG_LIEN_TIEP' from r)::int, 1, 'Vắng liên tiếp: chỉ em vắng đủ 2 buổi đã điểm danh gần nhất (em rời lớp, em chuỗi 1, em đã có mặt lại không tính)');
select is((select j -> 'counts' ->> 'SAP_HET_GIO' from r)::int, 1, 'Sắp hết giờ chưa tái tục: em còn 3 giờ; em hết giờ đã có phiếu tái tục đang mở không tính; em còn 40 giờ không tính');
select is((select j -> 'counts' ->> 'TICKET_QUA_HAN' from r)::int, 2, 'Ticket quá hạn: hai ticket chưa xử lý xong quá hạn (CS1, CS2); ticket còn hạn và ticket Đã xử lý không tính');
select is((select j -> 'counts' ->> 'LOP_THIEU_SI_SO' from r)::int, 2, 'Lớp dưới sĩ số: lớp A (3/10) và lớp B (0/10); bỏ lớp kèm riêng, lớp chưa đặt sĩ số tối đa, lớp Nháp');
select is((select jsonb_array_length(j -> 'rows') from r), 0, 'Không chọn ô: chỉ trả số đếm, không danh sách');
select is((pg_temp.tasks(null, 'VANG_LIEN_TIEP') -> 'rows' -> 0 ->> 'student_code'), 'HS914-1', 'Danh sách vắng liên tiếp: mã học sinh');
select is((pg_temp.tasks(null, 'VANG_LIEN_TIEP') -> 'rows' -> 0 ->> 'streak')::int, 2, 'Danh sách vắng liên tiếp: số buổi vắng liên tiếp');
select ok(not (pg_temp.tasks(null, 'VANG_LIEN_TIEP') -> 'rows' -> 0 ? 'student_name'), 'Danh sách chỉ trả mã, không trả tên học sinh');
select is((pg_temp.tasks(null, 'SAP_HET_GIO') -> 'rows' -> 0 ->> 'hours_left')::numeric, 3::numeric, 'Danh sách sắp hết giờ: giờ còn của em');
select is((pg_temp.tasks(null, 'TICKET_QUA_HAN') -> 'rows' -> 0 ->> 'ticket_code'), 'TK914-1', 'Ticket quá hạn: trễ lâu nhất đứng đầu');
select is((pg_temp.tasks(null, 'TICKET_QUA_HAN') -> 'rows' -> 0 ->> 'days_late')::int, 2, 'Ticket quá hạn: số ngày trễ');
select is(jsonb_array_length(pg_temp.tasks(null, 'TICKET_QUA_HAN', 1, 0) -> 'rows'), 1, 'Phân trang ở DB: một dòng một trang');
select is((pg_temp.tasks(null, 'TICKET_QUA_HAN', 1, 1) -> 'rows' -> 0 ->> 'ticket_code'), 'TK914-4', 'Trang hai là ticket kế tiếp');
select is((pg_temp.tasks(null, 'TICKET_QUA_HAN', 1, 0) ->> 'total')::int, 2, 'Tổng vẫn đủ khi phân trang');
select is((pg_temp.tasks(null, 'LOP_THIEU_SI_SO') -> 'rows' -> 0 ->> 'class_code'), 'LOP914B', 'Lớp dưới sĩ số: lớp thưa nhất (0/10) đứng đầu');
select is((pg_temp.tasks(pg_temp.cs('CS2')) -> 'counts' ->> 'TICKET_QUA_HAN')::int, 1, 'Admin chọn cơ sở CS2: chỉ ticket của CS2');
select is(pg_temp.err($$select pg_temp.tasks(null, 'KHONG_CO')$$), 'HMT_THAM_SO_SAI', 'Chặn: mã ô việc không hợp lệ');
reset role;

-- ---- Ngưỡng là tham số (không viết cứng) ----
select pg_temp.sudo($$update app.setting_def set value = '3' where key = 'absence_streak_sessions'$$);
select pg_temp.sudo($$update app.setting_def set value = '20' where key = 'ops_class_fill_low'$$);
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
select is((pg_temp.tasks() -> 'counts' ->> 'VANG_LIEN_TIEP')::int, 0, 'Đổi ngưỡng vắng liên tiếp thành 3: em vắng 2 buổi không còn trong danh sách');
select is((pg_temp.tasks() -> 'counts' ->> 'LOP_THIEU_SI_SO')::int, 1, 'Đổi ngưỡng sĩ số thành 20%: lớp A (30%) ra khỏi danh sách, lớp B (0%) còn');
reset role;

-- ---- Trưởng cơ sở CS1 ----
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
set local role authenticated;
select is((pg_temp.tasks() -> 'counts' ->> 'TICKET_QUA_HAN')::int, 1, 'Trưởng cơ sở CS1 chỉ thấy ticket quá hạn của CS1');
select is((pg_temp.tasks() -> 'counts' ->> 'LOP_THIEU_SI_SO')::int, 0, 'Trưởng cơ sở CS1 không thấy lớp của CS2');
select is(pg_temp.err($$select pg_temp.tasks(pg_temp.cs('CS2'))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: Trưởng cơ sở chọn cơ sở khác');
reset role;

-- ---- Giáo viên không có quyền Báo cáo ----
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select is(pg_temp.err($$select pg_temp.tasks()$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: giáo viên không xem được Việc hôm nay của Dashboard');
reset role;
select * from finish();
rollback;
