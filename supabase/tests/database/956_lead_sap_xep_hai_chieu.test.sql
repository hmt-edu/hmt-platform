-- Migration 956 (Soi UX 22/12, lô TS-L4 dòng 5): danh sách Lead sắp được hai chiều và theo Mã, Stage. Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create function pg_temp.err(p_sql text) returns text language plpgsql as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return 'KHONG_LOI';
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
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('sales1');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@ht956.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@ht956.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select id, 'SALES' from u;

select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
set local role authenticated;
-- Ba lead giả cùng cụm tên để lọc riêng; tạo theo thứ tự B, A, C nên mã tăng theo B < A < C.
select app.create_lead(jsonb_build_object('parent_name', 'Giả956 B', 'parent_phone', '0909560002', 'student_name', 'Em Giả',
  'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM'));
select app.create_lead(jsonb_build_object('parent_name', 'Giả956 A', 'parent_phone', '0909560001', 'student_name', 'Em Giả',
  'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM'));
select app.create_lead(jsonb_build_object('parent_name', 'Giả956 C', 'parent_phone', '0909560003', 'student_name', 'Em Giả',
  'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS', 'channel_code', 'FACEBOOK_ADS_LEAD_FORM'));
-- Cùng giao dịch thì cùng giờ tạo: đặt giờ tạo riêng (B cũ nhất, C mới nhất) để thứ tự phụ «mới nhất trước» xác định.
select pg_temp.sudo($$update app.lead set created_at = now() - interval '3 hours' where parent_name = 'Giả956 B'$$);
select pg_temp.sudo($$update app.lead set created_at = now() - interval '2 hours' where parent_name = 'Giả956 A'$$);
select pg_temp.sudo($$update app.lead set created_at = now() - interval '1 hour' where parent_name = 'Giả956 C'$$);
-- Lead A lên C4 để thứ tự theo Stage khác thứ tự theo tên.
select app.change_lead_stage((select id from app.lead where parent_name = 'Giả956 A'), 'C4', 'C4A');

create function pg_temp.names(p_sort text) returns text language sql as $$
  select string_agg(r ->> 'parent_name', ',' order by o)
    from jsonb_array_elements(app.list_leads('{"q": "Giả956"}', p_sort) -> 'rows') with ordinality as x(r, o)
$$;
grant execute on all functions in schema pg_temp to public;

-- Luật cũ giữ nghĩa.
select is(pg_temp.names('name_asc'), 'Giả956 A,Giả956 B,Giả956 C', 'Tên tăng dần như cũ');
select is(pg_temp.names('created_desc'), 'Giả956 C,Giả956 A,Giả956 B', 'Mặc định mới nhất trước như cũ');
-- Luật mới mig 956: có chiều giảm.
select is(pg_temp.names('name_desc'), 'Giả956 C,Giả956 B,Giả956 A', 'Đúng: tên giảm dần (trước đây bấm lần hai về thứ tự gốc)');
-- Luật mới mig 956: sắp theo Mã hai chiều.
select is(pg_temp.names('code_asc'), 'Giả956 B,Giả956 A,Giả956 C', 'Đúng: Mã tăng dần');
select is(pg_temp.names('code_desc'), 'Giả956 C,Giả956 A,Giả956 B', 'Đúng: Mã giảm dần');
-- Luật mới mig 956: sắp theo Stage hai chiều, cùng Stage thì mới nhất trước.
select is(pg_temp.names('stage_asc'), 'Giả956 C,Giả956 B,Giả956 A', 'Đúng: Stage tăng dần (C1 trước C4)');
select is(pg_temp.names('stage_desc'), 'Giả956 A,Giả956 C,Giả956 B', 'Đúng: Stage giảm dần (C4 trước C1)');
-- Chặn: giá trị lạ không làm lỗi, về mặc định.
select is(pg_temp.names('khong_co'), 'Giả956 C,Giả956 A,Giả956 B', 'Chặn: cách sắp lạ về mặc định mới nhất trước');
-- File xuất cùng cách sắp xếp với màn.
reset role;
select ok((select prosrc from pg_proc where oid = 'app.export_leads(jsonb, text)'::regprocedure) like '%code_desc%',
          'File xuất Lead nhận cùng cách sắp xếp mới');

select * from finish();
rollback;
