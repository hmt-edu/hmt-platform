-- Migration 991: Cơ sở, Môn, Khối ở danh sách Ghi danh (app.enrollment_list, app.enrollment_group_counts; Soi UX Đào tạo dòng 39 GD-01).
-- Luật: khối của ghi danh = khối của lớp đang xếp (Chat chọn (a) 23:44 22/12), chưa có lớp thì «Chưa có»; phạm vi cơ sở. Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create function pg_temp.claims(p_user uuid, p_aal text) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$
begin execute p_sql; end $$;
create function pg_temp.err(p_sql text) returns text language plpgsql as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return null;
exception when others then
  get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
  return case when v_hint like 'HMT\_%' then v_hint else v_state end;
end $$;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('cskh1'), ('cskh5'), ('sales1'), ('gv1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@gd991.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@gd991.hoamatoan.invalid',
       (select id from app.branch where code = case when u.key = 'cskh5' then 'CS5' else 'CS1' end), false from u;
insert into app.user_role (user_id, role_code)
select u.id, case u.key when 'admin' then 'ADMIN' when 'cskh1' then 'CSKH' when 'cskh5' then 'CSKH' when 'sales1' then 'SALES' else 'TEACHER' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code in ('CS1', 'CS5')
  on conflict (module_code, branch_id) do update set enabled = true$$);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'BAN_HANG', id, true from app.branch where code in ('CS1', 'CS5')
  on conflict (module_code, branch_id) do update set enabled = true$$);
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
create function pg_temp.w(p_weeks integer) returns date language sql stable as $$ select (date_trunc('week', current_date) + make_interval(weeks => p_weeks))::date $$;
create temp table cl (key text primary key, id uuid);
grant all on cl to public;
create function pg_temp.c(p_key text) returns uuid language sql stable as $$ select id from cl where key = p_key $$;
-- Tạo lớp bằng hàm nghiệp vụ (vai trò Admin); p_repeat = lặp mỗi N tuần; p_first = ngày thứ Hai của buổi đầu; p_max = sĩ số; p_approve = duyệt luôn.
create function pg_temp.mkclass(p_key text, p_branch text, p_subject text, p_grade text, p_first date, p_repeat integer, p_max integer, p_approve boolean, p_weekday integer default 1)
returns void language plpgsql as $$
declare v jsonb;
begin
  v := app.create_class(jsonb_build_object('branch_id', pg_temp.cs(p_branch), 'year_code', '2627', 'subject_code', p_subject, 'grade_code', p_grade,
    'class_type_code', 'CB', 'level_code', 'A', 'max_students', p_max, 'start_date', p_first, 'total_sessions', 6,
    'slots', jsonb_build_array(jsonb_build_object('weekday', p_weekday, 'start_time', '18:00', 'end_time', '19:30', 'repeat_weeks', p_repeat,
                                                  'first_date', p_first + (p_weekday - 1)))));
  insert into cl values (p_key, (v ->> 'id')::uuid);
  if p_approve then
    perform app.transition_class((v ->> 'id')::uuid, 'DA_TRINH');
    perform app.transition_class((v ->> 'id')::uuid, 'DA_XAC_NHAN');
    perform app.transition_class((v ->> 'id')::uuid, 'DA_DUYET');
  end if;
end $$;
grant execute on all functions in schema pg_temp to public;



-- Lớp CS1: d8 Đại K08, t9 Toán K09.
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
select pg_temp.mkclass('d8', 'CS1', 'DAI', 'K08', pg_temp.w(2), 1, 10, true);
select pg_temp.mkclass('t9', 'CS1', 'TOAN', 'K09', pg_temp.w(2), 1, 10, true, 3);
reset role;

-- Ghi danh CS1: A môn Đại xếp lớp d8, B môn Toán xếp lớp t9, C môn Toán chưa xếp lớp.
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHG991A', 'Phụ huynh giả 991', '0900991001', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, grade, branch_id)
  select 'HSG991' || n, (select id from app.parent where code = 'PHG991A'), 'Em giả 991 ' || chr(64 + n), 2012, 8, pg_temp.cs('CS1') from generate_series(1, 3) n$$);
select pg_temp.sudo($$insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code, delivery_mode_code, status_code, purchased_hours)
  select v.code, st.id, st.parent_id, st.branch_id, v.subj, 'OFF', v.st, 24
    from (values ('GD991A', 1, 'DAI', 'DA_XEP_LOP'), ('GD991B', 2, 'TOAN', 'DA_XEP_LOP'), ('GD991C', 3, 'TOAN', 'CHO_XEP_LOP')) v (code, n, subj, st)
    join app.student st on st.code = 'HSG991' || v.n$$);
select pg_temp.sudo($$insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date)
  select e.id, v.cls, e.branch_id, current_date
    from (values ('GD991A', pg_temp.c('d8')), ('GD991B', pg_temp.c('t9'))) v (code, cls)
    join app.enrollment e on e.code = v.code$$);

create function pg_temp.codes(p_filters jsonb) returns text language sql stable as $$
  select coalesce(string_agg(r ->> 'code', ',' order by r ->> 'code'), '')
    from jsonb_array_elements(app.enrollment_list(jsonb_build_object('q', 'GD991') || p_filters) -> 'rows') r $$;
create function pg_temp.row_of(p_code text) returns jsonb language sql stable as $$
  select r from jsonb_array_elements(app.enrollment_list(jsonb_build_object('q', p_code)) -> 'rows') r where r ->> 'code' = p_code $$;
create function pg_temp.groups(p_field text) returns text language sql stable as $$
  select string_agg(coalesce(nullif(g ->> 'l1', ''), 'Chưa có') || '=' || (g ->> 'count'), ',' order by g ->> 'l1' nulls first)
    from jsonb_array_elements(app.enrollment_group_counts(jsonb_build_object('q', 'GD991'), array[p_field]) -> 'groups') g $$;
grant execute on all functions in schema pg_temp to public;

select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
set local role authenticated;
-- Cột mới.
select is(pg_temp.row_of('GD991A') ->> 'branch_code', 'CS1', '991: dòng ghi danh trả mã cơ sở');
select is(pg_temp.row_of('GD991A') ->> 'subject_name', (select name from app.catalog_item where catalog_code = 'SUBJECT' and code = 'DAI'), '991: dòng ghi danh trả tên môn');
select is(pg_temp.row_of('GD991B') ->> 'grade_code', 'K09', '991: khối là khối của lớp đang xếp');
select is(pg_temp.row_of('GD991C') ->> 'grade_code', null, '991: chưa có lớp thì khối trống');
-- Lọc.
select is(pg_temp.codes('{"subject_code": ["TOAN"]}'), 'GD991B,GD991C', '991: lọc Môn Toán');
select is(pg_temp.codes('{"grade_code": ["K08"]}'), 'GD991A', '991: lọc Khối K08 theo lớp đang xếp');
select is(pg_temp.codes('{"grade_code": ["K09"], "subject_code": ["TOAN"]}'), 'GD991B', '991: lọc Khối và Môn cùng lúc là VÀ; ghi danh chưa có lớp không khớp Khối');
select is(pg_temp.codes('{"subject_code": [], "grade_code": []}'), 'GD991A,GD991B,GD991C', '991: danh sách rỗng thì không lọc');
-- Nhóm.
select is(pg_temp.groups('branch'), 'CS1=3', '991: nhóm theo Cơ sở (nhãn mã cơ sở)');
select is((app.enrollment_group_counts('{"q": "GD991", "subject_code": ["TOAN"]}', array['subject']) -> 'groups' -> 0 ->> 'count')::int, 2, '991: nhóm theo Môn đếm đúng');
select is((select count(*)::int from jsonb_array_elements(app.enrollment_group_counts('{"q": "GD991"}', array['grade']) -> 'groups') g where g ->> 'k1' = ''), 1, '991: nhóm Khối có nhóm «Chưa có» cho ghi danh chưa xếp lớp');
select is(pg_temp.err($$select app.enrollment_group_counts('{}', array['grade', 'branch'])$$), null, '991: nhóm hai cấp Khối, Cơ sở được');
select is(pg_temp.err($$select app.enrollment_group_counts('{}', array['room'])$$), 'HMT_NHOM_SAI', '991: chặn: trường nhóm lạ');
reset role;

select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
set local role authenticated;
select is(pg_temp.codes('{"subject_code": ["TOAN"]}'), '', '991: chặn: cơ sở khác không thấy ghi danh CS1 khi lọc Môn');
reset role;

select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select is(pg_temp.err($$select app.enrollment_group_counts('{}', array['grade'])$$), 'HMT_KHONG_CO_QUYEN', '991: chặn: giáo viên không đọc được số nhóm ghi danh');
select is(pg_temp.err($$select app.enrollment_group_label('grade', 'K08')$$), '42501', '991: chặn: hàm nhãn không gọi thẳng được');
reset role;

select * from finish();
rollback;
