-- Migration 996 (soi UX Khách hàng 22/12 dòng 3, KH-01): danh sách Phụ huynh lọc Còn nợ, Thu thừa, Lần liên hệ cuối; Group By đếm khớp. Dữ liệu giả.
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
create function pg_temp.sudo(p_sql text) returns void language plpgsql security definer as $$ begin execute p_sql; end $$;
create function pg_temp.codes(p_filters jsonb) returns jsonb language sql as $$
  select coalesce(jsonb_agg(r ->> 'code' order by r ->> 'code'), '[]'::jsonb) from jsonb_array_elements(app.list_parents(p_filters) -> 'rows') r $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('cskh');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p996.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p996.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select id, 'CSKH' from u;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on function pg_temp.uid(text) to public;

-- Ba phụ huynh giả ở CS1: A nợ 2.000.000, liên hệ hôm nay trên hồ sơ phụ huynh; B thu thừa 300.000, chưa liên hệ lần nào;
-- C số dư 0, chỉ có lần liên hệ hôm nay trên hồ sơ con.
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id) select v.c, v.n, v.p, (select id from app.branch where code = 'CS1')
  from (values ('P996A', 'Phụ huynh nợ 996', '0900996001'), ('P996B', 'Phụ huynh thừa 996', '0900996002'), ('P996C', 'Phụ huynh không số dư 996', '0900996003')) v (c, n, p)$$);
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id)
  select 'H996C', p.id, 'Em giả 996', 2013, p.branch_id from app.parent p where p.code = 'P996C'$$);
select pg_temp.sudo($$insert into app.customer_balance_entry (parent_id, branch_id, entry_type, amount, entry_date, source_ref)
  select p.id, p.branch_id, v.t, v.a, current_date, 'TEST-996' from app.parent p
    join (values ('P996A', 'DAU_KY_CONG_NO', -2000000), ('P996B', 'DAU_KY_THU_THUA', 300000)) v (c, t, a) on v.c = p.code$$);
select pg_temp.sudo($$insert into app.note (entity_type, entity_id, body, contact_channel_code, contact_result_code)
  select 'PARENT', id, 'Gọi giả 996', 'GOI_DIEN', 'NGHE_MAY' from app.parent where code = 'P996A'
  union all
  select 'STUDENT', id, 'Gọi giả 996', 'GOI_DIEN', 'NGHE_MAY' from app.student where code = 'H996C'$$);
-- Một lần liên hệ đã huỷ không tính.
select pg_temp.sudo($$insert into app.note (entity_type, entity_id, body, contact_channel_code, contact_result_code, is_cancelled)
  select 'PARENT', id, 'Gọi giả huỷ 996', 'GOI_DIEN', 'NGHE_MAY', true from app.parent where code = 'P996B'$$);

select pg_temp.claims(pg_temp.uid('cskh'), 'aal1');
select is(pg_temp.codes('{"search": "996"}'), '["P996A", "P996B", "P996C"]'::jsonb, 'KH-01 (996): không lọc thì ra đủ ba phụ huynh');
select is(pg_temp.codes('{"search": "996", "balance_sign": "NO"}'), '["P996A"]'::jsonb, 'KH-01 (996): lọc Còn nợ chỉ ra phụ huynh số dư âm');
select is(pg_temp.codes('{"search": "996", "balance_sign": "THUA"}'), '["P996B"]'::jsonb, 'KH-01 (996): lọc Thu thừa chỉ ra phụ huynh số dư dương');
select is(pg_temp.codes(jsonb_build_object('search', '996', 'last_contact_before', (now() at time zone 'Asia/Ho_Chi_Minh')::date)), '["P996B"]'::jsonb,
  'KH-01 (996): liên hệ cuối trước hôm nay = chưa liên hệ từ hôm nay (tính cả liên hệ trên hồ sơ con; bỏ lần đã huỷ)');
select is(pg_temp.codes(jsonb_build_object('search', '996', 'last_contact_before', (now() at time zone 'Asia/Ho_Chi_Minh')::date + 1)), '["P996A", "P996B", "P996C"]'::jsonb,
  'KH-01 (996): liên hệ cuối trước ngày mai ra cả ba');
select is((app.parent_group_counts('{"search": "996", "balance_sign": "NO"}', array['branch']) ->> 'total')::int, 1,
  'KH-01 (996): Group By đếm theo cùng bộ lọc Còn nợ');
select is((app.parent_group_counts(jsonb_build_object('search', '996', 'last_contact_before', (now() at time zone 'Asia/Ho_Chi_Minh')::date), array['status']) ->> 'total')::int, 1,
  'KH-01 (996): Group By đếm theo cùng bộ lọc Lần liên hệ cuối');

-- Chặn: không xem được Phiếu thu thì không lọc theo số dư (dữ liệu tiền); lọc liên hệ vẫn được.
select pg_temp.sudo($$update app.permission set is_active = false where role_code = 'CSKH' and module_code = 'RECEIPT' and action_code = 'XEM'$$);
select pg_temp.claims(pg_temp.uid('cskh'), 'aal1');
select is(pg_temp.err($$select app.list_parents('{"balance_sign": "NO"}')$$), 'HMT_KHONG_CO_QUYEN', 'KH-01 (996) chặn: không có quyền Phiếu thu thì không lọc Còn nợ');
select is(pg_temp.err($$select app.parent_group_counts('{"balance_sign": "THUA"}', array['branch'])$$), 'HMT_KHONG_CO_QUYEN', 'KH-01 (996) chặn: Group By cũng chặn lọc số dư');
select is(pg_temp.err($$select app.list_parents(jsonb_build_object('last_contact_before', current_date))$$), null, 'KH-01 (996): lọc Lần liên hệ cuối không cần quyền tiền');
-- Gọi bằng vai authenticated (bài chạy bằng chủ sở hữu thì không thấy quyền bị thu).
set local role authenticated;
select is(pg_temp.err($$select app.parent_extra_match(gen_random_uuid(), null, null)$$), '42501', 'KH-01 (996) chặn: người dùng không gọi thẳng hàm điều kiện');
reset role;

select * from finish();
rollback;
