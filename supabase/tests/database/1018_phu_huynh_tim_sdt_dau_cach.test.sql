-- Migration 1018: danh sách Phụ huynh (KH-01) tìm được bằng SĐT gõ có dấu cách, chấm, gạch; số đếm Group By khớp danh sách. Dữ liệu giả.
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
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@t1018.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@t1018.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select id, 'CSKH' from u;
create function pg_temp.cs(p_code text) returns uuid language sql stable security definer as $$ select id from app.branch where code = p_code $$;
-- Mã phụ huynh trả về, chỉ lấy phụ huynh giả của bài (không trùng dữ liệu mẫu).
create function pg_temp.codes(p_search text) returns jsonb language sql as $$
  select coalesce(jsonb_agg(r ->> 'code' order by r ->> 'code'), '[]'::jsonb)
    from jsonb_array_elements(app.list_parents(jsonb_build_object('search', p_search), 'code_asc', 100) -> 'rows') r
   where r ->> 'code' like 'PHT1018%' $$;
create function pg_temp.total(p_search text) returns int language sql as $$
  select (app.list_parents(jsonb_build_object('search', p_search)) ->> 'total')::int $$;
create function pg_temp.group_total(p_search text) returns int language sql as $$
  select (app.parent_group_counts(jsonb_build_object('search', p_search), array['status']) ->> 'total')::int $$;
grant execute on all functions in schema pg_temp to public;

-- Phụ huynh A: SĐT 1 0900101801, SĐT 2 0900101802. Phụ huynh B: SĐT 0900101803. Số giả, đặt riêng cho bài.
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, phone_2, branch_id) values
  ('PHT1018A', 'Phụ huynh giả 1018 A', '0900101801', '0900101802', pg_temp.cs('CS1')),
  ('PHT1018B', 'Phụ huynh giả 1018 B', '0900101803', null, pg_temp.cs('CS1'))$$);

set local role authenticated;
select pg_temp.claims((select id from u), 'aal1');

select is(pg_temp.codes('0900101801'), '["PHT1018A"]'::jsonb, 'Như cũ: gõ SĐT liền ra phụ huynh');
select is(pg_temp.codes('0900 1018 01'), '["PHT1018A"]'::jsonb, 'Đúng: gõ SĐT 1 có dấu cách ra phụ huynh');
select is(pg_temp.codes('0900.1018.02'), '["PHT1018A"]'::jsonb, 'Đúng: gõ SĐT 2 có dấu chấm ra phụ huynh');
select is(pg_temp.codes('0900-1018-03'), '["PHT1018B"]'::jsonb, 'Đúng: gõ có dấu gạch ra đúng phụ huynh B');
select is(pg_temp.codes(' (0900) 1018 03 '), '["PHT1018B"]'::jsonb, 'Đúng: ngoặc và dấu cách hai đầu vẫn ra');
select is(pg_temp.codes('0900 1018 0'), '["PHT1018A", "PHT1018B"]'::jsonb, 'Đúng: gõ dở có dấu cách khớp như gõ liền');
select is(pg_temp.codes('giả 1018 A'), '["PHT1018A"]'::jsonb, 'Như cũ: chữ tìm có chữ cái tìm theo tên, không tách chữ số');
select is(pg_temp.codes('0900 1018 09'), '[]'::jsonb, 'Bị chặn: SĐT không có thì không ra ai');
select is(pg_temp.group_total('0900 1018 01'), pg_temp.total('0900 1018 01'), 'Group By: tổng đếm nhóm = tổng danh sách khi gõ SĐT có dấu cách');
select is(pg_temp.group_total('0900 1018 01'), 1, 'Group By: gõ SĐT có dấu cách đếm đúng 1 phụ huynh');

select * from finish();
rollback;
