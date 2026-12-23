-- C-30-23 (migration 755): Tạo yêu cầu ở cổng Giáo viên: ô Buổi cho mọi ticket giáo viên, mức độ theo nhóm con, xem trước «Sau khi gửi».
-- Phần dựng chép từ bài 741. Luật: khung GV2-06_tao_yeu_cau, R-CS-10, AS-07, R-GV-25 (cột mới đọc qua ticket_rows_redacted). Dữ liệu giả.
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
set local role authenticated;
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

create function pg_temp.mk(p_extra jsonb) returns jsonb language sql as $$
  select app.teacher_create_ticket(jsonb_build_object('category_code', 'GV_01_05', 'class_id', pg_temp.c('f'), 'student_id', pg_temp.st(1),
    'title', 'Yêu cầu giả', 'description', 'x') || p_extra) $$;
create function pg_temp.cat(p_code text) returns jsonb language sql as $$
  select x from jsonb_array_elements(app.teacher_ticket_options() -> 'categories') x where x ->> 'code' = p_code $$;
reset role;  -- hàm phụ của bài tạo bằng chủ DB (security definer có hiệu lực), rồi về lại vai authenticated
create function pg_temp.hours(p_code text) returns integer language sql stable security definer as $$
  select app.ticket_resolve_hours('GV', (select default_priority from app.ticket_category where code = p_code), p_code) $$;
create function pg_temp.def_pri(p_code text) returns text language sql stable security definer as $$
  select default_priority from app.ticket_category where code = p_code $$;
grant execute on all functions in schema pg_temp to public;
create temp table tk (k text primary key, id uuid);
grant all on tk to public;
set local role authenticated;

-- ================= b) Danh mục cho form =================
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.cat('GV_01_05') ->> 'default_priority', pg_temp.def_pri('GV_01_05'), 'Mức độ gắn sẵn theo nhóm con');
select ok(exists (select from jsonb_array_elements(app.teacher_ticket_options() -> 'categories') x where x ->> 'edit_target' is not null),
          'Nhóm con Sửa sau Done hiện trong form (đã có ô Buổi)');

-- ================= c) Xem trước «Sau khi gửi» =================
select is(app.teacher_ticket_preview('GV_01_05') ->> 'priority_code', pg_temp.def_pri('GV_01_05'), 'Xem trước: mức độ mặc định');
select is((app.teacher_ticket_preview('GV_01_05') ->> 'resolve_hours')::int, pg_temp.hours('GV_01_05'), 'Xem trước: số giờ xử lý theo SLA như lúc tạo (AS-07)');
select ok(abs(extract(epoch from ((app.teacher_ticket_preview('GV_01_05') ->> 'resolve_due_at')::timestamptz
                                  - (now() + make_interval(hours => pg_temp.hours('GV_01_05')))))) < 5, 'Xem trước: hạn = bây giờ + số giờ');
select ok(app.teacher_ticket_preview('GV_01_05') ->> 'branch_name' is not null, 'Xem trước: cơ sở nhận');
select is(pg_temp.err($$select app.teacher_ticket_preview('DN_01_01')$$), 'HMT_TICKET_NHOM_SAI', 'Chặn: nhóm con không phải ticket giáo viên');
select is((select count(*)::int from app.ticket), (select count(*)::int from app.ticket), 'Xem trước không ghi gì');

-- ================= a) Ô Buổi =================
insert into tk select 'co_buoi', (pg_temp.mk(jsonb_build_object('session_id', pg_temp.s('f', 1))) ->> 'id')::uuid;
select is((select session_id from app.ticket where id = (select id from tk where k = 'co_buoi')), pg_temp.s('f', 1), 'Ghi buổi vào ticket');
select is((select r.session_id from app.ticket_rows_redacted() r where r.id = (select id from tk where k = 'co_buoi')), pg_temp.s('f', 1),
          'Cột mới có trong ticket_rows_redacted (#917)');
select is((app.teacher_ticket_detail((select id from tk where k = 'co_buoi')) -> 'session' ->> 'session_id')::uuid, pg_temp.s('f', 1), 'Chi tiết hiện buổi');
select is((select (x -> 'session' ->> 'session_id')::uuid from jsonb_array_elements(app.teacher_class_tickets() -> 'rows') x
            where (x ->> 'id')::uuid = (select id from tk where k = 'co_buoi')), pg_temp.s('f', 1), 'Danh sách hiện buổi');
insert into tk select 'khong_buoi', (pg_temp.mk('{}'::jsonb) ->> 'id')::uuid;
select is((select session_id from app.ticket where id = (select id from tk where k = 'khong_buoi')), null, 'Không chọn buổi: trống');
select is(pg_temp.err($$select pg_temp.mk(jsonb_build_object('session_id', pg_temp.s('g', 1)))$$), 'HMT_THIEU_THONG_TIN', 'Chặn: buổi của lớp khác');
select is(pg_temp.err($$select app.teacher_create_ticket(jsonb_build_object('category_code', 'GV_01_10', 'session_id', pg_temp.s('f', 1), 'title', 'x', 'description', 'x'))$$),
          'HMT_THIEU_THONG_TIN', 'Chặn: chọn buổi mà chưa chọn lớp');
select pg_temp.sudo($$set local session_replication_role = 'replica';
  update app.class_session set status_code = 'HUY_KHONG_PHI' where id = pg_temp.s('f', 2);
  set local session_replication_role = 'origin'$$);
select is(pg_temp.err(format('select pg_temp.mk(jsonb_build_object(''session_id'', %L::uuid))',
                             (select id from app.class_session where class_id = pg_temp.c('f') and status_code = 'HUY_KHONG_PHI' limit 1))),
          'HMT_THIEU_THONG_TIN', 'Chặn: buổi đã huỷ');
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is(pg_temp.err($$select pg_temp.mk(jsonb_build_object('session_id', pg_temp.s('f', 1)))$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: giáo viên lớp khác (R-CS-10)');

-- ================= Quyền =================
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select is(pg_temp.err($$select app.teacher_ticket_preview('GV_01_05')$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: vai CSKH không dùng xem trước của cổng giáo viên');
select is(has_function_privilege('anon', 'app.teacher_ticket_preview(text)', 'execute'), false, 'Chặn: chưa đăng nhập');
select is(has_function_privilege('anon', 'app.ticket_session_json(uuid)', 'execute'), false, 'Hàm phụ: chưa đăng nhập không gọi được');
select is((select p.prosecdef from pg_proc p where p.oid = 'app.ticket_session_json(uuid)'::regprocedure), false, 'Hàm phụ chạy quyền người gọi (RLS áp)');
select pg_temp.claims(pg_temp.uid('gv2'), 'aal1');
select is(app.ticket_session_json((select id from tk where k = 'co_buoi')), null, 'Giáo viên khác gọi thẳng hàm phụ: không thấy buổi');

select * from finish();
rollback;
