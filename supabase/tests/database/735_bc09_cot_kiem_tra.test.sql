-- BC-09 cột «Kiểm tra» tính ở giao diện = tổng giờ trừ bốn loại có cột (R-GV-14, anh chốt 30/11). Bài này khoá giả định của phép trừ:
-- danh mục SESSION_TYPE đúng bảy mã, và phần chênh của app.report_teaching_hours đúng bằng giờ ba loại buổi kiểm tra. Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

select set_eq(
  $$select code::text from app.catalog_item where catalog_code = 'SESSION_TYPE'$$,
  array['CHINH', 'CUNG_CO', 'HOC_BU', 'BO_TRO', 'KIEM_TRA', 'KT_GIUA_KY', 'KT_CUOI_KY'],
  'BC-09: SESSION_TYPE đúng bảy mã; thêm mã mới thì phải xem lại cột «Kiểm tra» ở màn BC-09');

create function pg_temp.claims(p_user uuid, p_aal text) returns void language plpgsql security definer as $$
declare v_result jsonb;
begin
  v_result := app.custom_access_token_hook(jsonb_build_object('user_id', p_user,
                'claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', p_aal)));
  perform set_config('request.jwt.claims', (v_result -> 'claims')::text, true);
end $$;
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$ begin execute p_sql; end $$;
create function pg_temp.uid(p_key text) returns uuid language plpgsql stable as $$ begin return (select id from pg_temp.u where key = p_key); end $$;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('gv1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p735.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả735 ' || u.key, u.key || '@p735.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select u.id, case u.key when 'admin' then 'ADMIN' else 'TEACHER' end from u;
grant execute on all functions in schema pg_temp to public;

select pg_temp.sudo($$insert into app.class (code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, start_date, total_sessions)
  select 'LOP735', b.id, '2627', 'TOAN', 'K09', 'CB', 'A', (now() at time zone 'Asia/Ho_Chi_Minh')::date, 10 from app.branch b where b.code = 'CS1'$$);
-- Mỗi buổi 1,5 giờ: một buổi Chính, ba buổi kiểm tra (mỗi mã một buổi), một buổi kiểm tra đã huỷ (không tính).
-- (808: tránh trùng giờ giáo viên) các buổi cùng ngày xếp cách nhau 2 giờ từ 08:00, mỗi buổi vẫn 1,5 giờ.
select pg_temp.sudo($$insert into app.class_session (class_id, branch_id, session_no, session_date, start_time, end_time, teacher_id, status_code, type_code)
  select c.id, c.branch_id, v.no, date_trunc('month', (now() at time zone 'Asia/Ho_Chi_Minh')::date)::date,
         time '08:00' + (v.no - 1) * interval '2 hours', time '09:30' + (v.no - 1) * interval '2 hours', pg_temp.uid('gv1'), v.st, v.ty
    from (values (1, 'DONE', 'CHINH'), (2, 'DONE', 'KIEM_TRA'), (3, 'DONE', 'KT_GIUA_KY'), (4, 'DONE', 'KT_CUOI_KY'),
                 (5, 'HUY_CO_PHI', 'KIEM_TRA')) v (no, st, ty)
    join app.class c on c.code = 'LOP735'$$);

select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
create temp table r as
  select x as j from jsonb_array_elements(app.report_teaching_hours(null, null, 1000, 0) -> 'rows') x where x ->> 'name' = 'Giả735 gv1';
select is((select (j ->> 'hours')::numeric from r), 6.0, 'BC-09: tổng gồm cả ba loại buổi kiểm tra; buổi huỷ không tính');
select is((select (j ->> 'hours')::numeric - (j -> 'by_type' ->> 'CHINH')::numeric - (j -> 'by_type' ->> 'CUNG_CO')::numeric
                    - (j -> 'by_type' ->> 'HOC_BU')::numeric - (j -> 'by_type' ->> 'BO_TRO')::numeric from r),
  4.5, 'BC-09: tổng trừ bốn loại có cột = giờ ba loại buổi kiểm tra');
reset role;
select * from finish();
rollback;
