-- Mig 1063: app.class_assign_precheck (Soi UX LOP-03 dòng 129, khung SOI2_LOP03_hop_co_em_loi): xem trước xếp nhiều ghi danh vào một lớp.
-- Luật: R-GD-05 (chỉ Chờ xếp lớp), R-GD-08 (khối, còn chỗ, tính dồn trong lô), không trùng giờ, quyền cơ sở, chỉ đọc. Dữ liệu giả.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@gd1063.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@gd1063.hoamatoan.invalid',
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

select pg_temp.sudo($$insert into app.sales_package (code, name, package_type_code, subject_code, grade_from_code, grade_to_code) values
  ('LC-DAI-K08-1063', 'Đại số 8 giả 1063', 'LC', 'DAI', 'K08', null), ('LC-DAI-K05-1063', 'Đại số 5 giả 1063', 'LC', 'DAI', 'K05', null)$$);
create function pg_temp.pk(p_code text) returns uuid language sql stable security definer as $$ select id from app.sales_package where code = p_code $$;
grant execute on all functions in schema pg_temp to public;

-- Lớp CS1: A Đại K08 thứ Hai 18:00 mỗi tuần, sĩ số 2 (lớp đích); C Đại K08 cùng giờ (em 2 đang học, để thử trùng giờ).
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
select pg_temp.mkclass('a', 'CS1', 'DAI', 'K08', pg_temp.w(2), 1, 2, true);
select pg_temp.mkclass('c', 'CS1', 'DAI', 'K08', pg_temp.w(2), 1, 10, true);
reset role;

select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHG1063', 'Phụ huynh giả 1063', '0900106301', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'HSG1063' || n, (select id from app.parent where code = 'PHG1063'), 'Em giả 1063 ' || chr(64 + n), 2012, pg_temp.cs('CS1') from generate_series(1, 6) n$$);
create function pg_temp.st(p_n integer) returns uuid language sql stable security definer as $$ select id from app.student where code = 'HSG1063' || p_n $$;
grant execute on all functions in schema pg_temp to public;
-- E1 em 1 Chờ xếp (xếp được); E2 em 2 Chờ xếp nhưng em 2 đang học lớp C cùng giờ (E2C); E3 em 3 gói K05 (không hợp khối);
-- E4 em 4 Đang học (không Chờ xếp lớp); E5, E6 em 5, 6 Chờ xếp (lớp A chỉ 2 chỗ: E1, E5 chiếm, E6 hết chỗ).
select pg_temp.sudo($$insert into app.enrollment (code, student_id, parent_id, branch_id, package_id, subject_code, delivery_mode_code, status_code, purchased_hours)
  select v.code, pg_temp.st(v.n), (select parent_id from app.student where id = pg_temp.st(v.n)), pg_temp.cs('CS1'), pg_temp.pk(v.pk), 'DAI', 'OFF', v.status, 24
    from (values ('GD1063E1', 1, 'LC-DAI-K08-1063', 'CHO_XEP_LOP'), ('GD1063E2', 2, 'LC-DAI-K08-1063', 'CHO_XEP_LOP'),
                 ('GD1063E2C', 2, 'LC-DAI-K08-1063', 'DANG_HOC'), ('GD1063E3', 3, 'LC-DAI-K05-1063', 'CHO_XEP_LOP'),
                 ('GD1063E4', 4, 'LC-DAI-K08-1063', 'DANG_HOC'), ('GD1063E5', 5, 'LC-DAI-K08-1063', 'CHO_XEP_LOP'),
                 ('GD1063E6', 6, 'LC-DAI-K08-1063', 'CHO_XEP_LOP')) v (code, n, pk, status)$$);
create function pg_temp.en(p_code text) returns uuid language sql stable security definer as $$ select id from app.enrollment where code = p_code $$;
grant execute on all functions in schema pg_temp to public;
select pg_temp.sudo($$insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date) values
  (pg_temp.en('GD1063E2C'), pg_temp.c('c'), pg_temp.cs('CS1'), current_date)$$);

-- ================= Xem trước một lô =================
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
set local role authenticated;
create temp table r as
  select x.v, x.n from jsonb_array_elements(app.class_assign_precheck(pg_temp.c('a'),
    array[pg_temp.en('GD1063E1'), pg_temp.en('GD1063E2'), pg_temp.en('GD1063E3'), pg_temp.en('GD1063E4'),
          pg_temp.en('GD1063E5'), pg_temp.en('GD1063E6'), pg_temp.en('GD1063E1')], pg_temp.w(2))) with ordinality as x(v, n);
grant select on r to public;
create function pg_temp.res(p_code text) returns jsonb language sql stable as $$ select v from r where (v ->> 'enrollment_id')::uuid = pg_temp.en(p_code) $$;
grant execute on all functions in schema pg_temp to public;

select is((select count(*) from r), 6::bigint, 'Mỗi ghi danh một dòng kết quả, id trùng chỉ tính một lần');
select is((select string_agg(v ->> 'enrollment_id', ',' order by n) from r),
  (select string_agg(pg_temp.en(c)::text, ',' order by o) from unnest(array['GD1063E1','GD1063E2','GD1063E3','GD1063E4','GD1063E5','GD1063E6']) with ordinality t(c, o)),
  'Kết quả theo đúng thứ tự đầu vào');
select is((pg_temp.res('GD1063E1') ->> 'ok')::boolean, true, 'Ghi danh Chờ xếp lớp hợp lớp, không trùng giờ: Xếp được');
select is(pg_temp.res('GD1063E2') ->> 'code', 'HMT_XEP_LOP_TRUNG_GIO', 'Em đang học lớp khác cùng giờ: báo Trùng giờ');
select is(pg_temp.res('GD1063E3') ->> 'code', 'HMT_LOP_SAI_KHOI', 'Gói khối 5, lớp khối 8: báo không hợp lớp (sai khối)');
select is(pg_temp.res('GD1063E4') ->> 'code', 'HMT_GHI_DANH_KHONG_CHO_XEP', 'R-GD-05: ghi danh Đang học không xếp lớp lần đầu');
select is((pg_temp.res('GD1063E5') ->> 'ok')::boolean, true, 'Em thứ hai xếp được vẫn còn chỗ (sĩ số 2)');
select is(pg_temp.res('GD1063E6') ->> 'code', 'HMT_LOP_HET_CHO', 'Chỗ tính dồn trong lô: em thứ ba Xếp được vượt sĩ số báo hết chỗ');
select ok(length(pg_temp.res('GD1063E2') ->> 'message') > 0, 'Dòng lỗi có câu tiếng Việt để giao diện hiện thẳng');
reset role;

select is((select status_code from app.enrollment where id = pg_temp.en('GD1063E1')), 'CHO_XEP_LOP', 'Chỉ đọc: ghi danh vẫn Chờ xếp lớp sau khi xem trước');
select is((select count(*) from app.enrollment_class where class_id = pg_temp.c('a')), 0::bigint, 'Chỉ đọc: chưa có dòng xếp lớp nào vào lớp A');

-- Ngày vào lớp không phải buổi của lớp: từng em báo ngày sai.
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
set local role authenticated;
select is(app.class_assign_precheck(pg_temp.c('a'), array[pg_temp.en('GD1063E1')], pg_temp.w(2) + 1) -> 0 ->> 'code', 'HMT_NGAY_VAO_LOP_SAI',
  'Ngày vào lớp không đúng thứ có lịch: báo ngày sai');
select is(pg_temp.err($$select app.class_assign_precheck(pg_temp.c('a'), array[]::uuid[], pg_temp.w(2))$$), 'HMT_THIEU_THONG_TIN', 'Chưa chọn ghi danh nào: chặn');
select is(pg_temp.err($$select app.class_assign_precheck(pg_temp.c('a'), array[pg_temp.en('GD1063E1')], null)$$), 'HMT_THIEU_THONG_TIN', 'Chưa chọn ngày vào lớp: chặn');
reset role;

-- Buổi sắp tới của lớp để chọn ngày vào lớp.
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
set local role authenticated;
select ok(jsonb_array_length(app.class_assign_dates(pg_temp.c('a'))) between 1 and 8, 'Lớp đã duyệt có buổi sắp tới để chọn ngày vào lớp');
select ok((select bool_and((d ->> 'date')::date >= current_date) from jsonb_array_elements(app.class_assign_dates(pg_temp.c('a'))) d), 'Buổi gợi ý đều từ hôm nay trở đi');
reset role;
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
set local role authenticated;
select isnt(pg_temp.err($$select app.class_assign_dates(pg_temp.c('a'))$$), null, 'CSKH cơ sở khác: không xem buổi của lớp CS1');
reset role;

-- Quyền: CSKH cơ sở khác (CS5) không xem trước được cho lớp CS1; Giáo viên không có quyền Ghi danh · Sửa.
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
set local role authenticated;
select isnt(pg_temp.err($$select app.class_assign_precheck(pg_temp.c('a'), array[pg_temp.en('GD1063E1')], pg_temp.w(2))$$), null, 'CSKH cơ sở khác: chặn cả lần gọi');
reset role;
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select isnt(pg_temp.err($$select app.class_assign_precheck(pg_temp.c('a'), array[pg_temp.en('GD1063E1')], pg_temp.w(2))$$), null, 'Giáo viên: chặn');
reset role;

-- Xếp thật các em Xếp được bằng hàm cũ: lớp A có đúng E1, E5.
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
set local role authenticated;
select is(app.assign_enrollments_to_classes(jsonb_build_array(
  jsonb_build_object('enrollment_id', pg_temp.en('GD1063E1'), 'class_id', pg_temp.c('a'), 'start_date', pg_temp.w(2)),
  jsonb_build_object('enrollment_id', pg_temp.en('GD1063E5'), 'class_id', pg_temp.c('a'), 'start_date', pg_temp.w(2)))), 2,
  'Xếp các em Xếp được bằng app.assign_enrollments_to_classes');
reset role;
select is((select count(*) from app.enrollment_class where class_id = pg_temp.c('a')), 2::bigint, 'Lớp A có đúng hai em sau khi xếp');

select * from finish();
rollback;
