-- Mig 1099 (Q-192, Chat 21:00 24/12), mig 1101 (chặn Dừng học mở): Kế toán «Sửa tiền đầu kỳ» cho một ghi danh nạp. Dữ liệu giả.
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
create function pg_temp.err(p_sql text) returns text language plpgsql as $$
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
insert into u (key) values ('admin'), ('kt'), ('bm'), ('cskh');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap1099.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap1099.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code)
select id, case key when 'admin' then 'ADMIN' when 'kt' then 'ACCOUNTANT' when 'bm' then 'BRANCH_MANAGER' else 'CSKH' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS5'
  on conflict (module_code, branch_id) do update set enabled = true$$);
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value, is_active)
  select 'opening_balance_date', id, '2027-01-04', true from app.branch where code = 'CS5'
  on conflict (setting_key, branch_id) do update set value = excluded.value, is_active = true$$);

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH1099-1","ho_ten":"Phụ huynh giả","sdt":"0900109901","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS1099-1","ho_ten":"Em Giả Một","ngay_sinh":"2014-01-01","sdt_ph":"0900109901","khoi":"6","co_so":"CS5"},
 {"row":3,"ma_cu":"HS1099-2","ho_ten":"Em Giả Hai","ngay_sinh":"2013-01-01","sdt_ph":"0900109901","khoi":"7","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '2', 'Học sinh nền nạp được');
select is((select app.import_training_records('LOP', '[
 {"row":2,"ma_lop_cu":"L1099-A","loai_lop":"Lớp chung","mon":"Toán","khoi":"6","lich_hoc":"Thứ 2 (18h00-19h30)","ngay_khai_giang":"2026-07-18","tinh_trang":"Đang chạy","co_so":"CS5","phan_loai":"CB","trinh_do":"A","so_buoi":"10","nam_hoc":"2627"}]'::jsonb, true, 'lop.csv')
          ->> 'imported'), '1', 'Lớp nền nạp được');
create function pg_temp.gd(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'hoc_sinh_ma_cu', 'HS1099-1', 'ma_lop_cu', 'L1099-A', 'tinh_trang_moi', 'Đang học', 'ngay_vao_lop', '2026-08-01',
    'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '12', 'gio_con_lai', '18', 'hoc_phi_con_du_dong', '0') || p_over $$;
grant execute on function pg_temp.gd(integer, jsonb) to public;
-- 1: sửa thường. HOC: học 3 buổi rồi sửa. DC: đã Điều chỉnh giờ. TRU: đã trừ buổi, giờ đã kiểm. DUNG: đã dừng. HOAN: có phiếu Hoàn mở.
-- IT: còn 1 giờ đầu kỳ, đã học 2 buổi (3 giờ) sau nạp.
-- AM: âm giờ, không tiền (không đơn, «Cần kiểm giờ»). XONG: hết giờ, không tiền (không đơn, không dấu).
select is((select app.import_training_records('GHI_DANH', jsonb_build_array(
  pg_temp.gd(2, '{"ma_ghi_danh_cu":"GD1099-1"}'), pg_temp.gd(3, '{"ma_ghi_danh_cu":"GD1099-HOC"}'),
  pg_temp.gd(4, '{"ma_ghi_danh_cu":"GD1099-DC"}'), pg_temp.gd(5, '{"ma_ghi_danh_cu":"GD1099-TRU"}'),
  pg_temp.gd(6, '{"ma_ghi_danh_cu":"GD1099-DUNG"}'), pg_temp.gd(7, '{"ma_ghi_danh_cu":"GD1099-HOAN"}'),
  pg_temp.gd(8, '{"ma_ghi_danh_cu":"GD1099-AM","gio_du_kien":"10","gio_da_hoc":"12","gio_con_lai":"-2"}'),
  pg_temp.gd(9, '{"ma_ghi_danh_cu":"GD1099-XONG","hoc_sinh_ma_cu":"HS1099-2","gio_du_kien":"12","gio_con_lai":"0"}'),
  pg_temp.gd(10, '{"ma_ghi_danh_cu":"GD1099-IT","gio_du_kien":"13","gio_con_lai":"1"}'),
  pg_temp.gd(11, '{"ma_ghi_danh_cu":"GD1099-DUNGMO"}')), true, 'gd.csv') ->> 'imported'),
  '10', 'Nền: 10 ghi danh nạp, tiền đầu kỳ 0');
reset role;

create function pg_temp.eid(p_ref text) returns uuid language sql stable security definer as $$ select id from app.enrollment where legacy_ref = p_ref $$;
create function pg_temp.amt(p_ref text) returns bigint language sql stable security definer as $$
  select l.opening_amount from app.sales_order_line l join app.enrollment e on e.order_line_id = l.id where e.legacy_ref = p_ref $$;
create function pg_temp.ev(p_ref text) returns integer language sql stable security definer as $$
  select count(*)::int from app.sales_order_event v join app.enrollment e on e.order_id = v.order_id where e.legacy_ref = p_ref and v.event_code = 'SUA' $$;
create function pg_temp.unknown(p_ref text) returns boolean language sql stable security definer as
  $$ select k.hours_unknown from app.legacy_enrollment_check k join app.enrollment e on e.id = k.enrollment_id where e.legacy_ref = p_ref $$;
create function pg_temp.tru(p_ref text, p_nth integer) returns void language sql security definer as $$
  insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours, source_ref, entry_date, session_id)
  select e.id, e.branch_id, 'TRU_BUOI', -1.5, 'BUOI-GIA-1099-' || p_nth, '2027-01-10'::date + p_nth,
         (select s.id from app.class_session s join app.class c on c.id = s.class_id where c.legacy_ref = 'L1099-A'
           order by s.session_date offset p_nth limit 1)
    from app.enrollment e where e.legacy_ref = p_ref $$;
create function pg_temp.adjust(p_ref text, p_hours numeric) returns void language sql security definer as $$
  insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours, reason_code, note)
  select e.id, e.branch_id, 'DIEU_CHINH', p_hours,
         (select code from app.catalog_item where catalog_code = 'HOURS_ADJUST_REASON' and is_active order by sort_order limit 1), 'Thử 1099'
    from app.enrollment e where e.legacy_ref = p_ref $$;
create function pg_temp.set_amt(p_ref text, p_amount bigint, p_reason text) returns jsonb language sql as $$
  select app.set_enrollment_opening_amount(pg_temp.eid(p_ref), p_amount, p_reason) $$;
grant execute on all functions in schema pg_temp to public;

-- Dựng: HOC học 3 buổi; DC cộng 2 giờ; TRU trừ một buổi (giờ đã kiểm, không có dấu); DUNG dừng; HOAN có phiếu hoàn chờ duyệt.
-- HOC: dấu «Cần kiểm giờ» bật (như nạp có cột giờ chưa rõ), học 3 buổi khi chưa kiểm xong.
select pg_temp.sudo($$update app.legacy_enrollment_check set hours_unknown = true
  where enrollment_id = (select id from app.enrollment where legacy_ref = 'GD1099-HOC')$$);
select pg_temp.tru('GD1099-HOC', 0); select pg_temp.tru('GD1099-HOC', 1); select pg_temp.tru('GD1099-HOC', 2);
select pg_temp.adjust('GD1099-DC', 2);
select pg_temp.tru('GD1099-TRU', 0);
select pg_temp.tru('GD1099-IT', 0); select pg_temp.tru('GD1099-IT', 1);
select pg_temp.sudo($$update app.enrollment set status_code = 'DUNG' where legacy_ref = 'GD1099-DUNG'$$);
select pg_temp.sudo(format($$insert into app.refund_request (enrollment_id, student_id, branch_id, kind_code, reason_code, hours_refund, paid_amount,
  hours_used, unit_price_base, unit_price_net, base_amount, fee_percent, fee_amount, refund_amount, status_code)
  select e.id, e.student_id, e.branch_id, 'TOAN_BO', (select code from app.catalog_item where catalog_code = 'REFUND_REASON' order by sort_order limit 1),
         18, 1000000, 0, 100000, 100000, 1000000, 0, 0, 1000000, 'CHO_QL' from app.enrollment e where e.legacy_ref = %L$$, 'GD1099-HOAN'));
-- DUNGMO: phiếu Dừng học chờ quản lý (mig 1101).
select pg_temp.sudo(format($$insert into app.enrollment_stop (enrollment_id, student_id, parent_id, branch_id, reason_code, hours_left,
  hours_paid_left, hours_cancelled, unit_price_net, balance_amount, status_code)
  select e.id, e.student_id, e.parent_id, e.branch_id, (select code from app.catalog_item where catalog_code = 'STOP_REASON' order by sort_order limit 1),
         18, 18, 0, 0, 0, 'CHO_QL' from app.enrollment e where e.legacy_ref = %L$$, 'GD1099-DUNGMO'));
select is(pg_temp.unknown('GD1099-AM'), true, 'Nền: ghi danh âm giờ có dấu «Cần kiểm giờ»');
select is(pg_temp.amt('GD1099-AM'), null, 'Nền: ghi danh âm giờ không tiền thì chưa có đơn đầu kỳ');

-- ================= Quyền =================
set local role authenticated;
select pg_temp.claims(pg_temp.uid('bm'), 'aal2');
select is(pg_temp.err($$select pg_temp.set_amt('GD1099-1', 1800000, 'Sửa file')$$), 'HMT_KHONG_CO_QUYEN',
  'Chặn: Trưởng cơ sở không sửa được tiền đầu kỳ (chỉ Kế toán)');
select is(pg_temp.err($$select app.preview_enrollment_opening_amount(pg_temp.eid('GD1099-1'), 1800000)$$), 'HMT_KHONG_CO_QUYEN',
  'Chặn: Trưởng cơ sở không xem trước được');
select pg_temp.claims(pg_temp.uid('cskh'), 'aal2');
select is(pg_temp.err($$select pg_temp.set_amt('GD1099-1', 1800000, 'Sửa file')$$), 'HMT_KHONG_CO_QUYEN',
  'Chặn: CSKH không sửa được tiền đầu kỳ');
reset role;
select is(pg_temp.amt('GD1099-1'), 0::bigint, 'Bị chặn thì không đổi');

-- ================= Kế toán: xem trước, ghi, cùng số =================
set local role authenticated;
select pg_temp.claims(pg_temp.uid('kt'), 'aal2');
create temp table r (k text, j jsonb);
grant all on r to public;
insert into r select 'XEM', app.preview_enrollment_opening_amount(pg_temp.eid('GD1099-1'), 1800000);
select is(pg_temp.err($$select pg_temp.set_amt('GD1099-1', 1800000, '  ')$$), 'HMT_CAN_GHI_CHU', 'Chặn: thiếu lý do');
select is(pg_temp.err($$select pg_temp.set_amt('GD1099-1', -1, 'Sửa file')$$), 'HMT_NAP_TIEN_AM', 'Chặn: tiền đầu kỳ âm');
insert into r select 'GHI', pg_temp.set_amt('GD1099-1', 1800000, 'File điền sai');
insert into r select 'LAI', pg_temp.set_amt('GD1099-1', 1800000, 'Bấm lại');
reset role;
select is((select j ->> 'status' || '/' || (j ->> 'old_amount') || '/' || (j ->> 'opening_hours') || '/' || (j ->> 'unit_price') || '/' ||
                  (j ->> 'hours_used') || '/' || (j ->> 'remaining_now') from r where k = 'XEM'),
  'DOI/0/18.00/100000/0/1800000', 'Xem trước: tiền đầu kỳ cũ, giờ đầu kỳ, đơn giá, giờ đã học, tiền còn lại hiện nay');
select is((select j ->> 'status' from r where k = 'GHI'), 'DOI', 'Kế toán ghi được');
select is(pg_temp.amt('GD1099-1'), 1800000::bigint, 'Đúng: tiền đầu kỳ ghi vào dòng đơn đầu kỳ');
select is((select l.quantity::text || '/' || l.line_total || '/' || o.total_amount || '/' || o.status_code
             from app.sales_order_line l join app.enrollment e on e.order_line_id = l.id join app.sales_order o on o.id = l.order_id
            where e.legacy_ref = 'GD1099-1'), '18.00/0/0/DA_DUYET', 'Giờ, thành tiền, tổng đơn, trạng thái không đổi (không sinh công nợ)');
select is(app.enrollment_hours_balance(pg_temp.eid('GD1099-1')), 18.00::numeric, 'Giờ còn lại không đổi');
select is(pg_temp.ev('GD1099-1'), 1, 'Ghi một sự kiện SUA, bấm lại cùng số không ghi thêm');
select is((select j ->> 'status' from r where k = 'LAI'), 'GIU', 'Cùng số: GIU');
select ok((select bool_and(v.note like '%0 → 1800000%File điền sai%') from app.sales_order_event v
            where v.order_id = (select order_id from app.enrollment where legacy_ref = 'GD1099-1') and v.event_code = 'SUA'),
  'Sự kiện ghi số cũ, số mới và lý do');

-- ================= Đã học 3 buổi: số còn lại khớp compute_refund =================
-- Luồng Q-192: học 3 buổi khi còn dấu → Kế toán sửa tiền đầu kỳ → bấm «Đã kiểm giờ» (mig 1097) → Hoàn học phí tính đúng số hộp đã báo.
set local role authenticated;
select pg_temp.claims(pg_temp.uid('kt'), 'aal2');
insert into r select 'HOC', pg_temp.set_amt('GD1099-HOC', 1800000, 'File điền sai');
select is((app.mark_enrollment_hours_checked(pg_temp.eid('GD1099-HOC'), 'Đã đối với file') ->> 'opening_hours_checked')::numeric, 18.00::numeric,
  'Đã kiểm giờ: giờ đầu kỳ chốt 18 giờ');
reset role;
select is((select (j ->> 'hours_used') || '/' || (j ->> 'remaining_now') from r where k = 'HOC'), '4.50/1350000',
  'Đã học 3 buổi (4,5 giờ): tiền còn lại hiện nay = 1.800.000 − 4,5 × 100.000');
select is((app.compute_refund(pg_temp.eid('GD1099-HOC'), 'TOAN_BO') ->> 'base_amount')::bigint,
  (select (j ->> 'remaining_now')::bigint from r where k = 'HOC'), 'Tiền còn lại hiện nay khớp tiền gốc của compute_refund');

-- ================= Điều chỉnh giờ: vẫn sửa được (khác lõi 932) =================
set local role authenticated;
select pg_temp.claims(pg_temp.uid('kt'), 'aal2');
select is(pg_temp.err($$select pg_temp.set_amt('GD1099-DC', 2000000, 'File điền sai')$$), 'KHONG_LOI',
  'Đúng: đã Điều chỉnh giờ vẫn sửa được tiền đầu kỳ');
-- ================= Các ca chặn =================
select is(pg_temp.err($$select pg_temp.set_amt('GD1099-TRU', 1000000, 'Phát hiện muộn')$$), 'KHONG_LOI',
  'Đúng: đã học buổi, giờ đã kiểm (không còn dấu) vẫn sửa được tiền đầu kỳ (Chat 21:49)');
select is(pg_temp.err($$select pg_temp.set_amt('GD1099-IT', 100000, 'Sửa file')$$), 'HMT_SO_DU_DAU_KY_AM',
  'Chặn: số mới làm tiền còn lại hiện nay âm (học 3 giờ, giờ đầu kỳ 1)');
select ok(pg_temp.err($$select app.preview_enrollment_opening_amount(pg_temp.eid('GD1099-IT'), 100000)$$) = 'HMT_SO_DU_DAU_KY_AM',
  'Xem trước cũng báo tiền còn lại âm');
select is(pg_temp.err($$select pg_temp.set_amt('GD1099-DUNG', 1000000, 'Sửa file')$$), 'HMT_SO_DU_DAU_KY_KHOA', 'Chặn: ghi danh đã đóng');
select is(pg_temp.err($$select pg_temp.set_amt('GD1099-HOAN', 1000000, 'Sửa file')$$), 'HMT_SO_DU_DAU_KY_KHOA', 'Chặn: đang có phiếu Hoàn mở');
select is(pg_temp.err($$select pg_temp.set_amt('GD1099-DUNGMO', 1000000, 'Sửa file')$$), 'HMT_SO_DU_DAU_KY_KHOA',
  'Mig 1101 chặn: đang có phiếu Dừng học mở (số dư đã chụp theo tiền cũ)');
reset role;
select is(pg_temp.amt('GD1099-TRU'), 1000000::bigint, 'Sửa sau khi đã học: ghi đúng số mới');
select is(pg_temp.amt('GD1099-IT'), 0::bigint, 'Ca chặn không đổi số');
-- DC: phiếu hoàn đã chi theo số cũ thì không sửa nữa.
select pg_temp.sudo(format($$insert into app.refund_request (enrollment_id, student_id, branch_id, kind_code, reason_code, hours_refund, paid_amount,
  hours_used, unit_price_base, unit_price_net, base_amount, fee_percent, fee_amount, refund_amount, status_code)
  select e.id, e.student_id, e.branch_id, 'MOT_PHAN', (select code from app.catalog_item where catalog_code = 'REFUND_REASON' order by sort_order limit 1),
         1, 2000000, 0, 100000, 100000, 100000, 0, 0, 100000, 'DA_CHI' from app.enrollment e where e.legacy_ref = %L$$, 'GD1099-DC'));
set local role authenticated;
select pg_temp.claims(pg_temp.uid('kt'), 'aal2');
select is(pg_temp.err($$select pg_temp.set_amt('GD1099-DC', 2500000, 'Sửa lại')$$), 'HMT_SO_DU_DAU_KY_KHOA', 'Chặn: đã có phiếu hoàn Đã chi');
reset role;
select is(pg_temp.amt('GD1099-DC'), 2000000::bigint, 'Đã chi thì giữ số cũ');

-- ================= Chưa có đơn đầu kỳ: tự tạo =================
-- AM: âm giờ, đã có dấu: tạo đơn 0 giờ, dấu giữ nguyên; trừ buổi khi dấu còn thì vẫn sửa được.
select pg_temp.tru('GD1099-AM', 0);
set local role authenticated;
select pg_temp.claims(pg_temp.uid('kt'), 'aal2');
insert into r select 'AM', pg_temp.set_amt('GD1099-AM', 500000, 'Đối lại file');
insert into r select 'XONG0', pg_temp.set_amt('GD1099-XONG', 0, 'Không đổi');
insert into r select 'XONG', pg_temp.set_amt('GD1099-XONG', 300000, 'Còn tiền');
reset role;
select is((select (j ->> 'creates_order') || '/' || (j ->> 'opening_hours') || '/' || coalesce(j ->> 'unit_price', '—') from r where k = 'AM'),
  'true/0.00/—', 'Âm giờ: tạo đơn đầu kỳ 0 giờ, đơn giá để trống');
select is((select l.quantity::text || '/' || l.opening_amount from app.sales_order_line l join app.enrollment e on e.order_line_id = l.id
            where e.legacy_ref = 'GD1099-AM'), '0.00/500000', 'Dòng đơn đầu kỳ 0 giờ, có tiền');
select is(pg_temp.unknown('GD1099-AM'), true, 'Dấu «Cần kiểm giờ» vẫn bật');
select is((select j ->> 'status' from r where k = 'XONG0'), 'GIU', 'Chưa có đơn, tiền 0: không tạo gì');
select is(pg_temp.unknown('GD1099-XONG'), true, 'Hết giờ, tạo đơn 0 giờ: bật dấu «Cần kiểm giờ» (Hoàn, Dừng học không chia 0)');
select is((select count(*)::int from app.sales_order o where o.is_opening and o.legacy_ref = 'GD1099-XONG'), 1, 'Tạo đúng một đơn đầu kỳ');
select is(pg_temp.ev('GD1099-XONG'), 1, 'Ghi một sự kiện SUA khi tạo đơn');

-- Mig 1101 (Ra soát 22:13): câu báo tiền âm hiện «0 giờ», không bỏ trống.
reset role;
select throws_like($$select app.opening_amount_not_negative('{"status":"DOI","hours_used":0,"remaining_now":-5000}'::jsonb)$$,
  '%đã học 0 giờ%', 'Câu báo tiền âm: chưa học buổi nào thì ghi «0 giờ»');
select throws_like($$select app.opening_amount_not_negative('{"status":"DOI","hours_used":4.50,"remaining_now":-5000}'::jsonb)$$,
  '%đã học 4,5 giờ%', 'Câu báo tiền âm: giờ lẻ ghi dấu phẩy, bỏ số 0 cuối');
select throws_like($$select app.opening_amount_not_negative('{"status":"DOI","hours_used":3,"remaining_now":-1250000}'::jsonb)$$,
  '%âm 1.250.000 đồng%', 'Câu báo tiền âm: số tiền có dấu chấm nghìn');
select * from finish();
rollback;
