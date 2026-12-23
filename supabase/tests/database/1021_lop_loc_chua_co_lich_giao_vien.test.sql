-- Mig 1021 (Chat 08:37, Soi UX Đào tạo vòng 2): chip «Chưa có lịch», «Chưa có giáo viên» ở danh sách Lớp. Setup chép từ 1016; dữ liệu giả.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@dlm.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@dlm.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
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
-- Khung giờ: (thứ, giáo viên); thứ Hai = fut(), thứ Tư = fut() + 2.
create function pg_temp.slot(p_day int, p_gv text) returns jsonb language sql stable as $$
  select jsonb_build_object('weekday', p_day, 'start_time', '18:00', 'end_time', '19:30', 'repeat_weeks', 1,
                            'first_date', pg_temp.fut() + (p_day - 1), 'teacher_id', pg_temp.uid(p_gv)) $$;
create function pg_temp.mk(p_slots jsonb) returns uuid language sql as $$
  select (app.create_class(jsonb_build_object('branch_id', pg_temp.cs('CS1'), 'year_code', '2627', 'subject_code', 'TOAN',
    'grade_code', 'K08', 'class_type_code', 'CB', 'level_code', 'A', 'max_students', 0, 'start_date', pg_temp.fut(), 'total_sessions', 6,
    'slots', p_slots)) ->> 'id')::uuid $$;
-- Lớp nào trong bốn lớp thử có trong kết quả lọc (theo khoá a, b, c, d).
create function pg_temp.hit(p_filters jsonb) returns text language sql as $$
  select coalesce(string_agg(cl.key, ',' order by cl.key), '')
    from cl where cl.id in (select (r ->> 'id')::uuid from jsonb_array_elements(app.list_classes(p_filters, 'code_asc', 100, 0) -> 'rows') r) $$;
grant execute on all functions in schema pg_temp to public;

select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
insert into cl values ('a', pg_temp.mk(jsonb_build_array(pg_temp.slot(1, 'gv1'))));                        -- Thứ 2, gv1
insert into cl values ('b', pg_temp.mk(jsonb_build_array(pg_temp.slot(3, 'gv1'))));                        -- Thứ 4, gv1
insert into cl values ('c', pg_temp.mk(jsonb_build_array(pg_temp.slot(1, 'gv2'))));                        -- Thứ 2, gv2
insert into cl values ('d', pg_temp.mk(jsonb_build_array(pg_temp.slot(1, 'gv2'), pg_temp.slot(3, 'gv1')))); -- Thứ 2 gv2, Thứ 4 gv1
-- e: khung giờ không có giáo viên; f: khung giờ đã tắt hết (không còn lịch).
insert into cl values ('e', pg_temp.mk(jsonb_build_array(pg_temp.slot(5, 'gv1'))));
insert into cl values ('f', pg_temp.mk(jsonb_build_array(pg_temp.slot(6, 'gv2'))));
reset role;
select pg_temp.sudo($$update app.class_slot set teacher_id = null where class_id = (select id from cl where key = 'e')$$);
select pg_temp.sudo($$update app.class_slot set is_active = false where class_id = (select id from cl where key = 'f')$$);
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');

select is(pg_temp.hit('{"missing": ["SCHEDULE"]}'::jsonb), 'f', '1021: Chưa có lịch ra lớp không còn khung giờ đang dùng');
select is(pg_temp.hit('{"missing": ["TEACHER"]}'::jsonb), 'e,f', '1021: Chưa có giáo viên ra lớp không có khung giờ nào có giáo viên (gồm lớp chưa có lịch)');
select is(pg_temp.hit('{"missing": ["SCHEDULE", "TEACHER"]}'::jsonb), 'e,f', '1021: chọn cả hai là HOẶC');
select is(pg_temp.hit('{}'::jsonb), 'a,b,c,d,e,f', '1021 chặn: không chọn thì không lọc');
select cmp_ok((app.class_group_counts('{"missing": ["SCHEDULE"]}'::jsonb, array['status']) ->> 'total')::int,
          '<', (app.class_group_counts('{}'::jsonb, array['status']) ->> 'total')::int, '1021: ô đếm Group By hiểu chip Còn thiếu');

select * from finish();
rollback;
