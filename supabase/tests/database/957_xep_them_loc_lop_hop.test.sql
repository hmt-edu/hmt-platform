-- Migration 957: bộ lọc fits_class_id của app.enrollment_list và app.enrollment_group_counts («Xếp thêm», Soi UX LOP-03).
-- Luật: R-GD-06 (môn, khối của gói; ghi danh nạp không gói chỉ theo môn, mig 931), phạm vi cơ sở, R-GV-13. Dữ liệu giả.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@gd957.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@gd957.hoamatoan.invalid',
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


-- Gói giả: Đại 8, Toán 8 (gói Toán hợp lớp Đại, Hình), Đại 5.
select pg_temp.sudo($$insert into app.sales_package (code, name, package_type_code, subject_code, grade_from_code, grade_to_code) values
  ('LC-DAI-K08-957', 'Đại số 8 giả 957', 'LC', 'DAI', 'K08', null), ('LC-TOAN-K08-957', 'Toán 8 giả 957', 'LC', 'TOAN', 'K08', null),
  ('LC-DAI-K05-957', 'Đại số 5 giả 957', 'LC', 'DAI', 'K05', null)$$);
create function pg_temp.pk(p_code text) returns uuid language sql stable security definer as $$ select id from app.sales_package where code = p_code $$;
grant execute on all functions in schema pg_temp to public;

-- Lớp CS1: a Đại K08, k Đại K05, v Văn K08.
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
select pg_temp.mkclass('a', 'CS1', 'DAI', 'K08', pg_temp.w(2), 1, 10, true);
select pg_temp.mkclass('k', 'CS1', 'DAI', 'K05', pg_temp.w(2), 1, 10, true, 3);
select pg_temp.mkclass('v', 'CS1', 'VAN', 'K08', pg_temp.w(2), 1, 10, true, 6);
reset role;

-- Ghi danh Chờ xếp lớp ở CS1: ba có gói (Đại 8, Toán 8, Đại 5), hai nạp không gói (Đại, Văn).
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHG957A', 'Phụ huynh giả 957', '0900957001', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, grade, branch_id)
  select 'HSG957' || n, (select id from app.parent where code = 'PHG957A'), 'Em giả 957 ' || chr(64 + n), 2012, 8, pg_temp.cs('CS1') from generate_series(1, 5) n$$);
select pg_temp.sudo($$insert into app.enrollment (code, student_id, parent_id, branch_id, package_id, subject_code, delivery_mode_code, status_code, purchased_hours)
  select v.code, st.id, st.parent_id, st.branch_id, pg_temp.pk(v.pk), v.subj, 'OFF', 'CHO_XEP_LOP', 24
    from (values ('GD957PD8', 1, 'LC-DAI-K08-957', 'DAI'), ('GD957PT8', 2, 'LC-TOAN-K08-957', 'TOAN'), ('GD957PD5', 3, 'LC-DAI-K05-957', 'DAI'),
                 ('GD957ND', 4, null, 'DAI'), ('GD957NV', 5, null, 'VAN')) v (code, n, pk, subj)
    join app.student st on st.code = 'HSG957' || v.n$$);

create function pg_temp.fits(p_class text) returns text language sql stable as $$
  select coalesce(string_agg(r ->> 'code', ',' order by r ->> 'code'), '')
    from jsonb_array_elements(app.enrollment_list(jsonb_build_object('q', 'GD957', 'fits_class_id', pg_temp.c(p_class))) -> 'rows') r $$;
create function pg_temp.fits_total(p_class text) returns int language sql stable as $$
  select (app.enrollment_group_counts(jsonb_build_object('q', 'GD957', 'fits_class_id', pg_temp.c(p_class)), array['status']) ->> 'total')::int $$;
grant execute on all functions in schema pg_temp to public;

select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
set local role authenticated;
select is(pg_temp.fits('a'), 'GD957ND,GD957PD8,GD957PT8', '957: lớp Đại 8 nhận gói Đại 8, gói Toán 8 và ghi danh nạp môn Đại; không nhận gói Đại 5, môn Văn');
select is(pg_temp.fits('k'), 'GD957ND,GD957PD5', '957: lớp Đại 5 nhận gói Đại 5 và ghi danh nạp môn Đại (không lọc khối khi không gói)');
select is(pg_temp.fits('v'), 'GD957NV', '957: lớp Văn chỉ nhận ghi danh môn Văn');
select is(pg_temp.fits_total('a'), 3, '957: số đếm nhóm cùng bộ lọc lớp hợp');
select is((app.enrollment_list('{"q": "GD957", "fits_class_id": ""}') ->> 'total')::int, 5, '957: fits_class_id rỗng thì không lọc');
select is((app.enrollment_list('{"q": "GD957", "fits_class_id": "00000000-0000-0000-0000-000000095799"}') ->> 'total')::int, 0, '957: lớp không tồn tại thì không ghi danh nào');
reset role;

select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
set local role authenticated;
select is(pg_temp.fits('a'), '', '957: chặn: cơ sở khác không thấy ghi danh CS1 dù lọc theo lớp CS1');
reset role;

select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select is(pg_temp.err($$select pg_temp.fits('a')$$), 'HMT_KHONG_CO_QUYEN', '957: chặn: giáo viên không đọc được danh sách ghi danh');
select is(pg_temp.err($$select app.enrollment_fits_class(null, 'DAI', pg_temp.c('a'))$$), '42501', '957: chặn: hàm con không gọi thẳng được');
reset role;

select * from finish();
rollback;
