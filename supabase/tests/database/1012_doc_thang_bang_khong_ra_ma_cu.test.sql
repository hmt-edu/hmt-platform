-- Migration 1012 (R-GV-13, Chat chọn (a) 04:06): thu quyền đọc thẳng cột legacy_ref, search_text của học sinh, lớp, ghi danh; tìm chung
-- (search_records) vẫn đúng phạm vi cho từng vai trò. Dữ liệu giả.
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

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm1'), ('cskh1'), ('gv1'), ('sale1'), ('sale2'), ('ta1');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@t1012.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@t1012.hoamatoan.invalid', (select id from app.branch where code = case when u.key = 'sale2' then 'CS2' else 'CS1' end), false from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('cskh1', 'CSKH'), ('gv1', 'TEACHER'), ('sale1', 'SALES'), ('sale2', 'SALES'), ('ta1', 'TA')) v(key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) values ('VAN_HANH_LOP', pg_temp.cs('CS1'), true)
  on conflict (module_code, branch_id) do update set enabled = true$$);
-- Bài này dựng lớp bằng một người (mig 973): cho phép tự duyệt.
select pg_temp.sudo($$update app.setting_def set value = 'true' where key = 'class_self_approval_allowed'$$);
-- Tìm chung: các loại bản ghi ra cho chữ tìm, chỉ lấy bản ghi giả của bài.
create function pg_temp.hits(p_q text) returns text language sql as $$
  select coalesce(string_agg(entity_type || ':' || code, ',' order by entity_type, code), '')
    from app.search_records(p_q) where code like '%1012%' $$;
set local check_function_bodies = off;
create function pg_temp.class_code() returns text language sql security definer as $$ select c.code from app.class c where c.id = (select id from cl) $$;
create function pg_temp.class_hits(p_q text) returns int language sql as $$
  select count(*)::int from app.search_records(p_q) where entity_type = 'CLASS' and entity_id = (select id from cl) $$;
create function pg_temp.e_id() returns uuid language sql stable security definer as $$ select id from app.enrollment where code = 'GDT1012A' $$;
reset check_function_bodies;
grant execute on all functions in schema pg_temp to public;

select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values
  ('PHT1012A', 'Phụ huynh giả 1012 A', '0900101201', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id, legacy_ref) values
  ('HST1012A', (select id from app.parent where code = 'PHT1012A'), 'Em giả 1012 A', 2014, pg_temp.cs('CS1'), '0900101201|Em giả 1012 A|2014-03-04')$$);

set local role authenticated;
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
create temp table cl as
select (app.create_class(jsonb_build_object('branch_id', pg_temp.cs('CS1'), 'year_code', '2627', 'subject_code', 'TOAN', 'grade_code', 'K08',
          'class_type_code', 'CB', 'level_code', 'A', 'max_students', 0, 'start_date', current_date + 7, 'total_sessions', 2,
          'slots', jsonb_build_array(jsonb_build_object('weekday', extract(isodow from current_date + 7)::int, 'start_time', '18:00', 'end_time', '19:30',
                                                        'repeat_weeks', 1, 'first_date', current_date + 7, 'teacher_id', pg_temp.uid('gv1'))))) ->> 'id')::uuid as id;
grant select on cl to public;
select app.transition_class((select id from cl), 'DA_TRINH');
select app.transition_class((select id from cl), 'DA_XAC_NHAN');
select app.transition_class((select id from cl), 'DA_DUYET');
reset role;
update app.class set legacy_ref = 'LR-0900101201|Em giả 1012 A|2014-03-04-TOAN' where id = (select id from cl);
insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code, legacy_ref)
select 'GDT1012A', s.id, s.parent_id, s.branch_id, 'TOAN', '0900101201|Em giả 1012 A|2014-03-04#TOAN' from app.student s where s.code = 'HST1012A';
select app.add_opening_hours((select id from app.enrollment where code = 'GDT1012A'), 10, 'DOT-T1012');
set local role authenticated;
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select app.assign_enrollment_class((select id from app.enrollment where code = 'GDT1012A'), (select id from cl), current_date + 7);

-- Giáo viên được phân công: đọc thẳng cột thường vẫn được; cột mã cũ, chữ tìm bị từ chối (R-GV-13).
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is((select code from app.student where code = 'HST1012A'), 'HST1012A', 'Đúng: giáo viên đọc thẳng cột thường của em trong lớp mình');
select is((select count(*)::int from app.class where id = (select id from cl)), 1, 'Đúng: giáo viên đọc thẳng cột thường của lớp mình');
select is((select count(*)::int from app.enrollment where code = 'GDT1012A'), 1, 'Đúng: giáo viên đọc thẳng cột thường của ghi danh lớp mình');
select is(pg_temp.err($$select legacy_ref from app.student where code = 'HST1012A'$$), '42501', 'Chặn: giáo viên đọc thẳng mã cũ học sinh');
select is(pg_temp.err($$select search_text from app.student where code = 'HST1012A'$$), '42501', 'Chặn: giáo viên đọc thẳng chữ tìm học sinh');
select is(pg_temp.err($$select legacy_ref from app.class limit 1$$), '42501', 'Chặn: giáo viên đọc thẳng mã cũ lớp');
select is(pg_temp.err($$select search_text from app.class limit 1$$), '42501', 'Chặn: giáo viên đọc thẳng chữ tìm lớp');
select is(pg_temp.err($$select legacy_ref from app.enrollment limit 1$$), '42501', 'Chặn: giáo viên đọc thẳng mã cũ ghi danh');
select is(pg_temp.err($$select search_text from app.enrollment limit 1$$), '42501', 'Chặn: giáo viên đọc thẳng chữ tìm ghi danh');
select is(pg_temp.err($$select * from app.student limit 1$$), '42501', 'Chặn: giáo viên đọc thẳng cả dòng (select *) học sinh');
-- Tìm chung của giáo viên: không dò được SĐT trong mã cũ; mã lớp vẫn tìm được.
select is(pg_temp.hits('0900101201'), '', 'Chặn: giáo viên tìm chung bằng SĐT trong mã cũ không ra em, lớp nào');
select is((select count(*)::int from app.search_match_student_ids('0900101201')), 0, 'Chặn: giáo viên gọi thẳng hàm khớp học sinh bằng SĐT không ra id');
select is((select count(*)::int from app.search_match_class_ids('0900101201')), 0, 'Chặn: giáo viên gọi thẳng hàm khớp lớp bằng SĐT không ra id');
select is(pg_temp.class_hits(app.fold_text(pg_temp.class_code())), 1, 'Đúng: giáo viên tìm chung theo mã lớp ra lớp mình');
-- Trợ giảng không được phân công: không ra gì.
select pg_temp.claims(pg_temp.uid('ta1'), 'aal1');
select is(pg_temp.class_hits(app.fold_text(pg_temp.class_code())), 0, 'Chặn: trợ giảng không phân công tìm chung không ra lớp');
select is((select count(*)::int from app.search_match_class_ids(app.fold_text(pg_temp.class_code()))), 0, 'Chặn: hàm khớp lớp không trả id lớp ngoài phạm vi');
select is((select count(*)::int from app.search_match_student_ids('em gia 1012')), 0, 'Chặn: hàm khớp học sinh không trả id em ngoài phạm vi');

-- Sale cùng cơ sở: tìm chung như cũ, cả theo mã cũ.
select pg_temp.claims(pg_temp.uid('sale1'), 'aal1');
select is(pg_temp.hits('em gia 1012'), 'STUDENT:HST1012A', 'Đúng: Sale tìm chung theo tên ra em');
select is(pg_temp.hits('2014-03-04'), 'STUDENT:HST1012A', 'Đúng: Sale tìm chung theo mã cũ học sinh vẫn ra (không đổi)');
select is(pg_temp.class_hits('0900101201'), 1, 'Đúng: Sale cùng cơ sở tìm chung theo mã cũ lớp vẫn ra lớp');
select is(pg_temp.class_hits(app.fold_text(pg_temp.class_code())), 1, 'Đúng: Sale cùng cơ sở tìm chung theo mã lớp ra lớp');
-- Sale cơ sở khác: học sinh ra (phạm vi học sinh toàn hệ thống), lớp CS1 không ra (phạm vi lớp theo cơ sở).
select pg_temp.claims(pg_temp.uid('sale2'), 'aal1');
select is(pg_temp.hits('em gia 1012'), 'STUDENT:HST1012A', 'Đúng: Sale cơ sở khác tìm chung ra học sinh (phạm vi học sinh toàn hệ thống)');
select is(pg_temp.class_hits(app.fold_text(pg_temp.class_code())), 0, 'Chặn: Sale cơ sở khác tìm chung không ra lớp CS1');
-- Trưởng cơ sở: như cũ.
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is(pg_temp.hits('0900101201'), 'PARENT:PHT1012A,STUDENT:HST1012A', 'Đúng: Trưởng cơ sở tìm chung bằng SĐT ra phụ huynh, em như cũ');
select is(pg_temp.class_hits('0900101201'), 1, 'Đúng: Trưởng cơ sở tìm chung theo mã cũ lớp ra lớp');
select is(pg_temp.err($$select legacy_ref from app.class limit 1$$), '42501', 'Chặn: mọi vai trò đọc thẳng cột mã cũ đều bị từ chối (đọc qua hàm)');

-- (4) Bảo lưu theo dữ liệu cũ (Tester 06:13): giao diện hỏi qua hàm, không lọc thẳng mã cũ.
reset role;
update app.enrollment set status_code = 'BAO_LUU', legacy_hold_from = date '2026-11-02' where code = 'GDT1012A';
set local role authenticated;
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
select is((select legacy_hold_from from app.enrollment_legacy_hold_from(array[(select id from app.enrollment where code = 'GDT1012A')])),
          date '2026-11-02', 'Đúng: giáo viên lớp mình nhận ngày bắt đầu của ghi danh Bảo lưu dữ liệu cũ qua hàm');
select pg_temp.claims(pg_temp.uid('sale2'), 'aal1');
select is((select count(*)::int from app.enrollment_legacy_hold_from(array[(select pg_temp.e_id())])), 0,
          'Chặn: người ngoài phạm vi ghi danh không nhận dòng nào');
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is((select count(*)::int from app.enrollment_legacy_hold_from(array[(select id from app.enrollment where code = 'GDT1012A')])), 1,
          'Đúng: Trưởng cơ sở nhận ghi danh Bảo lưu dữ liệu cũ của cơ sở');
reset role;
insert into app.enrollment_hold (enrollment_id, student_id, branch_id, kind_code, start_date, end_date, reason_code, status_code)
select e.id, e.student_id, e.branch_id, 'MOI', date '2026-11-02', date '2027-01-02',
       (select code from app.catalog_item where catalog_code = 'HOLD_REASON' and is_active order by sort_order limit 1), 'DANG_BAO_LUU'
  from app.enrollment e where e.code = 'GDT1012A';
set local role authenticated;
select pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
select is((select count(*)::int from app.enrollment_legacy_hold_from(array[(select id from app.enrollment where code = 'GDT1012A')])), 0,
          'Đúng: đã có bản ghi bảo lưu thì không còn là Bảo lưu dữ liệu cũ');
select is(pg_temp.err($$select * from app.enrollment_legacy_hold_from(array(select gen_random_uuid() from generate_series(1, 1000)))$$),
          'HMT_QUA_NHIEU_DONG', 'Chặn: danh sách dài hơn một trang');

-- Canh quyền cột (Code F 04:35): mỗi cột của ba bảng người dùng đọc thẳng được, trừ legacy_ref, search_text.
-- Thêm cột mới vào app.student, app.class, app.enrollment mà quên cấp quyền đọc cho authenticated thì bài này đỏ.
reset role;
select is((select coalesce(string_agg(c.table_name || '.' || c.column_name, ', ' order by c.table_name, c.column_name), '')
             from information_schema.columns c
            where c.table_schema = 'app' and c.table_name in ('student', 'class', 'enrollment')
              and c.column_name not in ('legacy_ref', 'search_text')
              and not has_column_privilege('authenticated', format('app.%I', c.table_name), c.column_name, 'SELECT')), '',
          'Đúng: người dùng đọc thẳng được mọi cột của học sinh, lớp, ghi danh trừ mã cũ, chữ tìm (cột mới phải cấp quyền đọc)');
select is((select count(*)::int from information_schema.columns c
            where c.table_schema = 'app' and c.table_name in ('student', 'class', 'enrollment')
              and c.column_name in ('legacy_ref', 'search_text')
              and has_column_privilege('authenticated', format('app.%I', c.table_name), c.column_name, 'SELECT')), 0,
          'Chặn: người dùng không có quyền đọc thẳng mã cũ, chữ tìm của học sinh, lớp, ghi danh');
select is((select count(*)::int from information_schema.columns c
            where c.table_schema = 'app' and c.table_name in ('student', 'class', 'enrollment')
              and has_column_privilege('anon', format('app.%I', c.table_name), c.column_name, 'SELECT')), 0,
          'Chặn: khách chưa đăng nhập không đọc cột nào của học sinh, lớp, ghi danh');

select * from finish();
rollback;
