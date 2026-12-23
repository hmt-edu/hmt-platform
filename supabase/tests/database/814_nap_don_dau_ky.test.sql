-- Code C (migration 814, KHO 3.4 phần 2): đơn đầu kỳ cho ghi danh nạp (anh chốt 08/12 23:49). Dữ liệu giả.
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
insert into u (key) values ('admin');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap814.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap814.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, 'ADMIN' from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS5'
  on conflict (module_code, branch_id) do update set enabled = true$$);
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value, is_active)
  select 'opening_balance_date', id, '2027-01-04', true from app.branch where code = 'CS5'
  on conflict (setting_key, branch_id) do update set value = excluded.value, is_active = true$$);

-- Mig 1012 (R-GV-13): người dùng không còn đọc thẳng cột mã cũ, chữ tìm của học sinh, lớp, ghi danh. Bài này soát kết quả nạp
-- bằng các cột đó nên cấp lại trong giao dịch của bài (rollback là mất). Quyền thật kiểm ở bài 1012.
grant select (legacy_ref, search_text) on app.student, app.class, app.enrollment to authenticated;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Nền: phụ huynh, học sinh, lớp mở, lớp đóng.
select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH814-1","ho_ten":"Phụ huynh giả","sdt":"0900814001","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS814-1","ho_ten":"Em Giả Một","ngay_sinh":"2014-01-01","sdt_ph":"0900814001","khoi":"6","co_so":"CS5"},
 {"row":3,"ma_cu":"HS814-2","ho_ten":"Em Giả Hai","ngay_sinh":"2013-01-01","sdt_ph":"0900814001","khoi":"7","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '2', 'Học sinh nền nạp được');
select is((select app.import_training_records('LOP', '[
 {"row":2,"ma_lop_cu":"L814-A","loai_lop":"Lớp chung","mon":"Toán","khoi":"6","lich_hoc":"Thứ 2 (18h00-19h30)","ngay_khai_giang":"2026-07-18","tinh_trang":"Đang chạy","co_so":"CS5","phan_loai":"CB","trinh_do":"A","so_buoi":"10","nam_hoc":"2627"},
 {"row":3,"ma_lop_cu":"L814-DONG","loai_lop":"Lớp chung","mon":"Toán","khoi":"6","lich_hoc":"Thứ 2 (18h00-19h30)","ngay_khai_giang":"2026-07-18","tinh_trang":"Đã đóng","co_so":"CS5","phan_loai":"CB","trinh_do":"A","so_buoi":"0","nam_hoc":"2627"}]'::jsonb, true, 'lop.csv')
          ->> 'imported'), '1', 'Lớp nền: lớp mở nạp, lớp đóng không nạp');

create function pg_temp.gd(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'hoc_sinh_ma_cu', 'HS814-1', 'ma_lop_cu', 'L814-A', 'tinh_trang_moi', 'Đang học', 'ngay_vao_lop', '2026-08-01',
    'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '12', 'gio_con_lai', '18', 'hoc_phi_con_du_dong', '1800000') || p_over $$;
grant execute on function pg_temp.gd(integer, jsonb) to public;
create temp table gd (j jsonb);
grant all on gd to public;
insert into gd select app.import_training_records('GHI_DANH', jsonb_build_array(
  pg_temp.gd(2, '{"ma_ghi_danh_cu":"GD814-1"}'),
  pg_temp.gd(3, '{"ma_ghi_danh_cu":"GD814-THIEU","hoc_phi_con_du_dong":""}'),
  pg_temp.gd(4, '{"ma_ghi_danh_cu":"GD814-AM","hoc_phi_con_du_dong":"-1"}'),
  pg_temp.gd(5, '{"ma_ghi_danh_cu":"GD814-HETGIO","gio_du_kien":"12","gio_con_lai":"0","hoc_phi_con_du_dong":"500000"}'),
  pg_temp.gd(6, '{"ma_ghi_danh_cu":"GD814-XONG","gio_du_kien":"12","gio_con_lai":"0","hoc_phi_con_du_dong":"0"}'),
  pg_temp.gd(7, '{"hoc_sinh_ma_cu":"HS814-2","ma_lop_cu":"L814-DONG","ma_ghi_danh_cu":"GD814-DONG","hoc_phi_con_du_dong":"900000","gio_du_kien":"21","gio_con_lai":"9"}')),
  true, 'gd.csv');

-- ================= Luật: cột học phí còn dư bắt buộc =================
select is((select (j ->> 'imported') || '/' || (j ->> 'errors') from gd), '3/3', 'Ghi danh: 3 nạp, 3 lỗi (thiếu, âm, còn tiền mà hết giờ)');
select is(pg_temp.line((select j from gd), 3, 'error_code'), 'HMT_NAP_THIEU_COT', 'Chặn: thiếu học phí còn dư là dòng Lỗi (anh chốt 23:49, không nhập tay)');
select is(pg_temp.line((select j from gd), 4, 'error_code'), 'HMT_NAP_TIEN_AM', 'Chặn: học phí còn dư âm');
select is(pg_temp.line((select j from gd), 5, 'error_code'), 'HMT_NAP_TIEN_KHONG_GIO', 'Chặn: còn học phí dư mà giờ còn lại bằng 0');

-- ================= Luật: đơn đầu kỳ =================
create temp view od as
  select o.*, e.legacy_ref as enr_ref from app.sales_order o join app.enrollment e on e.order_id = o.id;
grant select on od to public;
select is((select is_opening::text || '/' || status_code || '/' || total_amount || '/' || (code like 'DH%')::text from od where enr_ref = 'GD814-1'),
          'true/DA_DUYET/0/true', 'Đơn đầu kỳ: Đã duyệt, thu 0 đồng, mã chung dãy DH');
select is((select o.opportunity_id is null and o.renewal_ticket_id is null and o.priced_on = '2027-01-04' from od o where enr_ref = 'GD814-1'), true,
          'Đơn đầu kỳ không có cơ hội, phiếu tái tục; ngày tính giá là ngày chốt của cơ sở');
select is((select l.quantity::text || '/' || l.opening_amount || '/' || l.line_total || '/' || l.unit_price
             from app.sales_order_line l join app.enrollment e on e.order_line_id = l.id where e.legacy_ref = 'GD814-1'),
          '18.00/1800000/0/0', 'Dòng đơn: giờ còn lại và học phí còn dư; thành tiền, đơn giá 0 nên không sinh công nợ');
select is((select count(*)::int from app.sales_order_installment i join od on od.id = i.order_id where od.enr_ref = 'GD814-1'), 0, 'Đơn đầu kỳ không có đợt đóng tiền');
select is(app.enrollment_hours_balance((select id from app.enrollment where legacy_ref = 'GD814-1')), 18.00::numeric,
          'Giờ còn lại chỉ từ dòng Số dư đầu kỳ (đơn đầu kỳ không cấp thêm giờ)');
select is((select count(*)::int from app.enrollment where legacy_ref = 'GD814-XONG' and order_id is null), 1, 'Hết giờ và hết tiền: ghi danh nạp, không sinh đơn');
select is((select l.delivery_mode_code is null and l.opening_amount = 900000 from app.sales_order_line l join app.enrollment e on e.order_line_id = l.id
            where e.legacy_ref = 'GD814-DONG'), true, 'Ghi danh ở lớp đóng (Chờ xếp lớp) vẫn có đơn đầu kỳ');
select is((select count(*)::int from app.sales_order_event v join od on od.id = v.order_id where od.enr_ref = 'GD814-1' and v.event_code = 'TAO'), 1,
          'Dòng thời gian đơn ghi một mục tạo đơn đầu kỳ');
-- Nạp lại: trùng mã ghi danh cũ, không sinh đơn thứ hai.
select is((select app.import_training_records('GHI_DANH', jsonb_build_array(pg_temp.gd(2, '{"ma_ghi_danh_cu":"GD814-1"}')), true, 'gd2.csv') ->> 'imported'), '0',
          'Nạp lại cùng ghi danh: Trùng');
select is((select count(*)::int from app.sales_order where is_opening and legacy_ref = 'GD814-1'), 1, 'Nạp lại không sinh đơn đầu kỳ thứ hai');

-- ================= Luật: lọc loại đơn ở danh sách CRM =================
select is((select count(*)::int from jsonb_array_elements(app.list_orders('{"is_opening":true,"q":""}'::jsonb) -> 'rows') r
            where (r ->> 'is_opening')::boolean), (select count(*)::int from app.sales_order where is_opening),
          'Danh sách đơn lọc «Đầu kỳ»: đủ đơn đầu kỳ');
select is((select count(*)::int from jsonb_array_elements(app.list_orders('{"is_opening":false}'::jsonb, 'created_desc', 100) -> 'rows') r
            where (r ->> 'is_opening')::boolean), 0, 'Lọc «Đơn bán»: không có đơn đầu kỳ');

-- ================= Luật: không trình, duyệt, huỷ, thu tiền =================
select is(pg_temp.err(format($$update app.sales_order set status_code = 'HUY' where id = %L$$, (select id from od where enr_ref = 'GD814-1'))),
          'HMT_DON_DAU_KY_KHOA', 'Chặn: không huỷ được đơn đầu kỳ (huỷ sẽ thu hồi giờ đầu kỳ)');
select is(pg_temp.err(format($$insert into app.receipt (order_id) values (%L)$$, (select id from od where enr_ref = 'GD814-1'))),
          'HMT_DON_DAU_KY_KHONG_THU', 'Chặn: không lập phiếu thu vào đơn đầu kỳ');
select is(pg_temp.err(format($$insert into app.money_in (order_id) values (%L)$$, (select id from od where enr_ref = 'GD814-1'))),
          'HMT_DON_DAU_KY_KHONG_THU', 'Chặn: không ghi khoản tiền vào đơn đầu kỳ');
select is(pg_temp.err(format($$insert into app.money_in_allocation (money_in_id, order_line_id, branch_id, amount) values (gen_random_uuid(), %L, %L, 1)$$,
            (select order_line_id from app.enrollment where legacy_ref = 'GD814-1'), (select id from app.branch where code = 'CS5'))),
          'HMT_DON_DAU_KY_KHONG_THU', 'Chặn: không phân bổ tiền vào dòng đơn đầu kỳ');

-- ================= Luật: hoàn phí, dừng học theo đơn giá đầu kỳ =================
-- Sau ngày chốt em học thêm 2 giờ (buổi Done trừ giờ).
select pg_temp.sudo(format($$insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours, source_ref, entry_date, session_id)
  values (%L, (select id from app.branch where code = 'CS5'), 'TRU_BUOI', -2, 'BUOI-GIA-814', '2027-01-10', %L)$$,
  (select id from app.enrollment where legacy_ref = 'GD814-1'),
  (select s.id from app.class_session s join app.class c on c.id = s.class_id where c.legacy_ref = 'L814-A' order by s.session_date limit 1)));
create temp table rf (k text, j jsonb);
grant all on rf to public;
insert into rf select 'TOAN_BO', pg_temp.j($$select app.compute_refund((select id from app.enrollment where legacy_ref = 'GD814-1'), 'TOAN_BO')$$);
insert into rf select 'MOT_PHAN', pg_temp.j($$select app.compute_refund((select id from app.enrollment where legacy_ref = 'GD814-1'), 'MOT_PHAN', 5)$$);
select is((select (j ->> 'paid_amount') || '/' || (j ->> 'base_amount') from rf where k = 'TOAN_BO'), '1800000/1600000',
          'Hoàn toàn bộ = học phí còn dư − giờ học sau ngày chốt × đơn giá đầu kỳ (1.800.000 − 2 × 100.000)');
select is((select (j ->> 'refund_amount')::bigint from rf where k = 'TOAN_BO'),
          1600000 - round(1600000 * app.get_setting('refund_processing_fee_percent', (select id from app.branch where code = 'CS5'))::numeric / 100)::bigint,
          'Hoàn toàn bộ trừ phí xử lý như đơn thường');
select is((select (j ->> 'base_amount') from rf where k = 'MOT_PHAN'), '500000', 'Hoàn một phần 5 giờ × đơn giá đầu kỳ 100.000');
select is((pg_temp.j($$select app.compute_stop_balance((select id from app.enrollment where legacy_ref = 'GD814-1'))$$) ->> 'balance_amount'), '1600000',
          'Dừng học: số dư = giờ còn lại × đơn giá đầu kỳ');

select * from finish();
rollback;
