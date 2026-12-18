begin;
-- Migration 746 (D-30-10): app.get_record_origin, nguồn tạo và người sửa cuối ở hồ sơ phụ huynh, học sinh. Quyền theo đúng quyền xem hồ sơ; về nhân sự chỉ trả tên. Dữ liệu giả.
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
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('sales1'), ('gv1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@e746.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@e746.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'sales1' then 'SALES' else 'TEACHER' end from u;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;

create temp table id (key text primary key, id uuid not null default gen_random_uuid());
insert into id (key) values ('p_opp'), ('p_none'), ('p_imp'), ('p_old'), ('s_test'), ('s_trial'), ('s_order'), ('s_old'), ('s_none'), ('o1'), ('o2'), ('dh');
grant select on id to authenticated;
create function pg_temp.i(p_key text) returns uuid language sql stable as $$ select id from id where key = p_key $$;
grant execute on function pg_temp.uid(text), pg_temp.cs(text), pg_temp.i(text) to public;

-- Dữ liệu dựng thẳng (tắt trigger và khoá ngoại trong giao dịch của bài). Trigger tắt nên created_at giữ đúng giá trị ghi vào:
-- bỏ trống là now() (cùng giao dịch), ghi giờ cũ là «tạo ở giao dịch khác».
set local session_replication_role = replica;
insert into app.parent (id, code, full_name, phone, branch_id, updated_by)
values (pg_temp.i('p_opp'), 'PHE746A', 'Phụ huynh giả A', '0900746001', pg_temp.cs('CS1'), pg_temp.uid('sales1'));
insert into app.parent (id, code, full_name, phone, branch_id, created_at)
values (pg_temp.i('p_none'), 'PHE746B', 'Phụ huynh giả B', '0900746002', pg_temp.cs('CS1'), now() - interval '9 days');
insert into app.parent (id, code, full_name, phone, branch_id, opportunity_import)
values (pg_temp.i('p_imp'), 'PHE746C', 'Phụ huynh giả C', '0900746003', pg_temp.cs('CS1'), true);
insert into app.parent (id, code, full_name, phone, branch_id, legacy_ref)
values (pg_temp.i('p_old'), 'PHE746D', 'Phụ huynh giả D', '0900746004', pg_temp.cs('CS1'), 'CU-746-D');
insert into app.opportunity (id, code, lead_id, parent_id, branch_id, owner_id, source_type_code, source_code)
select pg_temp.i(v.k), v.code, gen_random_uuid(), pg_temp.i(v.p), pg_temp.cs('CS1'), pg_temp.uid('sales1'), 'MARKETING', 'WEBSITE'
  from (values ('o1', 'CHE746A', 'p_opp'), ('o2', 'CHE746B', 'p_none')) v (k, code, p);
insert into app.student (id, code, parent_id, full_name, birth_year, branch_id, updated_by)
select pg_temp.i(v.k), v.code, pg_temp.i('p_opp'), 'Em giả ' || v.code, 2013, pg_temp.cs('CS1'), pg_temp.uid('sales1')
  from (values ('s_test', 'HSE746A'), ('s_trial', 'HSE746B'), ('s_order', 'HSE746C')) v (k, code);
insert into app.student (id, code, parent_id, full_name, birth_year, branch_id, legacy_ref)
values (pg_temp.i('s_old'), 'HSE746D', pg_temp.i('p_opp'), 'Em giả cũ', 2013, pg_temp.cs('CS1'), 'CU-746-HS');
insert into app.student (id, code, parent_id, full_name, birth_year, branch_id, created_at)
values (pg_temp.i('s_none'), 'HSE746E', pg_temp.i('p_opp'), 'Em giả không rõ nguồn', 2013, pg_temp.cs('CS1'), now() - interval '9 days');
insert into app.student_test (id, code, opportunity_id, prospect_student_id, student_id, branch_id, test_branch_id, created_branch_id, subject_code, grade_code, mode_code, level_code, scheduled_at, owner_id)
values (gen_random_uuid(), 'PKE746', pg_temp.i('o1'), gen_random_uuid(), pg_temp.i('s_test'), pg_temp.cs('CS1'), pg_temp.cs('CS1'), pg_temp.cs('CS1'), 'TOAN', 'K08', 'OFFLINE', 'CB', now() + interval '1 hour', pg_temp.uid('sales1'));
insert into app.session_attendance (id, session_id, class_id, branch_id, student_id, is_trial, trial_opportunity_id)
values (gen_random_uuid(), gen_random_uuid(), gen_random_uuid(), pg_temp.cs('CS1'), pg_temp.i('s_trial'), true, pg_temp.i('o1'));
insert into app.sales_order (id, code, branch_id, opportunity_id, parent_id, status_code, priced_on, approved_at, created_at)
values (pg_temp.i('dh'), 'DHE746', pg_temp.cs('CS1'), pg_temp.i('o1'), pg_temp.i('p_opp'), 'DA_DUYET', current_date, now(), now() - interval '2 days');
insert into app.sales_order_line (order_id, branch_id, line_no, student_id, package_id, package_code, package_name, package_type_code, delivery_mode_code, unit_code, quantity, unit_price, gross_amount, line_total)
values (pg_temp.i('dh'), pg_temp.cs('CS1'), 1, pg_temp.i('s_order'), gen_random_uuid(), 'GOI746', 'Gói giả', 'X', 'X', 'GIO', 1, 0, 0, 0);
set local session_replication_role = origin;

create function pg_temp.nguon(p_kind text, p_key text) returns text language sql stable as $$
  select coalesce(r ->> 'origin_type', '-') || ':' || coalesce(r ->> 'origin_code', '-')
    from (select app.get_record_origin(p_kind, pg_temp.i(p_key)) as r) x $$;
grant execute on function pg_temp.nguon(text, text) to public;

select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
set local role authenticated;
select is(pg_temp.nguon('PARENT', 'p_opp'), 'CO_HOI:CHE746A', 'Phụ huynh sinh cùng giao dịch với cơ hội');
select is(pg_temp.nguon('PARENT', 'p_none'), '-:-', 'Có cơ hội nhưng tạo khác giao dịch: không đoán nguồn');
select is(pg_temp.nguon('PARENT', 'p_imp'), 'NHAP_DU_LIEU:-', 'Phụ huynh do nạp Cơ hội tạo');
select is(pg_temp.nguon('PARENT', 'p_old'), 'NHAP_DU_LIEU:-', 'Phụ huynh có mã cũ');
select is(pg_temp.nguon('STUDENT', 's_test'), 'PHIEU_TEST:PKE746', 'Học sinh sinh cùng phiếu kiểm tra');
select is(pg_temp.nguon('STUDENT', 's_trial'), 'HOC_THU:CHE746A', 'Học sinh sinh khi thêm học thử: trả mã cơ hội');
select is(pg_temp.nguon('STUDENT', 's_order'), 'DON_HANG:DHE746', 'Học sinh sinh lúc duyệt đơn (trùng approved_at)');
select is(pg_temp.nguon('STUDENT', 's_old'), 'NHAP_DU_LIEU:-', 'Học sinh có mã cũ');
select is(pg_temp.nguon('STUDENT', 's_none'), '-:-', 'Học sinh không khớp nguồn nào');
select is(app.get_record_origin('PARENT', pg_temp.i('p_opp')) ->> 'updated_by_name', 'Giả sales1', 'Trả tên người sửa cuối');
select is(app.get_record_origin('PARENT', pg_temp.i('p_none')) ->> 'updated_by_name', null, 'Không có người sửa thì để trống');
select is((select string_agg(k, ',' order by k) from jsonb_object_keys(app.get_record_origin('STUDENT', pg_temp.i('s_test'))) k),
          'created_at,origin_code,origin_type,updated_at,updated_by_name', 'Chỉ trả đúng 5 khoá, không email hay số điện thoại');
select is(pg_temp.err($$select app.get_record_origin('LEAD', pg_temp.i('p_opp'))$$), 'HMT_KHONG_TIM_THAY', 'Loại hồ sơ lạ');
select is(pg_temp.err($$select app.get_record_origin('PARENT', gen_random_uuid())$$), 'HMT_KHONG_TIM_THAY', 'Phụ huynh không tồn tại');
reset role;

-- Bị chặn: giáo viên không được xem hồ sơ phụ huynh, và không được xem em không thuộc lớp mình.
select pg_temp.claims(pg_temp.uid('gv1'), 'aal1');
set local role authenticated;
select is(pg_temp.err($$select app.get_record_origin('PARENT', pg_temp.i('p_opp'))$$), 'HMT_KHONG_CO_QUYEN', 'Giáo viên: không đọc nguồn hồ sơ phụ huynh');
select is(pg_temp.err($$select app.get_record_origin('STUDENT', pg_temp.i('s_test'))$$), 'HMT_KHONG_CO_QUYEN', 'Giáo viên: không đọc nguồn hồ sơ em ngoài lớp mình');
reset role;

set local role anon;
select is(pg_temp.err($$select app.get_record_origin('PARENT', gen_random_uuid())$$), '42501', 'Chưa đăng nhập không gọi được');
reset role;

select * from finish();
rollback;
