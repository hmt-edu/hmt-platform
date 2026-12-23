-- Migration 883 (15/12/2026): tên đăng nhập HS/PH theo số điện thoại. Hàm kiểm cấp trả số điện thoại, tên kế tiếp có hậu tố khi trùng,
-- tra mã cũ cho đăng nhập song song. Dữ liệu giả.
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
insert into u (key) values ('admin'), ('sales1');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language plpgsql stable as $$ begin return (select id from pg_temp.u where key = p_key); end $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@m883.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, student_code, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@m883.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), null, false from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('sales1', 'SALES')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

-- Cột phone của phụ huynh có ràng buộc 10 số nên số hỏng không thể có thật; hàm vẫn phòng thủ: bài gỡ ràng buộc trong giao dịch (hoàn tác khi kết thúc) để thử nhánh đó.
select pg_temp.sudo($$alter table app.parent drop constraint parent_phone_check$$);
-- Phụ huynh: số tốt (viết kiểu +84), số hỏng; ba em: hai em cùng số (anh chị em), một em phụ huynh số hỏng.
insert into app.parent (code, full_name, phone, branch_id) values
  ('PH883001', 'Phụ huynh Tám Một', '+84 968 088 598', (select id from app.branch where code = 'CS1')),
  ('PH883002', 'Phụ huynh Tám Hai', '12345', (select id from app.branch where code = 'CS1'));
insert into app.student (code, parent_id, full_name, birth_year, branch_id) select c.code, (select id from app.parent where code = c.pcode), c.name, 2012,
  (select id from app.branch where code = 'CS1') from (values ('HS883001', 'PH883001', 'Em Tám Một'), ('HS883002', 'PH883001', 'Em Tám Hai'), ('HS883003', 'PH883002', 'Em Tám Ba')) as c (code, pcode, name);
-- Mig 1053: chỉ cấp cho em có ghi danh đang hiệu lực.
insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code)
select 'GD' || s.code, s.id, s.parent_id, s.branch_id, 'TOAN' from app.student s where s.code like 'HS883%';

-- ===== Luật: chỉ Admin =====
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
set local role authenticated;
select is(pg_temp.err($$select app.next_external_login('HS', '0968088598', 'hocsinh.hoamatoan.edu.vn')$$), 'HMT_KHONG_CO_QUYEN', 'Luật chỉ Admin: Sale sinh tên đăng nhập bị chặn');
reset role;

select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
-- ===== Số điện thoại phụ huynh liên hệ chính =====
select is(app.admin_check_student_account('HS883001') ->> 'phone', '0968088598', 'Kiểm cấp HS: trả số điện thoại đã chuẩn hoá (+84 -> 0, bỏ khoảng trắng)');
select is(app.admin_check_parent_account('PH883001') ->> 'phone', '0968088598', 'Kiểm cấp PH: trả số điện thoại đã chuẩn hoá');
select is(pg_temp.err($$select app.admin_check_student_account('HS883003')$$), 'HMT_THIEU_SDT', 'Luật: phụ huynh liên hệ chính không có số hợp lệ -> HMT_THIEU_SDT (bỏ qua em, không bịa số)');
select is(pg_temp.err($$select app.admin_check_parent_account('PH883002')$$), 'HMT_THIEU_SDT', 'Luật: phụ huynh số hỏng -> HMT_THIEU_SDT');

-- ===== Tên đăng nhập kế tiếp, hậu tố khi trùng số =====
select is(app.next_external_login('HS', '0968088598', 'hocsinh.hoamatoan.edu.vn'), 'HS0968088598', 'Tên đầu tiên: HS + số điện thoại');
select is(app.next_external_login('ph', '+84968088598', 'phuhuynh.hoamatoan.edu.vn'), 'PH0968088598', 'Tiền tố viết thường, số +84: chuẩn hoá');
select is(pg_temp.err($$select app.next_external_login('GV', '0968088598', 'hocsinh.hoamatoan.edu.vn')$$), 'HMT_YEU_CAU_SAI', 'Luật: tiền tố khác HS/PH bị chặn');
select is(pg_temp.err($$select app.next_external_login('HS', '123', 'hocsinh.hoamatoan.edu.vn')$$), 'HMT_YEU_CAU_SAI', 'Luật: số điện thoại sai bị chặn');
reset role;
-- Em thứ nhất đã có tài khoản mang tên đăng nhập theo số (không sửa tên của tài khoản có sẵn: luật cấm đổi tên đăng nhập, nên thêm mới).
insert into u (key) values ('hs1');
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', 'hs0968088598@hocsinh.hoamatoan.edu.vn' from u where key = 'hs1';
select pg_temp.sudo($$insert into app.user_account (id, display_name, login_name, branch_id, student_code, must_change_password)
  values (pg_temp.uid('hs1'), 'Em Tám Một', 'hs0968088598@hocsinh.hoamatoan.edu.vn', (select id from app.branch where code = 'CS1'), 'HS883001', true)$$);
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
select is(app.next_external_login('HS', '0968088598', 'hocsinh.hoamatoan.edu.vn'), 'HS0968088598-2', 'Trùng số (em thứ hai cùng phụ huynh): thêm hậu tố -2, em không bị bỏ sót');
reset role;
insert into u (key) values ('hs2');
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', 'hs0968088598-2@hocsinh.hoamatoan.edu.vn' from u where key = 'hs2';
select pg_temp.sudo($$insert into app.user_account (id, display_name, login_name, branch_id, student_code, must_change_password)
  values (pg_temp.uid('hs2'), 'Em Tám Hai', 'hs0968088598-2@hocsinh.hoamatoan.edu.vn', (select id from app.branch where code = 'CS1'), 'HS883002', true)$$);
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
select is(app.next_external_login('HS', '0968088598', 'hocsinh.hoamatoan.edu.vn'), 'HS0968088598-3', 'Em thứ ba cùng số: hậu tố -3');
select is(app.next_external_login('PH', '0968088598', 'phuhuynh.hoamatoan.edu.vn'), 'PH0968088598', 'Phụ huynh cùng số không đụng tên học sinh (tiền tố, miền khác)');
reset role;

-- ===== Mã cũ chạy song song (chỉ service_role) =====
select is(app.resolve_external_login('hs883001'), 'hs0968088598@hocsinh.hoamatoan.edu.vn', 'Đăng nhập bằng mã cũ HS883001 ra tài khoản mang tên đăng nhập mới');
select is(app.resolve_external_login('HS000000'), null, 'Mã không có tài khoản: trả null (Edge dùng tên người nhập)');
select ok(not has_function_privilege('authenticated', 'app.resolve_external_login(text)', 'execute'), 'Người dùng KHÔNG gọi được hàm tra mã cũ');
select ok(has_function_privilege('service_role', 'app.resolve_external_login(text)', 'execute'), 'Edge login (service_role) gọi được');
select * from finish();
rollback;
