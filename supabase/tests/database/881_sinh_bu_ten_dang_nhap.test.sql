-- Migration 881 (thẻ C-1512-TEN-DANG-NHAP việc 1): sinh bù tên đăng nhập, sửa chống trùng. Dữ liệu giả.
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
create function pg_temp.backfill() returns integer language sql security definer as $$ select app.backfill_missing_usernames() $$;
create function pg_temp.suggest(p text) returns text language sql security definer as $$ select app.suggest_username(p) $$;
create function pg_temp.un(p_key text) returns text language sql stable security definer as $$
  select username from app.user_account where login_name = p_key || '@m881.hoamatoan.invalid' $$;
create temp table u (key text primary key, name text not null, id uuid not null default gen_random_uuid());
insert into u (key, name) values
  ('admin', 'Quản Trị Viên'), ('sales', 'Bán Hàng'),
  ('co', 'Nguyễn Văn Cố'),      -- đã có tên đăng nhập 'covn' khác: phải giữ nguyên
  ('an1', 'Nguyễn Văn An'), ('an2', 'Nguyễn Văn An'), -- trùng họ tên trong cùng lượt
  ('binh', 'Trần Thị Bình'),
  ('rac', '12345 ???'),                              -- không có chữ: bỏ qua
  ('mot', 'A'),                                       -- một chữ cái: tên sinh ra quá ngắn, bỏ qua
  ('stu', 'Em Học Sinh');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from pg_temp.u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@m881.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password, student_code, username)
select u.id, u.name, u.key || '@m881.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false,
       case u.key when 'stu' then 'HS000881' end,
       case u.key when 'co' then 'giunguyen' when 'admin' then 'quantri881' when 'sales' then 'banhang881' end
  from u;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('sales', 'SALES'), ('co', 'SALES'), ('an1', 'SALES'), ('an2', 'SALES'), ('binh', 'SALES'),
  ('rac', 'SALES'), ('mot', 'SALES'), ('stu', 'STUDENT')) v (key, role) on v.key = u.key;
-- Một tên đã có sẵn: 'annv' thuộc người khác, nên Nguyễn Văn An phải ra annv1, annv2.
insert into auth.users (id, aud, role, email) values ('00000000-0000-0000-0000-000000000881', 'authenticated', 'authenticated', 'cu@m881.hoamatoan.invalid');
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password, username)
values ('00000000-0000-0000-0000-000000000881', 'Người Cũ', 'cu@m881.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false, 'annv');

-- ================= Sửa chống trùng của suggest_username =================
select is(pg_temp.suggest('Nguyễn Văn An'), 'annv1', 'Gợi ý tránh trùng với tên đăng nhập (username) đã có: annv đã dùng nên ra annv1');
select is(pg_temp.suggest('Trần Thị Bình'), 'binhtt', 'Gợi ý theo R-V2-08: tên + chữ đầu họ và tên đệm, không dấu');
select is(pg_temp.err($$select pg_temp.suggest('12345')$$), 'HMT_THIEU_TEN', 'Họ tên không có chữ: lỗi rõ');

-- ================= Sinh bù =================
select is(pg_temp.backfill(), 3, 'Sinh bù cho đúng 3 tài khoản (hai Nguyễn Văn An và Trần Thị Bình)');
select ok(pg_temp.un('an1') in ('annv1', 'annv2') and pg_temp.un('an2') in ('annv1', 'annv2') and pg_temp.un('an1') <> pg_temp.un('an2'),
          'Hai người trùng họ tên trong cùng lượt ra hai tên khác nhau (annv1, annv2), không trùng annv đã có');
select is(pg_temp.un('binh'), 'binhtt', 'Trần Thị Bình sinh bù đúng quy tắc');
select is(pg_temp.un('co'), 'giunguyen', 'Tài khoản đã có tên đăng nhập: giữ nguyên');
select is(pg_temp.un('admin'), 'quantri881', 'Tài khoản đã có tên (Admin): giữ nguyên');
select is(pg_temp.un('rac'), null, 'Họ tên không có chữ: bỏ qua, không sinh tên rác');
select is(pg_temp.un('mot'), null, 'Tên quá ngắn: bỏ qua');
select is(pg_temp.un('stu'), null, 'Tài khoản học sinh: không đụng (đăng nhập bằng mã HS)');
select is(pg_temp.backfill(), 0, 'Chạy lại: không sinh thêm, không đổi tên đã có');
select is((select count(*)::int from (select lower(username) from app.user_account where username is not null group by 1 having count(*) > 1) d), 0,
          'Không có hai tài khoản trùng tên đăng nhập');

-- ================= Danh sách còn trống cho Admin =================
set local role authenticated;
select pg_temp.claims(pg_temp.uid('sales'), 'aal1');
select is(pg_temp.err($$select app.list_accounts_missing_username()$$), 'HMT_KHONG_CO_QUYEN', 'Sale KHÔNG xem được danh sách tài khoản thiếu tên đăng nhập');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is((select jsonb_array_length(app.list_accounts_missing_username())), 2, 'Admin thấy 2 tài khoản còn trống (họ tên không có chữ, tên quá ngắn)');
select ok(not (app.list_accounts_missing_username()::text ~ '@'), 'Danh sách không chứa email');
select is(pg_temp.err($$select app.admin_set_username(pg_temp.uid('rac'), 'tay.rac')$$), null, 'Admin đặt tay tên cho tài khoản còn trống');
select is(pg_temp.err($$select app.admin_set_username(pg_temp.uid('binh'), 'doi.ten')$$), 'HMT_TEN_DANG_NHAP_KHONG_DOI', 'Đã có tên thì không đặt lại (R-V2-08)');

select * from finish();
rollback;
