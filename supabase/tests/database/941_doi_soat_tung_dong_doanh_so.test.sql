-- Migration 941: đối soát từng dòng loại doanh_so (bảng app.legacy_revenue, mig 934). Dữ liệu giả.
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
create function pg_temp.err(p_sql text) returns text language plpgsql security definer as $$
declare v_hint text; v_state text;
begin
  execute p_sql;
  return 'KHONG_LOI';
exception when others then
  get stacked diagnostics v_hint = pg_exception_hint, v_state = returned_sqlstate;
  return case when v_hint like 'HMT\_%' then v_hint else v_state end;
end $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@ds941.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@ds941.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'sale5' then 'SALES' else 'ADMIN' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$delete from app.deployment_env$$);
select pg_temp.sudo($$insert into app.deployment_env (env_code) values ('STAGING')$$);

-- Học sinh giả và hai dòng doanh số lịch sử ở CS5, một dòng ở CS4 (không được lọt vào kết quả CS5).
insert into app.parent (code, full_name, phone, branch_id) values ('PHDS941', 'Phụ huynh giả 941', '0991809410', (select id from app.branch where code = 'CS5'));
insert into app.student (code, parent_id, full_name, birth_year, branch_id, grade, legacy_ref)
select 'HS94100' || n, (select id from app.parent where code = 'PHDS941'), 'Em giả ' || n, 2012, (select id from app.branch where code = b), 8, 'HSDS941-' || n
  from (values (1, 'CS5'), (2, 'CS4')) v (n, b);
insert into app.legacy_revenue (legacy_ref, branch_id, student_id, revenue_on, amount, sale_kind)
values ('LT941-1', (select id from app.branch where code = 'CS5'), (select id from app.student where code = 'HS941001'), '2025-09-15', 4500000, 'MOI'),
       ('TP941-2', (select id from app.branch where code = 'CS5'), (select id from app.student where code = 'HS941001'), '2025-11-02', 3200000, 'TAI_TUC'),
       ('LT941-3', (select id from app.branch where code = 'CS4'), (select id from app.student where code = 'HS941002'), '2025-10-01', 1000000, 'MOI');

create temp table fp (j jsonb);
grant all on fp to public;
create function pg_temp.co(p_ref text, p_field text, p_canon text) returns boolean language sql as $$
  select (r -> 'h' -> p_field) ? app.legacy_hash('muoi-thu-0941-abcdef', p_field, p_canon)
    from fp, jsonb_array_elements(fp.j -> 'rows') r
   where r ->> 'ref' = app.legacy_hash('muoi-thu-0941-abcdef', 'ref', p_ref) $$;
grant execute on all functions in schema pg_temp to public;

-- ===== Đúng: Admin lấy mã băm doanh_so của CS5 =====
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
insert into fp select app.legacy_row_fingerprints('doanh_so', 'CS5', 'muoi-thu-0941-abcdef');
select is((select jsonb_array_length(j -> 'rows') from fp), 2, 'Loại doanh_so: đúng hai dòng của CS5, không lấy dòng cơ sở khác');
select is(pg_temp.co('LT941-1', 'so_tien', '4500000'), true, 'Doanh số: số tiền khớp');
select is(pg_temp.co('LT941-1', 'ngay', '2025-09-15'), true, 'Doanh số: ngày khớp');
select is(pg_temp.co('LT941-1', 'loai', 'moi'), true, 'Doanh số: loại Mới khớp (mã MOI hay chữ «Mới» đều về «moi»)');
select is(pg_temp.co('TP941-2', 'loai', 'tai tuc'), true, 'Doanh số: loại Tái tục khớp chữ «Tái tục»');
select is(pg_temp.co('TP941-2', 'loai', 'tai_tuc'), true, 'Doanh số: loại Tái tục khớp mã TAI_TUC');
select is(pg_temp.co('TP941-2', 'so_tien', '3000000'), false, 'Doanh số: số tiền khác thì không khớp (ra LỆCH)');
select is(pg_temp.co('TP941-2', 'loai', 'moi'), false, 'Doanh số: dòng Tái tục không khớp loại Mới');
select is((select j ->> 'kind' from fp), 'doanh_so', 'Kết quả ghi đúng loại');

-- ===== Chặn: như bốn loại kia =====
reset role;
select pg_temp.claims(pg_temp.uid('sale5'), 'aal2');
set local role authenticated;
select is(pg_temp.err($$select app.legacy_row_fingerprints('doanh_so', 'CS5', 'muoi-thu-0941-abcdef')$$), 'HMT_KHONG_CO_QUYEN',
          'Chặn: nhân viên Sale không lấy mã băm doanh số');
-- Hàm pg_temp.err chạy quyền chủ (security definer) nên không thử gọi thẳng được: kiểm quyền gọi của vai authenticated.
select is(has_function_privilege('authenticated', 'app.legacy_fp_doanh_so(uuid, text, text, integer)', 'execute'), false,
          'Chặn: hàm con không gọi thẳng được (vai authenticated không có quyền gọi)');
reset role;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
select is(pg_temp.err($$select app.legacy_row_fingerprints('doanh_so', 'CS5', 'ngan')$$), 'HMT_NAP_SO_SAI', 'Chặn: muối ngắn');
reset role;
select pg_temp.sudo($$delete from app.deployment_env$$);
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
select is(pg_temp.err($$select app.legacy_row_fingerprints('doanh_so', 'CS5', 'muoi-thu-0941-abcdef')$$), 'HMT_DOI_SOAT_CHUA_BAT',
          'Chặn: bản chính chưa bật tham số');
reset role;

select * from finish();
rollback;
