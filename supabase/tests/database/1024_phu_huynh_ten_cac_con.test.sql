-- Migration 1024: danh sách Phụ huynh (KH-01) trả tên các con và tìm được phụ huynh theo tên con; số đếm Group By khớp. Dữ liệu giả.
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

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('cskh1');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@t1024.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@t1024.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select id, 'CSKH' from u;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
-- Mã phụ huynh trả về, chỉ lấy phụ huynh giả của bài (không trùng dữ liệu mẫu).
create function pg_temp.codes(p_search text) returns jsonb language sql as $$
  select coalesce(jsonb_agg(r ->> 'code' order by r ->> 'code'), '[]'::jsonb)
    from jsonb_array_elements(app.list_parents(jsonb_build_object('search', p_search), 'code_asc', 100) -> 'rows') r
   where r ->> 'code' like 'PHT1024%' $$;
create function pg_temp.total(p_search text) returns int language sql as $$
  select (app.list_parents(jsonb_build_object('search', p_search)) ->> 'total')::int $$;
create function pg_temp.group_total(p_search text) returns int language sql as $$
  select (app.parent_group_counts(jsonb_build_object('search', p_search), array['status']) ->> 'total')::int $$;
grant execute on all functions in schema pg_temp to public;

-- Hai phụ huynh cùng tên «Ms Thử» (như dữ liệu thật «Ms Hương»), mỗi người một con; con thứ hai của A đã gộp (không còn dùng).
--   Trường học của em B có chữ «Toán» để thử tìm không khớp trường. Số, tên đều giả.
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) values
  ('PHT1024A', 'Ms Thử 1024', '0900102401', pg_temp.cs('CS1')),
  ('PHT1024B', 'Ms Thử 1024', '0900102402', pg_temp.cs('CS1'))$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id, school) values
  ('HST1024A1', (select id from app.parent where code = 'PHT1024A'), 'Nguyễn Hoà Bình Mười Bốn', 2014, pg_temp.cs('CS1'), null),
  ('HST1024A2', (select id from app.parent where code = 'PHT1024A'), 'Nguyễn Đã Gộp Mười Bốn', 2015, pg_temp.cs('CS1'), null),
  ('HST1024B1', (select id from app.parent where code = 'PHT1024B'), 'Trần Minh Khôi Mười Bốn', 2013, pg_temp.cs('CS1'), 'THCS Toán Mười Bốn Hai Tư')$$);
select pg_temp.sudo($$update app.student set record_status = 'DA_GOP',
  merged_into_id = (select id from app.student where code = 'HST1024A1') where code = 'HST1024A2'$$);

set local role authenticated;
select pg_temp.claims((select id from u), 'aal1');

-- Luật (1): cột «Các con».
select is(
  (select r -> 'children_names' from jsonb_array_elements(app.list_parents(jsonb_build_object('search', '0900102401')) -> 'rows') r
    where r ->> 'code' = 'PHT1024A'),
  '["Nguyễn Hoà Bình Mười Bốn"]'::jsonb,
  'Đúng: dòng phụ huynh trả tên các con đang dùng hồ sơ (bỏ con đã gộp)');
select is(
  (select r -> 'children_names' from jsonb_array_elements(app.list_parents(jsonb_build_object('search', 'Ms Thử 1024'), 'code_asc', 100) -> 'rows') r
    where r ->> 'code' = 'PHT1024B'),
  '["Trần Minh Khôi Mười Bốn"]'::jsonb,
  'Đúng: hai phụ huynh trùng tên phân biệt được bằng tên con');

-- Luật (2): tìm theo tên con.
select is(pg_temp.codes('Hoà Bình Mười Bốn'), '["PHT1024A"]'::jsonb, 'Đúng: gõ tên con ra đúng phụ huynh của em');
select is(pg_temp.codes('hoa binh muoi bon'), '["PHT1024A"]'::jsonb, 'Đúng: gõ tên con không dấu vẫn ra');
select is(pg_temp.codes('Khôi Mười Bốn'), '["PHT1024B"]'::jsonb, 'Đúng: con của phụ huynh B ra phụ huynh B');
select is(pg_temp.codes('Đã Gộp Mười Bốn'), '[]'::jsonb, 'Bị chặn: tên con đã gộp (không còn dùng) không ra phụ huynh');
select is(pg_temp.codes('Toán Mười Bốn Hai Tư'), '[]'::jsonb, 'Bị chặn: chữ chỉ khớp trường học của con thì không ra phụ huynh');
select is(pg_temp.codes('0900 1024 01'), '["PHT1024A"]'::jsonb, 'Như cũ (mig 1018): gõ SĐT có dấu cách vẫn ra');
select is(pg_temp.group_total('Hoà Bình Mười Bốn'), pg_temp.total('Hoà Bình Mười Bốn'), 'Group By: tổng đếm nhóm = tổng danh sách khi tìm theo tên con');
select is(pg_temp.group_total('Hoà Bình Mười Bốn'), 1, 'Group By: tìm theo tên con đếm đúng 1 phụ huynh');

-- Quyền không đổi: giáo viên không gọi được danh sách phụ huynh.
reset role;
insert into u (key) values ('gv1');
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', 'gv1@t1024.hoamatoan.invalid' from u where key = 'gv1';
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select id, 'Giả gv1', 'gv1@t1024.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u where key = 'gv1';
insert into app.user_role (user_id, role_code) select id, 'TEACHER' from u where key = 'gv1';
set local role authenticated;
select pg_temp.claims((select id from u where key = 'gv1'), 'aal1');
select throws_ok($$select app.list_parents(jsonb_build_object('search', 'Hoà Bình Mười Bốn'))$$, 'P0001', 'Bạn không có quyền xem phụ huynh.',
  'Bị chặn: giáo viên không tìm phụ huynh theo tên con được');

select * from finish();
rollback;
