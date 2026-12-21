-- 11.3 (Q-60, migration 909): created_at của cơ hội NẠP = ngày gốc; bản ghi tạo tay không đổi; hàm sửa một lần chạy lại không đổi gì. Dữ liệu giả.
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
create function pg_temp.run_q60() returns jsonb language plpgsql security definer as $$ begin return app.q60_dua_created_at_ve_ngay_goc(); end $$;
create function pg_temp.st(p_res jsonb, p_row integer) returns text language sql as
  $$ select r ->> 'status' from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
create function pg_temp.msg(p_res jsonb, p_row integer) returns text language sql as
  $$ select r ->> 'message' from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
create function pg_temp.line(p_res jsonb, p_row integer, p_key text) returns text language sql as
  $$ select r ->> p_key from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
create function pg_temp.opp(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_cu', '09009090' || lpad(p_n::text, 2, '0'), 'ngay_tao', '2026-09-15', 'ho_ten_ph', 'Phụ huynh giả ' || p_n,
    'sdt_ph', '09009090' || lpad(p_n::text, 2, '0'), 'danh_sach_em', 'Em Một', 'nam_sinh', '2013', 'khoi', '7', 'nhu_cau', 'Học Toán',
    'nguon_goc', 'Marketing', 'nguon', 'Facebook Ads', 'medium', 'Facebook Ads: Inbox', 'co_so', 'CS5', 'nguoi_phu_trach', 'sale.cs5.n909',
    'tinh_trang_cu', 'Đã hẹn test', 'giai_doan', 'L2') || p_over $$;
create function pg_temp.pt(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_cu', 'PT815-' || p_n, 'sdt_ph', '09009090' || lpad(p_n::text, 2, '0'),
    'ngay_test', '2026-09-14', 'gio_test', '17:30', 'ho_ten_hs', 'Em Một', 'khoi', '7', 'diem', '7,5', 'trang_thai_phieu', 'Hoàn thành') || p_over $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale5'), ('sale5b'), ('gv5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap909.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password, legacy_ref)
select u.id, 'Giả ' || u.key, u.key || '@nap909.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false,
       case u.key when 'sale5' then 'sale.cs5.n909' end from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' when 'gv5' then 'TEACHER' else 'SALES' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
-- sale5b chỉ có tên đăng nhập hiện tại (không có mã cũ); gv5 có mã nhân viên cũ (mig 812).
select pg_temp.sudo($$update app.user_account set username = 'sale.moi.n909' where id = (select id from pg_temp.u where key = 'sale5b')$$);
select pg_temp.sudo($$update app.user_account set legacy_staff_code = 'GVCU-909' where id = (select id from pg_temp.u where key = 'gv5')$$);

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- ================= Q-60 =================
create temp table co (j jsonb);
grant all on co to public;
insert into co select app.import_records('CO_HOI', jsonb_build_array(pg_temp.opp(1), pg_temp.opp(2, '{"ngay_tao":"2026-08-03"}')), true, 'co.csv');
select is((select (j ->> 'imported') || '/' || (j ->> 'errors') from co), '2/0', 'Q-60: hai dòng nạp được');
select is((select (created_at at time zone 'Asia/Ho_Chi_Minh')::date from app.opportunity where legacy_ref = '0900909001'), '2026-09-15'::date,
          'Q-60: nạp mới, created_at của cơ hội = ngày gốc trong file (giờ Việt Nam)');
select is((select (created_at at time zone 'Asia/Ho_Chi_Minh')::date from app.opportunity where legacy_ref = '0900909002'), '2026-08-03'::date,
          'Q-60: dòng thứ hai ngày gốc khác, created_at theo đúng dòng đó');
select ok((select imported_at from app.opportunity where legacy_ref = '0900909001') > now() - interval '1 hour', -- allow-number: giờ nạp vừa ghi
          'Q-60: imported_at giữ giờ nạp thật');
select is((select legacy_created_at from app.opportunity where legacy_ref = '0900909001'), '2026-09-15'::date, 'Q-60: legacy_created_at vẫn giữ');
-- Cơ hội tạo tay: chèn trực tiếp (như người dùng tạo) thì created_at là lúc tạo, không có ngày gốc.
select pg_temp.sudo($$insert into app.opportunity (code, parent_id, branch_id, owner_id, source_type_code, source_code, channel_code)
  select 'CO-TAY-909', parent_id, branch_id, owner_id, source_type_code, source_code, channel_code from app.opportunity where legacy_ref = '0900909001'$$);
select ok((select created_at from app.opportunity where code = 'CO-TAY-909') > now() - interval '1 hour', 'Q-60: cơ hội tạo tay có created_at là lúc tạo'); -- allow-number: giờ vừa tạo
select ok((select imported_at is null and legacy_ref is null from app.opportunity where code = 'CO-TAY-909'), 'Q-60: cơ hội tạo tay không có dấu nạp');
-- Dựng lại tình trạng cũ (nạp trước mig 909): created_at = giờ nạp, imported_at trống.
select pg_temp.sudo($$alter table app.opportunity disable trigger user$$);
select pg_temp.sudo($$update app.opportunity set created_at = timestamptz '2026-12-10 09:00+07', imported_at = null where legacy_ref = '0900909001'$$);
select pg_temp.sudo($$update app.opportunity set created_at = timestamptz '2026-12-11 09:00+07' where code = 'CO-TAY-909'$$);
select pg_temp.sudo($$update app.opportunity set created_at = timestamptz '2026-12-12 09:00+07', legacy_created_at = null, imported_at = null where legacy_ref = '0900909002'$$);
select pg_temp.sudo($$alter table app.opportunity enable trigger user$$);
select is((select pg_temp.run_q60() ->> 'co_hoi'), '1', 'Q-60: chỉ một cơ hội nạp có ngày gốc được đổi');
select is((select (created_at at time zone 'Asia/Ho_Chi_Minh')::date from app.opportunity where legacy_ref = '0900909001'), '2026-09-15'::date, 'Q-60: bản ghi nạp đã về ngày gốc');
select is((select (imported_at at time zone 'Asia/Ho_Chi_Minh')::timestamp from app.opportunity where legacy_ref = '0900909001'), timestamp '2026-12-10 09:00', 'Q-60: imported_at giữ created_at cũ');
select is((select (created_at at time zone 'Asia/Ho_Chi_Minh')::date from app.opportunity where code = 'CO-TAY-909'), '2026-12-11'::date, 'Q-60: cơ hội tạo tay KHÔNG đổi');
select is((select (created_at at time zone 'Asia/Ho_Chi_Minh')::date from app.opportunity where legacy_ref = '0900909002'), '2026-12-12'::date, 'Q-60: dòng nạp thiếu ngày gốc để nguyên');
select is((select pg_temp.run_q60() ->> 'co_hoi'), '0', 'Q-60: chạy lại không đổi gì');
select is((select (created_at at time zone 'Asia/Ho_Chi_Minh')::date from app.opportunity where legacy_ref = '0900909001'), '2026-09-15'::date, 'Q-60: chạy lại, ngày vẫn là ngày gốc');
select is(pg_temp.err($$select app.q60_dua_created_at_ve_ngay_goc()$$), '42501', 'Q-60: người dùng thường không gọi được hàm sửa một lần');

select * from finish();
rollback;
