-- Mig 994 (Soi UX Đào tạo dòng 122): danh sách Yêu cầu buổi theo khuôn K03: tìm, lọc, sắp xếp, Group By ở máy chủ. Dữ liệu giả; setup chép từ 139.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@d994.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@d994.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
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

create function pg_temp.req(p_key text) returns uuid language sql stable security definer as $$ select id from app.session_request where note = p_key $$;
grant execute on function pg_temp.req(text) to public;
-- Từ đây chạy với vai trò đăng nhập thật (RLS và quyền gọi hàm có hiệu lực).

-- Lớp tương lai đã duyệt (mkclass: thứ Hai, 3 buổi từ thứ Hai 2 tuần sau), giáo viên gv1.
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select pg_temp.mkclass('f', 'CB', pg_temp.fut(), 3);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'YEU_CAU_BUOI', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);

-- Ba yêu cầu củng cố của lớp Toán f: a, b (gửi duyệt), c; ngày buổi tăng dần.
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select app.save_session_request(null, pg_temp.c('f'), pg_temp.fut() + 3, '18:00', '19:30', null, 'a');
select app.save_session_request(null, pg_temp.c('f'), pg_temp.fut() + 4, '18:00', '19:30', null, 'b');
select app.save_session_request(null, pg_temp.c('f'), pg_temp.fut() + 5, '18:00', '19:30', null, 'c');
select app.submit_session_request(pg_temp.req('b'));
create function pg_temp.code(p_key text) returns text language sql stable security definer as $$ select code from app.session_request where note = p_key $$;
create function pg_temp.total(p jsonb) returns int language sql stable as $$ select (app.list_session_requests(p) ->> 'total')::int $$;
grant execute on all functions in schema pg_temp to public;

-- Tìm, lọc ở máy chủ (luật 994).
select is(pg_temp.total(jsonb_build_object('q', pg_temp.code('b'))), 1, '994: tìm theo mã yêu cầu');
select is(pg_temp.total(jsonb_build_object('q', (select code from app.class where id = pg_temp.c('f')))), 3, '994: tìm theo mã lớp');
select is(pg_temp.total('{"kind": "CUNG_CO"}'::jsonb), 3, '994: lọc theo loại Củng cố');
select is(pg_temp.total('{"kind": "HOC_BU"}'::jsonb), 0, '994: lọc theo loại Học bù (không có)');
select is(pg_temp.total('{"status_code": "CHO_DUYET"}'::jsonb), 1, '994: lọc một tình trạng (status_code)');
select is(pg_temp.total('{"status": ["NHAP", "CHO_DUYET"]}'::jsonb), 3, '994: lọc nhiều tình trạng (status, như bản 865)');
select is(pg_temp.total(jsonb_build_object('date_from', pg_temp.fut() + 4)), 2, '994: lọc theo ngày buổi từ');
select is(pg_temp.total(jsonb_build_object('date_to', pg_temp.fut() + 3)), 1, '994: lọc theo ngày buổi đến');
select is(pg_temp.total(jsonb_build_object('branch_id', pg_temp.cs('CS5'))), 0, '994: lọc cơ sở khác');
select is(pg_temp.total(jsonb_build_object('branch_id', pg_temp.cs('CS1'))), 3, '994: lọc đúng cơ sở');
select is(pg_temp.total(jsonb_build_object('created_by', pg_temp.uid('cskh1'))), 3, '994: lọc theo người tạo');

-- Sắp xếp ở máy chủ.
select is(app.list_session_requests('{"sort": "session_date_asc"}'::jsonb) -> 'rows' -> 0 ->> 'code', pg_temp.code('a'), '994: sắp ngày buổi tăng dần');
select is(app.list_session_requests('{"sort": "session_date_desc"}'::jsonb) -> 'rows' -> 0 ->> 'code', pg_temp.code('c'), '994: sắp ngày buổi giảm dần');
select is(app.list_session_requests('{}'::jsonb) -> 'rows' -> 0 ->> 'branch_code', 'CS1', '994: dòng có mã cơ sở');

-- Group By ở máy chủ.
select is((app.session_request_group_counts('{}'::jsonb, array['status']) ->> 'total')::int, 3, '994: nhóm theo tình trạng, tổng đúng');
select is((select (g ->> 'count')::int from jsonb_array_elements(app.session_request_group_counts('{}'::jsonb, array['status']) -> 'groups') g
            where g ->> 'k1' = 'NHAP'), 2, '994: nhóm Nháp có 2');
select is((select g ->> 'l1' from jsonb_array_elements(app.session_request_group_counts('{}'::jsonb, array['branch']) -> 'groups') g),
          (select code || ' ' || name from app.branch where code = 'CS1'), '994: nhãn nhóm cơ sở từ máy chủ');
select is((select count(*)::int from jsonb_array_elements(app.session_request_group_counts('{}'::jsonb, array['kind', 'status']) -> 'groups')), 2,
          '994: nhóm hai cấp (loại, tình trạng)');
select is(pg_temp.err($$select app.session_request_group_counts('{}'::jsonb, array['teacher'])$$), 'HMT_NHOM_SAI', '994 chặn: trường nhóm lạ');
select is(pg_temp.err($$select app.session_request_group_counts('{}'::jsonb, array['kind', 'kind'])$$), 'HMT_NHOM_SAI', '994 chặn: hai cấp trùng nhau');

-- Quyền giữ như bản 865.
select pg_temp.claims(pg_temp.uid('bm5'), 'aal1');
select is((app.session_request_group_counts('{}'::jsonb, array['status']) ->> 'total')::int, 0, '994: Trưởng cơ sở khác không đếm được yêu cầu của CS1');
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is(pg_temp.err($$select app.session_request_group_counts('{}'::jsonb, array['status'])$$), 'HMT_KHONG_CO_QUYEN', '994 chặn: giáo viên không xem nhóm');
select is(pg_temp.err($$select app.list_session_requests('{}'::jsonb)$$), 'HMT_KHONG_CO_QUYEN', '994 chặn: giáo viên không xem danh sách');
set local role authenticated;
select is(pg_temp.err($$select app.session_request_filter_rows('{}'::jsonb)$$), '42501', '994 chặn: không gọi thẳng hàm lọc trong');

select * from finish();
rollback;
