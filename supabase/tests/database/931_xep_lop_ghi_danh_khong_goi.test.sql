-- Mig 931: hộp Xếp lớp (GD-03) cho ghi danh NẠP đầu kỳ không có gói: lọc lớp theo cơ sở + môn của ghi danh; luật xếp lớp giữ nguyên.
-- Luật: R-GD-08 (lớp đã duyệt, đúng cơ sở, còn chỗ), R-GD-06 (môn), R-GD-14 (ngày vào lớp), phạm vi cơ sở, quyền Ghi danh · Sửa. Dữ liệu giả.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@gd931.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@gd931.hoamatoan.invalid',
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


-- Gói Hình 8 (cho ghi danh có gói của cùng em) và Đại 8 (đối chứng: ghi danh có gói vẫn lọc khối).
select pg_temp.sudo($$insert into app.sales_package (code, name, package_type_code, subject_code, grade_from_code, grade_to_code) values
  ('LC-DAI-K08-931', 'Đại số 8 giả 931', 'LC', 'DAI', 'K08', null), ('LC-HINH-K08-931', 'Hình học 8 giả 931', 'LC', 'HINH', 'K08', null)$$);
create function pg_temp.pk(p_code text) returns uuid language sql stable security definer as $$ select id from app.sales_package where code = p_code $$;
grant execute on all functions in schema pg_temp to public;

-- Lớp CS1: A Đại K08 (nhóm với B), B Hình K08 luân phiên, D Đại K08 thứ Ba, K Đại K05 (khác khối), N Đại Nháp, F Đại đầy (sĩ số 1),
--          V Văn K08 (khác môn); CS5: X Đại K08.
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
select pg_temp.mkclass('a', 'CS1', 'DAI', 'K08', pg_temp.w(2), 2, 10, true);
select pg_temp.mkclass('b', 'CS1', 'HINH', 'K08', pg_temp.w(3), 2, 10, true);
select pg_temp.mkclass('d', 'CS1', 'DAI', 'K08', pg_temp.w(2), 1, 10, true, 2);
select pg_temp.mkclass('k', 'CS1', 'DAI', 'K05', pg_temp.w(2), 1, 10, true, 3);
select pg_temp.mkclass('n', 'CS1', 'DAI', 'K08', pg_temp.w(2), 1, 10, false, 4);
select pg_temp.mkclass('f', 'CS1', 'DAI', 'K08', pg_temp.w(4), 1, 1, true, 5);
select pg_temp.mkclass('v', 'CS1', 'VAN', 'K08', pg_temp.w(2), 1, 10, true, 6);
select pg_temp.mkclass('x', 'CS5', 'DAI', 'K08', pg_temp.w(2), 1, 10, true);
reset role;
select pg_temp.sudo($$update app.class set group_id = (select (app.create_class_group(pg_temp.cs('CS1'), 'K08', 'Nhóm 8M931')))
  where id in (pg_temp.c('a'), pg_temp.c('b'))$$);

-- Hồ sơ giả: em 1 khối 8 (hai ghi danh: N1 Đại NẠP không gói, P1 Hình có gói); em 2 chưa biết khối (N2 Đại không gói); em 3 Đang học lớp F (làm F đầy).
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values ('PHG931A', 'Phụ huynh giả 931', '0900931001', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, grade, branch_id)
  select 'HSG931' || n, (select id from app.parent where code = 'PHG931A'), 'Em giả 931 ' || chr(64 + n),
         -- Mig 950: khối tính từ năm sinh; em 2 «chưa có khối» = năm sinh ngoài khối 1..12.
         case when n = 2 then 1990 else app.student_birth_year_for_grade(8::smallint, pg_temp.cs('CS1')) end, null, pg_temp.cs('CS1') from generate_series(1, 3) n$$);
create function pg_temp.st(p_n integer) returns uuid language sql stable security definer as $$ select id from app.student where code = 'HSG931' || p_n $$;
grant execute on all functions in schema pg_temp to public;
select pg_temp.sudo($$insert into app.enrollment (code, student_id, parent_id, branch_id, package_id, subject_code, delivery_mode_code, status_code, purchased_hours)
  select v.code, pg_temp.st(v.n), (select parent_id from app.student where id = pg_temp.st(v.n)), pg_temp.cs('CS1'), pg_temp.pk(v.pk), v.subj, 'OFF', v.status, 24
    from (values ('GD931N1', 1, null, 'DAI', 'CHO_XEP_LOP'), ('GD931P1', 1, 'LC-HINH-K08-931', 'HINH', 'CHO_XEP_LOP'),
                 ('GD931N2', 2, null, 'DAI', 'CHO_XEP_LOP'), ('GD931F', 3, 'LC-DAI-K08-931', 'DAI', 'DANG_HOC')) v (code, n, pk, subj, status)$$);
create function pg_temp.en(p_code text) returns uuid language sql stable security definer as $$ select id from app.enrollment where code = p_code $$;
create function pg_temp.codes(p_enrol text) returns text language sql stable as $$
  select string_agg(k.key, ',' order by k.key) from jsonb_array_elements(app.enrollment_assign_options(pg_temp.en(p_enrol)) -> 'classes') c
    join cl k on k.id = (c ->> 'id')::uuid $$;
grant execute on all functions in schema pg_temp to public;
select pg_temp.sudo($$insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date) values (pg_temp.en('GD931F'), pg_temp.c('f'), pg_temp.cs('CS1'), current_date)$$);

-- ================= Danh sách lớp cho ghi danh không gói =================
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
set local role authenticated;
select is(pg_temp.codes('GD931N1'), 'a,d,k', 'Không gói: lớp Đã duyệt, đúng cơ sở, đúng môn Đại, còn chỗ (mọi khối); bỏ lớp Nháp, lớp đầy, lớp Văn, lớp CS5');
select is(app.enrollment_assign_options(pg_temp.en('GD931N1')) -> 'enrollment' ->> 'student_grade_code', 'K08', 'Trả khối hiện tại của học sinh (K08) để điền sẵn ô Khối');
select is(app.enrollment_assign_options(pg_temp.en('GD931N1')) -> 'enrollment' ->> 'subject_code', 'DAI', 'Trả môn của ghi danh');
select is(app.enrollment_assign_options(pg_temp.en('GD931N2')) -> 'enrollment' -> 'student_grade_code', 'null'::jsonb, 'Học sinh chưa có khối: khối null');
select is(pg_temp.codes('GD931N2'), 'a,d,k', 'Học sinh chưa có khối vẫn có danh sách lớp');
-- Trước mig 931: em có cả ghi danh có gói và không gói thì vòng nhóm lớp báo «Không tìm thấy gói».
select is(pg_temp.err(format($$select app.enrollment_assign_options('%s')$$, pg_temp.en('GD931P1'))), null, 'Em có ghi danh không gói: mở hộp từ ghi danh có gói không còn báo lỗi');
select is(jsonb_array_length(app.enrollment_assign_options(pg_temp.en('GD931N1')) -> 'groups' -> 0 -> 'pairs'), 2, 'Nhóm lớp ghép cả ghi danh không gói (Đại → A) và có gói (Hình → B)');
select is(pg_temp.codes('GD931P1'), 'b', 'Ghi danh có gói giữ như cũ: chỉ lớp đúng môn, khối của gói');
select is((select string_agg(k.key, ',' order by k.key) from jsonb_array_elements(app.enrollment_matching_classes(pg_temp.pk('LC-DAI-K08-931'), null, null)) c
            join cl k on k.id = (c ->> 'id')::uuid), 'a,d', 'Gọi ba tham số như cũ: gói Đại K08 vẫn bỏ lớp K05');
select is(pg_temp.err($$select app.enrollment_matching_classes(gen_random_uuid(), null, null)$$), 'HMT_KHONG_TIM_THAY', 'Mã gói không tồn tại vẫn báo lỗi');
reset role;

-- ================= Phạm vi, quyền =================
select pg_temp.claims(pg_temp.uid('cskh5'), 'aal1');
set local role authenticated;
select is(pg_temp.err(format($$select app.enrollment_assign_options('%s')$$, pg_temp.en('GD931N1'))), 'HMT_KHONG_TIM_THAY', 'Chặn: ghi danh cơ sở khác không mở được');
reset role;
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
set local role authenticated;
select is(pg_temp.err(format($$select app.enrollment_assign_options('%s')$$, pg_temp.en('GD931N1'))), 'HMT_KHONG_CO_QUYEN', 'Chặn: Sale không xếp lớp (cần Ghi danh · Sửa)');
reset role;

-- ================= Xếp lớp ghi danh không gói: luật giữ nguyên =================
-- Lớp Nháp chưa có buổi, lớp CS5 người CS1 không đọc được buổi: dùng ngày cố định (luật lớp kiểm trước ngày vào lớp).
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
set local role authenticated;
select is(pg_temp.err(format($$select app.assign_enrollments_to_classes('[{"enrollment_id": "%s", "class_id": "%s", "start_date": "%s"}]')$$,
  pg_temp.en('GD931N1'), pg_temp.c('n'), pg_temp.w(2))), 'HMT_LOP_CHUA_DUYET', 'Chặn: lớp Nháp');
select is(pg_temp.err(format($$select app.assign_enrollments_to_classes('[{"enrollment_id": "%s", "class_id": "%s", "start_date": "%s"}]')$$,
  pg_temp.en('GD931N1'), pg_temp.c('f'), (select min(session_date) from app.class_session where class_id = pg_temp.c('f')))), 'HMT_LOP_HET_CHO', 'Chặn: lớp đã đủ sĩ số');
select is(pg_temp.err(format($$select app.assign_enrollments_to_classes('[{"enrollment_id": "%s", "class_id": "%s", "start_date": "%s"}]')$$,
  pg_temp.en('GD931N1'), pg_temp.c('x'), pg_temp.w(2))), 'HMT_LOP_SAI_CO_SO', 'Chặn: lớp cơ sở khác');
select is(pg_temp.err(format($$select app.assign_enrollments_to_classes('[{"enrollment_id": "%s", "class_id": "%s", "start_date": "%s"}]')$$,
  pg_temp.en('GD931N1'), pg_temp.c('a'), current_date - 100)), 'HMT_NGAY_VAO_LOP_SAI', 'Chặn: ngày vào lớp sai');
select is(app.assign_enrollments_to_classes(format('[{"enrollment_id": "%s", "class_id": "%s", "start_date": "%s"}]',
  pg_temp.en('GD931N1'), pg_temp.c('a'), (select min(session_date) from app.class_session where class_id = pg_temp.c('a')))::jsonb), 1, 'Đúng: xếp ghi danh không gói vào lớp Đại A');
reset role;
select is((select status_code from app.enrollment where id = pg_temp.en('GD931N1')), 'DA_XEP_LOP', 'Ghi danh không gói sang Đã xếp lớp');

select * from finish();
rollback;
