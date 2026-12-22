-- Mig 932 (Chat 09:50 22/12, Q-104): app.update_opening_amounts sửa học phí còn dư đầu kỳ của ghi danh đã nạp. Dữ liệu giả.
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
create function pg_temp.j(p_sql text) returns jsonb language plpgsql security definer as $$
declare v jsonb; begin execute p_sql into v; return v; end $$;
create function pg_temp.line(p_res jsonb, p_row integer, p_key text) returns text language sql as
  $$ select r ->> p_key from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('cskh');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap932.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap932.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'CSKH' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS5'
  on conflict (module_code, branch_id) do update set enabled = true$$);
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value, is_active)
  select 'opening_balance_date', id, '2027-01-04', true from app.branch where code = 'CS5'
  on conflict (setting_key, branch_id) do update set value = excluded.value, is_active = true$$);

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Nền: phụ huynh, học sinh, lớp mở, lớp đóng.
select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH932-1","ho_ten":"Phụ huynh giả","sdt":"0900932001","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS932-1","ho_ten":"Em Giả Một","ngay_sinh":"2014-01-01","sdt_ph":"0900932001","khoi":"6","co_so":"CS5"},
 {"row":3,"ma_cu":"HS932-2","ho_ten":"Em Giả Hai","ngay_sinh":"2013-01-01","sdt_ph":"0900932001","khoi":"7","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '2', 'Học sinh nền nạp được');
select is((select app.import_training_records('LOP', '[
 {"row":2,"ma_lop_cu":"L932-A","loai_lop":"Lớp chung","mon":"Toán","khoi":"6","lich_hoc":"Thứ 2 (18h00-19h30)","ngay_khai_giang":"2026-07-18","tinh_trang":"Đang chạy","co_so":"CS5","phan_loai":"CB","trinh_do":"A","so_buoi":"10","nam_hoc":"2627"},
 {"row":3,"ma_lop_cu":"L932-DONG","loai_lop":"Lớp chung","mon":"Toán","khoi":"6","lich_hoc":"Thứ 2 (18h00-19h30)","ngay_khai_giang":"2026-07-18","tinh_trang":"Đã đóng","co_so":"CS5","phan_loai":"CB","trinh_do":"A","so_buoi":"0","nam_hoc":"2627"}]'::jsonb, true, 'lop.csv')
          ->> 'imported'), '1', 'Lớp nền: lớp mở nạp, lớp đóng không nạp');

create function pg_temp.gd(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'hoc_sinh_ma_cu', 'HS932-1', 'ma_lop_cu', 'L932-A', 'tinh_trang_moi', 'Đang học', 'ngay_vao_lop', '2026-08-01',
    'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '12', 'gio_con_lai', '18', 'hoc_phi_con_du_dong', '0') || p_over $$;
grant execute on function pg_temp.gd(integer, jsonb) to public;
-- Ghi danh nạp với học phí còn dư 0 (như file cũ): 1 sửa, 2 xem trước, TRU đã điểm danh trừ giờ, THU đã có phiếu thu, DUNG đã dừng, XONG hết giờ không đơn.
select is((select app.import_training_records('GHI_DANH', jsonb_build_array(
  pg_temp.gd(2, '{"ma_ghi_danh_cu":"GD932-1"}'), pg_temp.gd(3, '{"ma_ghi_danh_cu":"GD932-2"}'),
  pg_temp.gd(4, '{"ma_ghi_danh_cu":"GD932-TRU"}'), pg_temp.gd(5, '{"ma_ghi_danh_cu":"GD932-THU"}'),
  pg_temp.gd(6, '{"ma_ghi_danh_cu":"GD932-DUNG"}'),
  pg_temp.gd(7, '{"ma_ghi_danh_cu":"GD932-XONG","gio_du_kien":"12","gio_con_lai":"0"}')), true, 'gd.csv') ->> 'imported'), '6',
  'Nền: 6 ghi danh nạp, học phí còn dư 0');
reset role;
create function pg_temp.amt(p_ref text) returns bigint language sql stable security definer as $$
  select l.opening_amount from app.sales_order_line l join app.enrollment e on e.order_line_id = l.id where e.legacy_ref = p_ref $$;
create function pg_temp.ev(p_ref text) returns integer language sql stable security definer as $$
  select count(*)::int from app.sales_order_event v join app.enrollment e on e.order_id = v.order_id where e.legacy_ref = p_ref and v.event_code = 'SUA' $$;
create function pg_temp.upd(p_rows jsonb, p_commit boolean) returns jsonb language plpgsql as $$
begin return app.update_opening_amounts(p_rows, p_commit); end $$;
grant execute on all functions in schema pg_temp to public;
-- GD932-TRU: buổi Done trừ 1,5 giờ. GD932-THU: phiếu thu gắn đơn đầu kỳ (dựng bằng cách tắt trigger trong giao dịch thử, thực tế trigger chặn).
-- GD932-DUNG: ghi danh đã Dừng.
select pg_temp.sudo(format($$insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours, source_ref, entry_date, session_id)
  values (%L, (select id from app.branch where code = 'CS5'), 'TRU_BUOI', -1.5, 'BUOI-GIA-932', '2027-01-10', %L)$$,
  (select id from app.enrollment where legacy_ref = 'GD932-TRU'),
  (select s.id from app.class_session s join app.class c on c.id = s.class_id where c.legacy_ref = 'L932-A' order by s.session_date limit 1)));
select pg_temp.sudo($$set local session_replication_role = replica$$);
select pg_temp.sudo($$insert into app.receipt (code, order_id, parent_id, branch_id, collect_branch_id, amount, payment_method_code)
  select 'PT-GIA-932', e.order_id, e.parent_id, e.branch_id, e.branch_id, 100000, 'TIEN_MAT' from app.enrollment e where e.legacy_ref = 'GD932-THU'$$);
select pg_temp.sudo($$set local session_replication_role = origin$$);
select pg_temp.sudo($$update app.enrollment set status_code = 'DUNG' where legacy_ref = 'GD932-DUNG'$$);

-- ================= Quyền =================
select pg_temp.claims(pg_temp.uid('cskh'), 'aal1');
set local role authenticated;
select is(pg_temp.err($$select app.update_opening_amounts('[{"ma_ghi_danh_cu":"GD932-1","hoc_phi_con_du_dong":"1800000"}]', true)$$), 'HMT_KHONG_CO_QUYEN',
  'Chặn: người không phải Quản trị không sửa được học phí còn dư');
reset role;
select is(pg_temp.amt('GD932-1'), 0::bigint, 'Bị chặn thì không đổi');

-- ================= Xem trước, ghi thật, chạy lại =================
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
create temp table r (k text, j jsonb);
grant all on r to public;
insert into r select 'XEM', pg_temp.upd('[{"row":2,"ma_ghi_danh_cu":"GD932-2","hoc_phi_con_du_dong":"900000"}]', false);
insert into r select 'GHI', pg_temp.upd('[{"row":2,"ma_ghi_danh_cu":"GD932-1","hoc_phi_con_du_dong":"1800000"}]', true);
insert into r select 'LAI', pg_temp.upd('[{"row":2,"ma_ghi_danh_cu":"GD932-1","hoc_phi_con_du_dong":"1800000"}]', true);
reset role;
select is((select pg_temp.line(j, 2, 'status') from r where k = 'XEM'), 'DOI', 'Xem trước: báo sẽ đổi');
select is(pg_temp.amt('GD932-2'), 0::bigint, 'Xem trước không ghi gì');
select is(pg_temp.ev('GD932-2'), 0, 'Xem trước không ghi lịch sử');
select is((select pg_temp.line(j, 2, 'status') || '/' || pg_temp.line(j, 2, 'old_amount') || '/' || pg_temp.line(j, 2, 'new_amount') from r where k = 'GHI'),
  'DOI/0/1800000', 'Ghi thật: đổi 0 → 1.800.000');
select is(pg_temp.amt('GD932-1'), 1800000::bigint, 'Đúng: tiền còn lại ghi vào dòng đơn đầu kỳ (chỗ nạp mới ghi)');
select is((select l.quantity::text || '/' || l.line_total || '/' || l.unit_price || '/' || o.total_amount || '/' || o.status_code
             from app.sales_order_line l join app.enrollment e on e.order_line_id = l.id join app.sales_order o on o.id = l.order_id
            where e.legacy_ref = 'GD932-1'), '18.00/0/0/0/DA_DUYET', 'Giờ, thành tiền, tổng đơn, trạng thái không đổi (không sinh công nợ)');
select is(app.enrollment_hours_balance((select id from app.enrollment where legacy_ref = 'GD932-1')), 18.00::numeric, 'Giờ còn lại không đổi');
select is(pg_temp.ev('GD932-1'), 1, 'Ghi một sự kiện SUA vào dòng thời gian đơn');
select is((select pg_temp.line(j, 2, 'status') from r where k = 'LAI'), 'GIU', 'Chạy lại cùng số: không đổi');
select is(pg_temp.ev('GD932-1'), 1, 'Chạy lại cùng số không ghi lịch sử thừa');
select is((pg_temp.j($$select app.compute_stop_balance((select id from app.enrollment where legacy_ref = 'GD932-1'))$$) ->> 'balance_amount'), '1800000',
  'Dừng học tính theo số mới: 18 giờ × đơn giá đầu kỳ 100.000');

-- ================= Từ chối =================
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
set local role authenticated;
insert into r select 'LOI', pg_temp.upd('[
  {"row":2,"ma_ghi_danh_cu":"GD932-TRU","hoc_phi_con_du_dong":"1800000"},
  {"row":3,"ma_ghi_danh_cu":"GD932-THU","hoc_phi_con_du_dong":"1800000"},
  {"row":4,"ma_ghi_danh_cu":"GD932-DUNG","hoc_phi_con_du_dong":"1800000"},
  {"row":5,"ma_ghi_danh_cu":"GD932-XONG","hoc_phi_con_du_dong":"500000"},
  {"row":6,"ma_ghi_danh_cu":"GD932-XONG","hoc_phi_con_du_dong":"0"},
  {"row":7,"ma_ghi_danh_cu":"GD932-KHONG-CO","hoc_phi_con_du_dong":"1"},
  {"row":8,"ma_ghi_danh_cu":"GD932-2","hoc_phi_con_du_dong":"-1"},
  {"row":9,"ma_ghi_danh_cu":"GD932-2","hoc_phi_con_du_dong":""},
  {"row":10,"ma_ghi_danh_cu":"GD932-2","hoc_phi_con_du_dong":"900000"}]', true);
reset role;
select is((select (j ->> 'doi') || '/' || (j ->> 'giu') || '/' || (j ->> 'loi') from r where k = 'LOI'), '1/1/7', 'Một tệp: dòng lỗi không làm hỏng dòng đúng');
select is((select pg_temp.line(j, 2, 'error_code') from r where k = 'LOI'), 'HMT_SO_DU_DAU_KY_KHOA', 'Chặn: ghi danh đã điểm danh trừ giờ');
select is(pg_temp.amt('GD932-TRU'), 0::bigint, 'Đã điểm danh trừ giờ: học phí còn dư giữ nguyên');
select is((select pg_temp.line(j, 3, 'error_code') from r where k = 'LOI'), 'HMT_SO_DU_DAU_KY_KHOA', 'Chặn: đơn đầu kỳ đã có phiếu thu');
select is(pg_temp.amt('GD932-THU'), 0::bigint, 'Đã có phiếu thu: học phí còn dư giữ nguyên');
select is((select pg_temp.line(j, 4, 'error_code') from r where k = 'LOI'), 'HMT_SO_DU_DAU_KY_KHOA', 'Chặn: ghi danh đã Dừng');
select is((select pg_temp.line(j, 5, 'error_code') from r where k = 'LOI'), 'HMT_NAP_TIEN_KHONG_GIO', 'Chặn: còn tiền mà ghi danh hết giờ, không có đơn đầu kỳ');
select is((select pg_temp.line(j, 6, 'status') from r where k = 'LOI'), 'GIU', 'Hết giờ, 0 đồng: không có gì để ghi');
select is((select pg_temp.line(j, 7, 'error_code') from r where k = 'LOI'), 'HMT_NAP_GHI_DANH_CHUA_CO', 'Chặn: mã ghi danh cũ không có');
select is((select pg_temp.line(j, 8, 'error_code') from r where k = 'LOI'), 'HMT_NAP_TIEN_AM', 'Chặn: số tiền âm');
select is((select pg_temp.line(j, 9, 'error_code') from r where k = 'LOI'), 'HMT_NAP_THIEU_COT', 'Chặn: thiếu số tiền');
select is(pg_temp.amt('GD932-2'), 900000::bigint, 'Dòng đúng cùng tệp vẫn ghi');
select is((select count(*)::int from jsonb_array_elements((select j from r where k = 'LOI') -> 'rows') x where x::text like '%GD932-%'), 0,
  'Kết quả không trả mã ghi danh cũ');

-- ================= Khoá dòng đơn vẫn giữ ngoài hàm =================
select is(pg_temp.err(format($$update app.sales_order_line set opening_amount = 1 where id = %L$$,
  (select order_line_id from app.enrollment where legacy_ref = 'GD932-1'))), 'HMT_DON_DA_KHOA', 'Chặn: sửa thẳng dòng đơn đầu kỳ ngoài hàm vẫn bị khoá');

select * from finish();
rollback;
