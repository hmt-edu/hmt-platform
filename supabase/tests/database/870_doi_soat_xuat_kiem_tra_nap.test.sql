-- Code B (migration 870): hàm chỉ đọc app.import_export_check cho đối soát lớp 3 «staging ↔ gốc». Dữ liệu giả.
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
create function pg_temp.opp(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_cu', '09008700' || lpad(p_n::text, 2, '0'), 'ngay_tao', '2026-09-15', 'ho_ten_ph', 'Phụ huynh giả ' || p_n,
    'sdt_ph', '09008700' || lpad(p_n::text, 2, '0'), 'danh_sach_em', 'Em Một', 'nam_sinh', '2013', 'khoi', '7', 'nhu_cau', 'Học Toán',
    'nguon_goc', 'Marketing', 'nguon', 'Facebook Ads', 'medium', 'Facebook Ads: Inbox', 'co_so', 'CS5', 'nguoi_phu_trach', 'sale.cs5.n870',
    'tinh_trang_cu', 'Đã hẹn test', 'giai_doan', 'L2') || p_over $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap870.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password, legacy_ref)
select u.id, 'Giả ' || u.key, u.key || '@nap870.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false,
       case u.key when 'sale5' then 'sale.cs5.n870' end from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'SALES' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);

set local role authenticated;

-- ================= Quyền =================
select pg_temp.claims(pg_temp.uid('sale5'), 'aal1');
select is(pg_temp.err($$select app.import_export_check('CS5', 'COHOI', 'muoi-thu-870')$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: người không phải Admin không xuất dữ liệu đối soát');

select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- ================= Dữ liệu giả: 3 cơ hội CS5 =================
create temp table co (j jsonb);
grant all on co to public;
insert into co select app.import_records('CO_HOI', jsonb_build_array(
  pg_temp.opp(1),
  pg_temp.opp(2, '{"giai_doan":"L4","nhom_con":"L4A"}'),
  pg_temp.opp(3, '{"giai_doan":"L1"}')), true, 'co870.csv');
select is((select (j ->> 'imported') || '/' || (j ->> 'errors') from co), '3/0', 'Dữ liệu giả: 3 cơ hội nạp được');

-- ================= Luật loại, muối, cơ sở =================
select is(pg_temp.err($$select app.import_export_check('CS5', 'LOP', 'muoi-thu-870')$$), 'HMT_NAP_LOAI_SAI', 'Chặn: loại không hỗ trợ');
select is(pg_temp.err($$select app.import_export_check('CS5', 'COHOI', 'ngan')$$), 'HMT_NAP_SO_SAI', 'Chặn: muối dưới 8 ký tự');
select is(pg_temp.err($$select app.import_export_check('CS5', 'COHOI', null)$$), 'HMT_NAP_SO_SAI', 'Chặn: thiếu muối');
select is(pg_temp.err($$select app.import_export_check('XX9', 'COHOI', 'muoi-thu-870')$$), 'HMT_KHONG_TIM_THAY', 'Chặn: cơ sở không có');

-- ================= Cơ hội: kết quả =================
create temp table r1 (j jsonb);
grant all on r1 to public;
insert into r1 select app.import_export_check('cs5', 'COHOI', 'muoi-thu-870');
select is((select jsonb_array_length(j -> 'rows') from r1), 3, 'Cơ hội: đủ 3 dòng, không phân biệt hoa thường mã cơ sở');
select is((select j ->> 'con_nua' from r1), 'false', 'Cơ hội: hết dữ liệu thì con_nua = false');
select is((select count(*)::int from r1, jsonb_array_elements(j -> 'rows') x where x ->> 'ref_hash' = encode(sha256(convert_to('muoi-thu-870' || '0900870001', 'UTF8')), 'hex')), 1,
  'Mã băm = sha256(muối || SĐT phụ huynh) dạng hex, ghép được ở máy khác');
select is((select x ->> 'sdt_4' from r1, jsonb_array_elements(j -> 'rows') x where x ->> 'giai_doan' = 'L4'), '0002', 'Chỉ 4 số cuối SĐT');
select is((select x ->> 'nguoi_phu_trach' from r1, jsonb_array_elements(j -> 'rows') x where x ->> 'giai_doan' = 'L4'), (select username from app.user_account where id = pg_temp.uid('sale5')),
  'Người phụ trách là tên đăng nhập');
select is((select count(*)::int from r1, jsonb_array_elements(j -> 'rows') x where x::text like '%0900870%' or x::text like '%Phụ huynh giả%' or x::text like '%Em Một%'), 0,
  'Không lộ SĐT, tên phụ huynh, tên em trong kết quả');
select is((select x ->> 'nhom_con' from r1, jsonb_array_elements(j -> 'rows') x where x ->> 'giai_doan' = 'L4'), 'L4A', 'Trả giai đoạn, nhóm con');

select is((select x ->> 'loai_nguon_ten' from r1, jsonb_array_elements(j -> 'rows') x where x ->> 'giai_doan' = 'L4'), 'Marketing', 'Trả tên loại nguồn cạnh mã');
select is((select x ->> 'nguon_ten' from r1, jsonb_array_elements(j -> 'rows') x where x ->> 'giai_doan' = 'L4'), 'Facebook Ads', 'Trả tên nguồn cạnh mã');
select is((select x ->> 'nguoi_phu_trach_cu' from r1, jsonb_array_elements(j -> 'rows') x where x ->> 'giai_doan' = 'L4'), 'sale.cs5.n870', 'Trả tên đăng nhập cũ của người phụ trách để ghép với Sheet');

-- ================= Phân trang theo khoá =================
create temp table pg1 (j jsonb);
grant all on pg1 to public;
insert into pg1 select app.import_export_check('CS5', 'COHOI', 'muoi-thu-870', null, 2);
select is((select (j ->> 'con_nua') || '/' || jsonb_array_length(j -> 'rows') from pg1), 'true/2', 'Trang 1 (2 dòng): còn nữa');
select is((select jsonb_array_length(app.import_export_check('CS5', 'COHOI', 'muoi-thu-870', (select j ->> 'next_after' from pg1), 2) -> 'rows')), 1, 'Trang 2: dòng còn lại');
select is((select jsonb_array_length(app.import_export_check('CS5', 'COHOI', 'muoi-thu-870', null, 0) -> 'rows')), 1, 'p_limit thấp hơn 1 thì nâng lên 1');

-- ================= Cơ sở khác không lẫn =================
select is((select jsonb_array_length(app.import_export_check('CS1', 'COHOI', 'muoi-thu-870') -> 'rows')), 0, 'Cơ sở khác: không thấy cơ hội của CS5');

-- ================= Tổng kiểm =================
select is((select app.import_export_check('CS5', 'TONG_KIEM', 'muoi-thu-870') -> 'tong' ->> 'co_hoi'), '3', 'Tổng kiểm: 3 cơ hội');
select is((select app.import_export_check('CS5', 'TONG_KIEM', 'muoi-thu-870') -> 'tong' -> 'theo_giai_doan' ->> 'L4'), '1', 'Tổng kiểm: theo giai đoạn');

-- ================= Phiếu test =================
select is((select jsonb_array_length(app.import_export_check('CS5', 'PHIEUTEST', 'muoi-thu-870') -> 'rows')), 0, 'Phiếu test: chưa nạp thì rỗng');
select is((select app.import_export_check('CS5', 'PHIEUTEST', 'muoi-thu-870') ->> 'con_nua'), 'false', 'Phiếu test: con_nua = false');

select * from finish();
rollback;
