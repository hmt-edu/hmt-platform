-- C-30-18 GV2-06 b + a (migration 750): chip lọc trạng thái, đếm theo trạng thái, Tính chất, Buổi, cờ mở chi tiết ở teacher_class_tickets.
-- Phần dựng chép từ bài 741. Luật: khung GV2-06, R-CS-10, AS-09, R-GV-25. Dữ liệu giả.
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
create function pg_temp.mkclass(p_key text, p_type text, p_first date, p_total integer, p_teacher text default 'gv1',
                                 p_start text default '18:00', p_end text default '19:30') returns void language plpgsql as $$
declare v jsonb;
begin
  v := app.create_class(jsonb_build_object('branch_id', pg_temp.cs('CS1'), 'year_code', '2627', 'subject_code', 'TOAN', 'grade_code', 'K08',
    'class_type_code', p_type, 'level_code', case when p_type = 'LR' then null else 'A' end, 'max_students', 0, 'start_date', p_first,
    'total_sessions', p_total,
    'slots', jsonb_build_array(jsonb_build_object('weekday', 1, 'start_time', p_start, 'end_time', p_end, 'repeat_weeks', 1,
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

-- Từ đây chạy với vai trò đăng nhập thật (RLS và quyền gọi hàm có hiệu lực).
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHD1C01', 'Phụ huynh giả GD7', '0900101007', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSD1C0' || n, (select id from app.parent where code = 'PHD1C01'), 'Em giả GD7 ' || n, 2012, pg_temp.cs('CS1') from generate_series(1, 4) n$$);
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.mkclass('f', 'CB', pg_temp.fut(), 3);
select pg_temp.mkclass('g', 'CB', pg_temp.fut(), 2, 'gv1', '20:00', '21:30');  -- (808: tránh trùng giờ giáo viên)
select pg_temp.sudo($$select pg_temp.mke('a', 1, true, 3)$$);   -- còn 3 giờ: sắp hết (ngưỡng 10 giờ)
select pg_temp.sudo($$select pg_temp.mke('b', 2, true, 40)$$);  -- còn 40 giờ, 1,5 giờ một tuần: chưa tới ngưỡng
select pg_temp.sudo($$select pg_temp.mke('c', 3, true, 0)$$);   -- hết giờ
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select app.assign_enrollment_class(pg_temp.e('a'), pg_temp.c('f'), pg_temp.fut());
select app.assign_enrollment_class(pg_temp.e('b'), pg_temp.c('f'), pg_temp.fut());
select app.assign_enrollment_class(pg_temp.e('c'), pg_temp.c('f'), pg_temp.fut());

-- Giáo viên, trợ giảng gọi: ds buổi trong khoảng bao trọn mọi buổi của hai lớp.
create function pg_temp.ses(p_class uuid, p_limit integer default 50) returns jsonb language sql stable as $$
  select app.teacher_my_sessions('NGAY', pg_temp.fut(), pg_temp.fut() + 28, p_limit, 0, null, p_class) $$;
create function pg_temp.classes_in(p jsonb) returns text language sql immutable as $$
  select coalesce(string_agg(distinct r ->> 'class_id', ','), '') from jsonb_array_elements(p -> 'rows') r $$;
grant execute on all functions in schema pg_temp to public;
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'AFTERSALE', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);

create function pg_temp.tk(p_filter text default null, p_class uuid default null) returns jsonb language sql as $$
  select app.teacher_class_tickets(null, null, p_class, p_filter) $$;
create function pg_temp.row_of(p_title text) returns jsonb language sql as $$
  select x from jsonb_array_elements(pg_temp.tk() -> 'rows') x where x ->> 'title' = p_title $$;
create function pg_temp.tid(p_title text) returns uuid language sql stable security definer as $$ select id from app.ticket where title = p_title $$;
grant execute on all functions in schema pg_temp to public;

-- ================= Chữ ký =================
select is(to_regprocedure('app.teacher_class_tickets(integer,integer,uuid)'), null, 'Bản ba tham số đã bỏ, không còn hai bản trùng tên');
select is(has_function_privilege('anon', 'app.teacher_class_tickets(integer,integer,uuid,text)', 'execute'), false, 'Chặn: chưa đăng nhập không gọi được');

-- ================= Dữ liệu: ba ticket lớp f, ba trạng thái =================
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select app.teacher_create_ticket(jsonb_build_object('category_code', 'GV_01_05', 'class_id', pg_temp.c('f'), 'student_id', pg_temp.st(1), 'title', 'T mới', 'description', 'x'));
select app.teacher_create_ticket(jsonb_build_object('category_code', 'GV_01_05', 'class_id', pg_temp.c('f'), 'student_id', pg_temp.st(1), 'title', 'T chờ', 'description', 'x'));
select app.teacher_create_ticket(jsonb_build_object('category_code', 'GV_01_05', 'class_id', pg_temp.c('f'), 'student_id', pg_temp.st(2), 'title', 'T xử lý', 'description', 'x'));
select pg_temp.sudo($$set local session_replication_role = 'replica';
  update app.ticket set status_code = 'CHO_THONG_TIN' where id = pg_temp.tid('T chờ');
  update app.ticket set status_code = 'DA_XU_LY' where id = pg_temp.tid('T xử lý');
  insert into app.session_edit_request (ticket_id, session_id, attendance_id, student_id, branch_id, target, reason)
  values (pg_temp.tid('T xử lý'), pg_temp.s('f', 1), gen_random_uuid(), pg_temp.st(2), pg_temp.cs('CS1'), 'NHAN_XET', 'Lý do giả');
  set local session_replication_role = 'origin'$$);

-- ================= Chip lọc (khung GV2-06) =================
select is((pg_temp.tk() ->> 'total')::int, 3, 'Không chọn chip: mọi trạng thái');
select is((pg_temp.tk('DANG_MO') ->> 'total')::int, 2, 'Đang mở: Mới và Chờ thông tin');
select is((pg_temp.tk('CHO_THONG_TIN') -> 'rows' -> 0 ->> 'title'), 'T chờ', 'Chờ thông tin');
select is((pg_temp.tk('CHO_XAC_NHAN') ->> 'total')::int, 1, 'Đã xử lý, chờ xác nhận');
select is((pg_temp.tk('CHO_XAC_NHAN') -> 'rows' -> 0 ->> 'title'), 'T xử lý', 'Đã xử lý, chờ xác nhận: đúng dòng');
select is(pg_temp.tk() -> 'status_counts', '{"MOI": 1, "CHO_THONG_TIN": 1, "DA_XU_LY": 1}'::jsonb, 'Đếm theo trạng thái ở máy chủ (Kanban)');
select is(pg_temp.tk('CHO_XAC_NHAN') -> 'status_counts', pg_temp.tk() -> 'status_counts', 'Số đếm không đổi theo chip đang chọn');
select is((pg_temp.tk('DANG_MO', pg_temp.c('g')) ->> 'total')::int, 0, 'Chip kèm lọc lớp: thu hẹp đúng phạm vi');
select is(pg_temp.tk(null, pg_temp.c('g')) -> 'status_counts', '{}'::jsonb, 'Lớp không có ticket: đếm rỗng');
select is(pg_temp.err($$select app.teacher_class_tickets(null, null, null, 'KHAC')$$), 'HMT_THIEU_THONG_TIN', 'Chặn: chip không có');
select is(jsonb_array_length(app.teacher_class_tickets(1, 0, null, 'DANG_MO') -> 'rows'), 1, 'Chip kèm phân trang ở máy chủ');

-- ================= Tính chất, Buổi, mở chi tiết =================
select is(pg_temp.row_of('T mới') ->> 'nature_code', (select nature_code from app.ticket_category where code = 'GV_01_05'), 'Tính chất theo nhóm con');
select is((pg_temp.row_of('T xử lý') -> 'session' ->> 'session_id')::uuid, pg_temp.s('f', 1), 'Buổi của yêu cầu Sửa sau Done');
select is(pg_temp.row_of('T mới') -> 'session', 'null'::jsonb, 'Ticket không gắn buổi: trống');
select is(pg_temp.row_of('T mới') ->> 'can_open', 'true', 'Ticket mình tạo: mở được chi tiết');
select is(pg_temp.row_of('T xử lý') ->> 'can_open', 'true', 'Ticket mình tạo: mở được chi tiết (848: danh sách chỉ có ticket mình tạo)');
-- 848 (anh chốt 14/12 00:54): ticket lớp f do gv2 tạo; gv1 dạy lớp f nhưng KHÔNG thấy.
select pg_temp.sudo($$set local session_replication_role = 'replica';
  insert into app.ticket (code, ticket_type, branch_id, title, description, channel_code, category_code, priority_code, parent_id,
                          response_due_at, resolve_due_at, class_id, created_by)
  values ('GV2-X2', 'DN', pg_temp.cs('CS1'), 'Ticket gv2 tạo lớp f', 'x', 'GOI_DIEN', 'DN_01_01', 'THUONG',
          (select id from app.parent where code = 'PHD1C01'), now() + interval '1 day', now() + interval '2 days', pg_temp.c('f'), pg_temp.uid('gv2'));
  set local session_replication_role = 'origin'$$);
select is((pg_temp.tk() ->> 'total')::int, 3, 'Chặn 848: gv1 không thấy ticket gv2 tạo ở lớp f mình dạy');
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is((pg_temp.tk('CHO_XAC_NHAN') ->> 'total')::int, 0, 'Chặn 848: gv2 không thấy ticket của gv1 (T xử lý) ở chip chờ xác nhận');
select is((pg_temp.tk('DANG_MO') ->> 'total')::int, 1, '848: gv2 chỉ thấy ticket mình tạo (GV2-X2), không thấy ticket gv1 ở lớp f (R-CS-10)');
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select is(pg_temp.err($$select app.teacher_class_tickets(null, null, null, 'DANG_MO')$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: vai CSKH');

select * from finish();
rollback;
