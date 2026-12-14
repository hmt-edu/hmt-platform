-- Migration 879 (thẻ C-1512-MAT-KHAU-MAC-DINH bước 1): khoá default_password chỉ Admin đọc, nhật ký che giá trị, hạn mật khẩu tạm ở hook và login_precheck. Dữ liệu giả.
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
create function pg_temp.hook_err(p_user uuid) returns text language sql security definer as $$
  select app.custom_access_token_hook(jsonb_build_object('user_id', p_user, 'claims', '{}'::jsonb)) -> 'error' ->> 'message' $$;
create function pg_temp.precheck(p_login text) returns text language sql security definer as $$ select app.login_precheck(p_login) $$;
create function pg_temp.audit_text() returns text language sql security definer as $$
  select coalesce(string_agg(l.changes::text, ' '), '') from app.audit_log l join app.audited_table t on t.id = l.table_id
   where t.table_name = 'app.setting_def' $$;
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sales'), ('gv'), ('tmp');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from pg_temp.u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@m879.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@m879.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), u.key = 'tmp' from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('sales', 'SALES'), ('gv', 'TEACHER'), ('tmp', 'SALES')) v (key, role) on v.key = u.key;

-- ================= Khai báo =================
select is((select value from app.setting_def where key = 'default_password'), '__CHUA_DAT__', 'Mật khẩu mặc định: migration chỉ để chuỗi giữ chỗ, không có mật khẩu thật');
select is((select value from app.setting_def where key = 'temp_password_valid_days'), '7', 'Hạn mật khẩu tạm mặc định 7 ngày');

-- ================= Admin ghi; luật độ mạnh =================
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is(pg_temp.err($$select app.set_setting('default_password', 'ngan1')$$), 'HMT_MAT_KHAU_YEU', 'Luật độ mạnh: ngắn hơn mức tối thiểu bị chặn');
select is(pg_temp.err($$select app.set_setting('default_password', 'chuchuchuchu')$$), 'HMT_MAT_KHAU_YEU', 'Luật độ mạnh: thiếu chữ số bị chặn');
select is(pg_temp.err($$select app.set_setting('default_password', 'Hmt@Giaplap2026')$$), null, 'Admin đặt được mật khẩu mặc định đúng luật');
select is(pg_temp.err($$select app.set_setting('default_password', 'Hmt@Giaplap2027')$$), null, 'Admin đổi được lần hai');

-- ================= Chỉ Admin đọc =================
select is(app.get_setting('default_password'), 'Hmt@Giaplap2027', 'Admin đọc được qua get_setting');
select is((select count(*)::int from app.setting_def where key = 'default_password'), 1, 'Admin đọc được dòng trong bảng');
select pg_temp.claims(pg_temp.uid('sales'), 'aal1');
select is(pg_temp.err($$select app.get_setting('default_password')$$), 'HMT_KHONG_CO_QUYEN', 'Sale KHÔNG đọc được mật khẩu mặc định qua get_setting');
select is((select count(*)::int from app.setting_def where key = 'default_password'), 0, 'Sale KHÔNG thấy dòng mật khẩu mặc định trong bảng');
select ok((select count(*) from app.setting_def where key = 'password_min_length') = 1, 'Sale vẫn đọc tham số khác như cũ');
select pg_temp.claims(pg_temp.uid('gv'), 'aal1');
select is((select count(*)::int from app.setting_def where key = 'default_password'), 0, 'Giáo viên KHÔNG thấy dòng mật khẩu mặc định');
select is(pg_temp.err($$select app.get_setting('default_password')$$), 'HMT_KHONG_CO_QUYEN', 'Giáo viên KHÔNG đọc được qua get_setting');
reset role;
select set_config('request.jwt.claims', '', true);
select is(app.get_setting('default_password'), 'Hmt@Giaplap2027', 'Máy chủ (không có phiên) đọc được để cấp tài khoản');

-- ================= Nhật ký không chứa giá trị =================
select is(position('Giaplap' in pg_temp.audit_text()), 0, 'Nhật ký KHÔNG chứa mật khẩu mặc định (cũ lẫn mới)');
select ok(pg_temp.audit_text() like '%đã đổi%', 'Nhật ký ghi «đã đổi»');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
select is(jsonb_path_query_array(app.list_setting_history('default_password'), '$.rows[*].new_value'), '["đã đổi", "đã đổi"]'::jsonb, 'Lịch sử QT-09 chỉ hiện «đã đổi» cho hai lần sửa');
reset role;

-- ================= Hạn mật khẩu tạm =================
select pg_temp.sudo($$insert into app.user_temp_password (user_id, password_hash, created_at) values (pg_temp.uid('tmp'), 'x', now() - interval '3 days')$$);
select is(pg_temp.hook_err(pg_temp.uid('tmp')), null, 'Mật khẩu tạm mới 3 ngày: hook vẫn cấp token');
select is(pg_temp.precheck('tmp@m879.hoamatoan.invalid'), 'OK', 'Mật khẩu tạm mới 3 ngày: precheck OK');
select pg_temp.sudo($$update app.user_temp_password set created_at = now() - interval '8 days' where user_id = pg_temp.uid('tmp')$$);
select ok(pg_temp.hook_err(pg_temp.uid('tmp')) like '%hết hạn%', 'Quá 7 ngày: hook từ chối cấp token (chặn cả đường gọi thẳng Supabase Auth)');
select is(pg_temp.precheck('tmp@m879.hoamatoan.invalid'), 'HET_HAN_MAT_KHAU_TAM', 'Quá 7 ngày: precheck báo HET_HAN_MAT_KHAU_TAM');
select pg_temp.sudo($$select app.set_setting('temp_password_valid_days', '10')$$);
select is(pg_temp.hook_err(pg_temp.uid('tmp')), null, 'Hạn lấy từ tham số: nới lên 10 ngày thì 8 ngày còn dùng được');
select pg_temp.sudo($$select app.set_setting('temp_password_valid_days', '7')$$);
select pg_temp.sudo($$delete from app.user_temp_password where user_id = pg_temp.uid('tmp')$$);
select is(pg_temp.hook_err(pg_temp.uid('tmp')), null, 'Đã đổi mật khẩu (dòng tạm xoá): không còn hạn');
select pg_temp.sudo($$insert into app.user_temp_password (user_id, password_hash, created_at) values (pg_temp.uid('sales'), 'x', now() - interval '30 days')$$);
select is(pg_temp.hook_err(pg_temp.uid('sales')), null, 'Tài khoản không bắt đổi mật khẩu: không áp hạn dù dòng tạm cũ');

select * from finish();
rollback;
