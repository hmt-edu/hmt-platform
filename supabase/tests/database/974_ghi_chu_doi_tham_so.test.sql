-- Mig 974 (QT-L3): đổi tham số có ghi chú lý do, lịch sử trả kèm ghi chú. Dữ liệu giả.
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
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('cskh');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@qt974.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả974 ' || u.key, u.key || '@qt974.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select u.id, v.r from u join (values ('admin', 'ADMIN'), ('cskh', 'CSKH')) v (k, r) on v.k = u.key;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
create function pg_temp.cs1() returns uuid language sql stable security definer as $$ select id from app.branch where code = 'CS1' $$;
grant execute on all functions in schema pg_temp to public;

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is(pg_temp.err($$select app.set_setting('quotation_validity_days', '21', null, '  Theo chính sách tháng 12  ')$$), null,
          'Đúng: đổi giá trị chung kèm ghi chú');
select is((app.list_setting_history('quotation_validity_days') -> 'rows' -> 0 ->> 'note'), 'Theo chính sách tháng 12',
          'Lịch sử trả ghi chú của lần đổi (đã bỏ khoảng trắng hai đầu)');
select is(pg_temp.err(format($$select app.set_setting('quotation_validity_days', '14', %L, 'CS1 thử ngắn hơn')$$, pg_temp.cs1())), null,
          'Đúng: ghi đè cơ sở kèm ghi chú');
select is((app.list_setting_history('quotation_validity_days') -> 'rows' -> 0 ->> 'note'), 'CS1 thử ngắn hơn', 'Ghi chú của ghi đè cơ sở');
select is(pg_temp.err(format($$select app.clear_setting_override('quotation_validity_days', %L, 'Bỏ thử')$$, pg_temp.cs1())), null,
          'Đúng: bỏ ghi đè kèm ghi chú');
select is((app.list_setting_history('quotation_validity_days') -> 'rows' -> 0 ->> 'note'), 'Bỏ thử', 'Ghi chú của lần bỏ ghi đè');
select is(pg_temp.err($$select app.set_setting('quotation_validity_days', '20')$$), null, 'Đúng: không ghi chú vẫn lưu được (không bắt buộc)');
select is((app.list_setting_history('quotation_validity_days') -> 'rows' -> 0 ->> 'note'), null, 'Lần đổi không ghi chú: note rỗng');
select is(pg_temp.err($$select app.set_setting('quotation_validity_days', '19', null, repeat('a', 501))$$), 'HMT_GHI_CHU_QUA_DAI', -- allow-number: quá giới hạn
          'Chặn: ghi chú quá dài');
select is(pg_temp.err($$select count(*) from app.setting_change_note$$), '42501', 'Chặn: không đọc thẳng bảng ghi chú');
select pg_temp.claims(pg_temp.uid('cskh'), 'aal1');
select is(pg_temp.err($$select app.set_setting('quotation_validity_days', '18', null, 'Không được')$$), 'HMT_KHONG_CO_QUYEN',
          'Chặn: người không phải Admin không đổi được tham số');
reset role;
select ok(not has_function_privilege('authenticated', 'app.add_setting_note(text, uuid, text)', 'execute'), 'Chặn: không gọi thẳng hàm ghi chú');

select * from finish();
rollback;
