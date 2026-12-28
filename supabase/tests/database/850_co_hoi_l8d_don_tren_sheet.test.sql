-- Mig 850 (Code D, anh chốt 13/12 22:30): nhóm con L8D «Đã chốt – đơn trên Sheet» (ngoại lệ R-CRM-17). Dữ liệu giả.
-- Dựng đơn thật qua hàm tạo, trình, duyệt, huỷ đơn; trigger của đơn đặt nhóm con.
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
create function pg_temp.msg(p_sql text) returns text language plpgsql as $$
begin
  execute p_sql;
  return null;
exception when others then
  return sqlerrm;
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
create function pg_temp.uid(p_key text) returns uuid language plpgsql stable as $$ begin return (select id from pg_temp.u where key = p_key); end $$;
create function pg_temp.lead_data(p_phone text, p_extra jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('parent_name', 'Chị Phiếu Thu', 'parent_phone', p_phone, 'student_name', 'Em Thử',
                            'source_type_code', 'MARKETING', 'source_code', 'FACEBOOK_ADS',
                            'channel_code', 'FACEBOOK_ADS_LEAD_FORM') || p_extra;
$$;
grant execute on all functions in schema pg_temp to public;

-- ---------- Người dùng giả ----------
create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('bm1'), ('bm1b'), ('sales1'), ('sales5'), ('ke');
grant select on u to authenticated;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p850.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p850.hoamatoan.invalid', (select id from app.branch where code = v.cs), false
  from u join (values ('admin', 'CS1'), ('bm1', 'CS1'), ('bm1b', 'CS1'), ('sales1', 'CS1'), ('sales5', 'CS5'), ('ke', 'CS1')) as v (key, cs) on v.key = u.key;
insert into app.user_role (user_id, role_code)
select u.id, v.role from u join (values ('admin', 'ADMIN'), ('bm1', 'BRANCH_MANAGER'), ('bm1b', 'BRANCH_MANAGER'), ('sales1', 'SALES'),
  ('sales5', 'SALES'), ('ke', 'ACCOUNTANT')) as v (key, role) on v.key = u.key;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select m, id, true from app.branch, (values ('BAN_HANG'), ('VAN_HANH_LOP')) v (m) where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);
select pg_temp.sudo($$create function pg_temp.pkg(p_code text) returns uuid language sql stable security definer as 'select id from app.sales_package where code = p_code'$$);
select pg_temp.sudo($$create function pg_temp.term(p_code text) returns uuid language sql stable security definer as 'select id from app.payment_term where code = p_code and version = 1'$$);
select pg_temp.sudo($$create function pg_temp.oid(p_phone text) returns uuid language sql stable security definer as 'select o.id from app.opportunity o join app.parent p on p.id = o.parent_id where p.phone = p_phone'$$);
select pg_temp.sudo($$create function pg_temp.lid(p_phone text) returns uuid language sql stable security definer as 'select id from app.lead where parent_phone = p_phone order by code limit 1'$$);
select pg_temp.sudo($$create function pg_temp.ps(p_phone text, p_pos integer) returns uuid language sql stable security definer as
  'select ps.id from app.prospect_student ps where ps.opportunity_id = pg_temp.oid(p_phone) and ps.position = p_pos'$$);
select pg_temp.sudo($$grant execute on function pg_temp.pkg(text), pg_temp.term(text), pg_temp.oid(text), pg_temp.lid(text), pg_temp.ps(text, integer) to public$$);
create function pg_temp.line(p_ps uuid, p_pkg text, p_mode text, p_qty numeric) returns jsonb language sql as $$
  select jsonb_build_object('kind', 'ENROL', 'prospect_student_id', p_ps, 'package_id', pg_temp.pkg(p_pkg), 'delivery_mode_code', p_mode,
                            'quantity', p_qty, 'discounts', '[]'::jsonb) $$;
grant execute on function pg_temp.line(uuid, text, text, numeric) to public;
create temp table os (key text primary key, id uuid);
grant all on os to public;
create temp table rs (key text primary key, id uuid);
grant all on rs to public;
create function pg_temp.o(p_key text) returns uuid language sql stable as $$ select id from os where key = p_key $$;
create function pg_temp.r(p_key text) returns uuid language sql stable as $$ select id from rs where key = p_key $$;
grant execute on function pg_temp.o(text), pg_temp.r(text) to public;
-- Tạo phiếu thu, nhớ theo khoá.
create function pg_temp.mkr(p_key text, p_order text, p_data jsonb) returns jsonb language plpgsql as $$
declare v jsonb;
begin
  v := app.create_receipt(pg_temp.o(p_order), p_data);
  insert into rs values (p_key, (v ->> 'id')::uuid);
  return v;
end $$;
grant execute on function pg_temp.mkr(text, text, jsonb) to public;
select pg_temp.sudo($$create function pg_temp.rst(p_key text) returns text language sql stable security definer as 'select status_code from app.receipt where id = pg_temp.r(p_key)'$$);
select pg_temp.sudo($$create function pg_temp.rev(p_key text) returns text language sql stable security definer as
  'select string_agg(event_code, '','' order by seq) from app.receipt_event where receipt_id = pg_temp.r(p_key)'$$);
select pg_temp.sudo($$create function pg_temp.paid(p_key text) returns bigint language sql stable security definer as 'select app.order_paid_amount(pg_temp.o(p_key))'$$);
-- Số dòng «Hệ thống chuyển L8x» trong Ghi chú và hoạt động của cơ hội.
create function pg_temp.l8notes(p_phone text) returns integer language sql stable security definer as $$
  select count(*)::int from app.note n where n.entity_type = 'OPPORTUNITY' and n.entity_id = pg_temp.oid(p_phone) and n.body like 'Hệ thống chuyển L8%' $$;
create function pg_temp.sub(p_phone text) returns text language sql stable security definer as $$
  select substage_code from app.opportunity where id = pg_temp.oid(p_phone) $$;
-- Trả phần còn lại của đơn (hoặc p_less nhỏ hơn) qua chuỗi duyệt đầy đủ.
create function pg_temp.pay(p_order text, p_amount bigint, p_final boolean default true) returns void language plpgsql as $$
declare v jsonb; v_id uuid;
begin
  perform pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
  v := app.create_receipt(pg_temp.o(p_order), jsonb_build_object('amount', p_amount, 'payment_method_code', 'TIEN_MAT'));
  v_id := (v ->> 'id')::uuid;
  perform app.submit_receipt(v_id);
  perform pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
  perform app.approve_receipt_manager(v_id);
  if p_final then
    perform pg_temp.claims(pg_temp.uid('ke'), 'aal2');
    perform app.approve_receipt_accounting(v_id);
  end if;
  perform pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
end $$;
create function pg_temp.total(p_order text) returns bigint language sql stable security definer as $$ select total_amount from app.sales_order where id = pg_temp.o(p_order) $$;
grant execute on all functions in schema pg_temp to public;

create function pg_temp.l8calc(p_phone text) returns text language sql stable security definer as $$ select app.opp_l8_substage(pg_temp.oid(p_phone)) $$;
grant execute on function pg_temp.l8calc(text) to public;

-- ---------- Dựng cơ hội ----------
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select app.set_manager(pg_temp.uid('sales1'), pg_temp.uid('bm1'));
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select app.create_lead(pg_temp.lead_data('0900850001', '{"student_name": "Em A", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0900850002', '{"student_name": "Em B", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0900850003', '{"student_name": "Em C", "student_birth_year": 2012}'));
select app.create_lead(pg_temp.lead_data('0900850004', '{"student_name": "Em D", "student_birth_year": 2012}'));
select pg_temp.sudo($$update app.lead set stage_code = 'C4', substage_code = 'C4C' where stage_code = 'C1'$$);
select app.create_opportunity(pg_temp.lid('0900850001'));
select app.create_opportunity(pg_temp.lid('0900850002'));
select app.create_opportunity(pg_temp.lid('0900850003'));
select app.create_opportunity(pg_temp.lid('0900850004'));
-- 001, 003, 004 ở L8 (chưa có đơn); 002 ở L7.
select pg_temp.sudo($$update app.opportunity set stage_code = 'L8', substage_code = 'L8A', skip_reason_code = 'BQ1'
  where id in (pg_temp.oid('0900850001'), pg_temp.oid('0900850003'), pg_temp.oid('0900850004'))$$);
select pg_temp.sudo($$update app.opportunity set stage_code = 'L7', skip_reason_code = 'BQ1' where id = pg_temp.oid('0900850002')$$);
create function pg_temp.d8(p_phone text, p_closed date, p_note text default null) returns text language sql as $$
  select pg_temp.err(format('select app.set_opportunity_l8d(%L, %L, %L)', pg_temp.oid(p_phone), p_closed, p_note)) $$;
create function pg_temp.closed(p_phone text) returns date language sql stable security definer as $$
  select external_order_closed_on from app.opportunity where id = pg_temp.oid(p_phone) $$;
create function pg_temp.notes(p_phone text, p_like text) returns integer language sql stable security definer as $$
  select count(*)::int from app.note n where n.entity_type = 'OPPORTUNITY' and n.entity_id = pg_temp.oid(p_phone) and n.body like p_like $$;
grant execute on function pg_temp.d8(text, date, text), pg_temp.sub(text), pg_temp.closed(text), pg_temp.notes(text, text) to public;

-- ================= Danh mục, tham số =================
select is((select c.name || '/' || p.code from app.catalog_item c join app.catalog_item p on p.id = c.parent_id
            where c.catalog_code = 'OPP_SUBSTAGE' and c.code = 'L8D'), 'Đã chốt – đơn trên Sheet/L8', 'L8D thuộc giai đoạn L8');
select is((select value from app.setting_def where key = 'opp_l8_external_order_enabled'), 'false', 'Tham số mặc định TẮT');

-- ================= Luật: tắt thì chặn =================
select is(pg_temp.d8('0900850001', current_date), 'HMT_L8D_TAT', 'Cơ sở chưa bật tham số: chặn');
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value, is_active)
  select 'opp_l8_external_order_enabled', id, 'true', true from app.branch where code = 'CS1'
  on conflict (setting_key, branch_id) do update set value = 'true', is_active = true$$);

-- ================= Luật: điều kiện =================
select is(pg_temp.d8('0900850002', current_date), 'HMT_L8D_CHUA_O_L8', 'Cơ hội chưa ở L8: chặn');
select is(pg_temp.d8('0900850001', null), 'HMT_L8D_THIEU_NGAY', 'Thiếu ngày chốt: chặn');
select is(pg_temp.d8('0900850001', current_date + 2), 'HMT_L8D_NGAY_TUONG_LAI', 'Ngày chốt ở tương lai: chặn');
select pg_temp.claims(pg_temp.uid('sales5'), 'aal1');
select isnt(pg_temp.d8('0900850001', current_date), null, 'Sale cơ sở khác (ngoài phạm vi): bị chặn');
select pg_temp.claims(pg_temp.uid('ke'), 'aal2');
select isnt(pg_temp.d8('0900850001', current_date), null, 'Kế toán không có quyền Sửa cơ hội: bị chặn');
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is(pg_temp.sub('0900850001'), 'L8A', 'Các lần bị chặn không đổi nhóm con');
select is(pg_temp.err($$select app.set_opportunity_l8d(null, current_date)$$), 'HMT_KHONG_TIM_THAY', 'Không có cơ hội: báo không tìm thấy');
select is(pg_temp.err($$select app.opp_l8d_close_by_opening(null)$$), '42501', 'Hàm nội bộ: người dùng không gọi trực tiếp');

-- ================= Chọn được =================
select is(pg_temp.d8('0900850001', current_date - 3, 'Đơn đã lên ở Sheet'), null, 'Bật tham số, đủ điều kiện: chọn được L8D');
select is(pg_temp.sub('0900850001') || '/' || pg_temp.closed('0900850001')::text, 'L8D/' || (current_date - 3)::text, 'Nhóm con L8D, lưu ngày chốt');
select is(pg_temp.notes('0900850001', 'Chọn L8D%Đơn đã lên ở Sheet%'), 1, 'Lịch sử ghi «Chọn L8D» kèm ghi chú');
select is(pg_temp.d8('0900850001', current_date - 2), null, 'Chọn lại khi đang L8D: cập nhật ngày chốt');
select is(pg_temp.closed('0900850001'), current_date - 2, 'Ngày chốt mới');
select is(pg_temp.err($$select app.change_opportunity_stage(pg_temp.oid('0900850001'), 'L8', 'L8B')$$), 'HMT_NHOM_CON_L8_HE_THONG', 'Vẫn không đổi tay nhóm con L8 qua hàm đổi giai đoạn');
select is(pg_temp.err($$select pg_temp.sudo('update app.opportunity set substage_code = ''L8D'', external_order_closed_on = null where id = ''' || pg_temp.oid('0900850003') || '''')$$),
          '23514', 'Ràng buộc: nhóm con L8D bắt buộc có ngày chốt');
-- Tính lại theo đơn (câu lệnh kiểu migration 789, nạp phiếu test mig 815) không xoá L8D khi chưa có đơn.
select pg_temp.sudo($$update app.opportunity o set substage_code = app.opp_l8_substage(o.id) where o.stage_code = 'L8' and o.substage_code is distinct from app.opp_l8_substage(o.id)$$);
select is(pg_temp.sub('0900850001'), 'L8D', 'Tính lại theo đơn: L8D còn nguyên khi chưa có đơn');
select is(pg_temp.sub('0900850003'), 'L8A', 'Cơ hội chưa chọn L8D vẫn L8A');

-- ================= Có đơn thì L8D bị thay (luật cũ) =================
create function pg_temp.mkorder(p_key text, p_phone text, p_pos integer) returns void language plpgsql as $$
declare v jsonb;
begin
  v := app.create_order_from_opportunity(pg_temp.oid(p_phone), jsonb_build_array(pg_temp.line(pg_temp.ps(p_phone, p_pos), 'LC-TOAN-K09', 'OFF', 10)), null, true);
  insert into os values (p_key, (v ->> 'id')::uuid);
end $$;
create function pg_temp.trinh(p_key text) returns void language plpgsql as $$
begin
  perform app.save_order(pg_temp.o(p_key), null, pg_temp.term('COC_VA_CHIA_DOT'));
  perform app.submit_order(pg_temp.o(p_key));
end $$;
create function pg_temp.duyet(p_key text) returns void language plpgsql as $$
begin
  perform pg_temp.claims(pg_temp.uid('bm1'), 'aal1');
  perform app.approve_order(pg_temp.o(p_key));
  perform pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
end $$;
grant execute on function pg_temp.mkorder(text, text, integer), pg_temp.trinh(text), pg_temp.duyet(text) to public;
select pg_temp.mkorder('a', '0900850001', 1);
select is(pg_temp.sub('0900850001'), 'L8B', 'Có đơn Nháp gắn cơ hội: L8D bị thay bằng L8B');
select is(pg_temp.notes('0900850001', 'Hệ thống chuyển L8B%'), 1, 'Ghi «Hệ thống chuyển L8B»');
select pg_temp.trinh('a');
select pg_temp.duyet('a');
select is(pg_temp.sub('0900850001'), 'L8C', 'Đơn đã duyệt: L8C');
select is(pg_temp.closed('0900850001'), current_date - 2, 'Ngày chốt cũ vẫn lưu để xem lại');
-- 003: đã có đơn còn sống thì không chọn được L8D.
select pg_temp.mkorder('c', '0900850003', 1);
select is(pg_temp.d8('0900850003', current_date), 'HMT_L8D_DA_CO_DON', 'Đã có đơn còn sống: chặn');
select pg_temp.sudo($$update app.sales_order set status_code = 'HUY' where id = pg_temp.o('c')$$);
select is(pg_temp.sub('0900850003'), 'L8B', 'Đơn Huỷ: nhóm con không lùi (chỉ đi tới)');
select is(pg_temp.d8('0900850003', current_date), 'HMT_L8D_DA_QUA', 'Đơn duy nhất đã Huỷ, nhóm con còn L8B: không chọn L8D (không lùi)');

-- ================= Đơn đầu kỳ nạp cho em của cơ hội L8D thì L8C =================
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value, is_active)
  select 'opening_balance_date', id, '2027-01-04', true from app.branch where code = 'CS1'
  on conflict (setting_key, branch_id) do update set value = excluded.value, is_active = true$$);
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH850-1","ho_ten":"Phụ huynh giả","sdt":"0900850777","co_so":"CS1"}]'::jsonb, true, 'ph.csv') ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[{"row":2,"ma_cu":"HS850-1","ho_ten":"Em Giả Đầu Kỳ","ngay_sinh":"2014-01-01","sdt_ph":"0900850777","khoi":"6","co_so":"CS1"}]'::jsonb, true, 'hs.csv') ->> 'imported'), '1', 'Học sinh nền nạp được');
select is((select app.import_training_records('LOP', '[{"row":2,"ma_lop_cu":"L850-A","loai_lop":"Lớp chung","mon":"Toán","khoi":"6","lich_hoc":"Thứ 2 (18h00-19h30)","ngay_khai_giang":"2026-07-18","tinh_trang":"Đang chạy","co_so":"CS1","phan_loai":"CB","trinh_do":"A","so_buoi":"10","nam_hoc":"2627"}]'::jsonb, true, 'lop.csv') ->> 'imported'), '1', 'Lớp nền nạp được');
-- 004 chọn L8D, rồi nối em của cơ hội với hồ sơ học sinh vừa nạp.
select pg_temp.claims(pg_temp.uid('sales1'), 'aal1');
select is(pg_temp.d8('0900850004', current_date - 1), null, 'Cơ hội 004 chọn L8D');
select pg_temp.sudo($$update app.prospect_student set student_id = (select id from app.student where legacy_ref = 'HS850-1'), full_name = null, birth_date = null, birth_year = null, school = null, self_rating = null, goal = null
  where opportunity_id = pg_temp.oid('0900850004') and position = 1$$);
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is((select app.import_training_records('GHI_DANH', '[{"row":2,"hoc_sinh_ma_cu":"HS850-1","ma_lop_cu":"L850-A","ma_ghi_danh_cu":"GD850-1","tinh_trang_moi":"Đang học","ngay_vao_lop":"2026-08-01","thoi_luong_buoi":"1.5","gio_du_kien":"30","gio_da_hoc":"12","gio_con_lai":"18","hoc_phi_con_du_dong":"1800000"}]'::jsonb, true, 'gd.csv') ->> 'imported'),
          '1', 'Nạp ghi danh (sinh đơn đầu kỳ)');
select is(pg_temp.sub('0900850004'), 'L8C', 'Đơn đầu kỳ nạp cho em của cơ hội L8D: chuyển L8C');
select is(pg_temp.notes('0900850004', 'Hệ thống chuyển L8C%đơn đầu kỳ%'), 1, 'Ghi «Hệ thống chuyển L8C» nêu đơn đầu kỳ');
select is(pg_temp.d8('0900850004', current_date), 'HMT_L8D_DA_QUA', 'L8C do đơn đầu kỳ (đơn không gắn cơ hội): không chọn lại L8D (không lùi)');
select is((select count(*)::int from app.sales_order where is_opening and legacy_ref = 'GD850-1'), 1, 'Có đúng một đơn đầu kỳ');

-- ================= Mig 1130 (Ra soát 20:08): huỷ ghi danh nạp nhầm trả cơ hội về L8D =================
select pg_temp.sudo($$create function pg_temp.gd(p_ref text) returns uuid language sql stable security definer as 'select id from app.enrollment where legacy_ref = p_ref'$$);
select pg_temp.sudo($$grant execute on function pg_temp.gd(text) to public$$);
select app.legacy_enrollment_void(array[pg_temp.gd('GD850-1')], 'Nạp nhầm thử');
select is(pg_temp.sub('0900850004'), 'L8D', 'Huỷ ghi danh nạp nhầm: cơ hội về L8D như chưa nạp');
select is(pg_temp.closed('0900850004'), current_date - 1, 'Huỷ: giữ ngày chốt L8D');
select is(pg_temp.notes('0900850004', 'Hệ thống chuyển L8C%đơn đầu kỳ%'), 0, 'Huỷ: bỏ ghi chú hệ thống «chuyển L8C» của lần nạp');
select is((select count(*)::int from app.legacy_enrollment_void_log where legacy_ref = 'GD850-1'
            and jsonb_array_length(snapshot -> 'opportunity') = 1), 1, 'Huỷ: bản chụp nhật ký ghi cơ hội đã trả về');

-- Em có hai đơn đầu kỳ: huỷ một vẫn L8C; huỷ nốt thì về L8D.
select is((select app.import_training_records('LOP', '[{"row":2,"ma_lop_cu":"L850-B","loai_lop":"Lớp chung","mon":"Toán","khoi":"6","lich_hoc":"Thứ 3 (18h00-19h30)","ngay_khai_giang":"2026-07-18","tinh_trang":"Đang chạy","co_so":"CS1","phan_loai":"CB","trinh_do":"A","so_buoi":"10","nam_hoc":"2627"}]'::jsonb, true, 'lop.csv') ->> 'imported'), '1', 'Lớp thứ hai nạp được');
select is((select app.import_training_records('GHI_DANH', '[{"row":2,"hoc_sinh_ma_cu":"HS850-1","ma_lop_cu":"L850-A","ma_ghi_danh_cu":"GD850-1","tinh_trang_moi":"Đang học","ngay_vao_lop":"2026-08-01","thoi_luong_buoi":"1.5","gio_du_kien":"30","gio_da_hoc":"12","gio_con_lai":"18","hoc_phi_con_du_dong":"1800000"}]'::jsonb, true, 'gd.csv') ->> 'imported'),
          '1', 'Nạp lại ghi danh: đơn đầu kỳ mới');
select is(pg_temp.sub('0900850004'), 'L8C', 'Nạp lại: lại L8C');
select is((select app.import_training_records('GHI_DANH', '[{"row":2,"hoc_sinh_ma_cu":"HS850-1","ma_lop_cu":"L850-B","ma_ghi_danh_cu":"GD850-2","tinh_trang_moi":"Đang học","ngay_vao_lop":"2026-08-01","thoi_luong_buoi":"1.5","gio_du_kien":"30","gio_da_hoc":"12","gio_con_lai":"18","hoc_phi_con_du_dong":"1800000"}]'::jsonb, true, 'gd.csv') ->> 'imported'),
          '1', 'Nạp ghi danh thứ hai của em: đơn đầu kỳ thứ hai');
select app.legacy_enrollment_void(array[pg_temp.gd('GD850-1')], 'Nạp nhầm thử');
select is(pg_temp.sub('0900850004'), 'L8C', 'Huỷ một trong hai đơn đầu kỳ: vẫn L8C');
select is(pg_temp.notes('0900850004', 'Hệ thống chuyển L8C%đơn đầu kỳ%'), 1, 'Huỷ một: giữ ghi chú «chuyển L8C»');
select app.legacy_enrollment_void(array[pg_temp.gd('GD850-2')], 'Nạp nhầm thử');
select is(pg_temp.sub('0900850004'), 'L8D', 'Huỷ nốt đơn đầu kỳ còn lại: về L8D');
select is(pg_temp.notes('0900850004', 'Hệ thống chuyển L8C%đơn đầu kỳ%'), 0, 'Huỷ nốt: bỏ ghi chú «chuyển L8C»');

-- Cả lô hai ghi danh của em: về L8D.
select is((select app.import_training_records('GHI_DANH', '[{"row":2,"hoc_sinh_ma_cu":"HS850-1","ma_lop_cu":"L850-A","ma_ghi_danh_cu":"GD850-1","tinh_trang_moi":"Đang học","ngay_vao_lop":"2026-08-01","thoi_luong_buoi":"1.5","gio_du_kien":"30","gio_da_hoc":"12","gio_con_lai":"18","hoc_phi_con_du_dong":"1800000"},
  {"row":3,"hoc_sinh_ma_cu":"HS850-1","ma_lop_cu":"L850-B","ma_ghi_danh_cu":"GD850-2","tinh_trang_moi":"Đang học","ngay_vao_lop":"2026-08-01","thoi_luong_buoi":"1.5","gio_du_kien":"30","gio_da_hoc":"12","gio_con_lai":"18","hoc_phi_con_du_dong":"1800000"}]'::jsonb, true, 'gd.csv') ->> 'imported'),
          '2', 'Nạp lại cả hai ghi danh');
select is(pg_temp.sub('0900850004'), 'L8C', 'Nạp lại hai ghi danh: L8C');
select app.legacy_enrollment_void(array[pg_temp.gd('GD850-2'), pg_temp.gd('GD850-1')], 'Nạp nhầm thử');
select is(pg_temp.sub('0900850004'), 'L8D', 'Huỷ cả lô hai ghi danh của em: về L8D');

-- Hai em một cơ hội (Ra soát 20:43): đơn đầu kỳ của em A sinh L8C; huỷ A mà em B còn đơn đầu kỳ thì vẫn L8C; huỷ nốt B thì về L8D.
select is((select app.import_records('HOC_SINH', '[{"row":2,"ma_cu":"HS850-2","ho_ten":"Em Giả Đầu Kỳ Hai","ngay_sinh":"2014-02-02","sdt_ph":"0900850777","khoi":"6","co_so":"CS1"}]'::jsonb, true, 'hs.csv') ->> 'imported'), '1', 'Em thứ hai nạp được');
select pg_temp.sudo($$insert into app.prospect_student (opportunity_id, branch_id, position, student_id)
  select o.id, o.branch_id, 2, (select id from app.student where legacy_ref = 'HS850-2') from app.opportunity o where o.id = pg_temp.oid('0900850004')$$);
select is((select app.import_training_records('GHI_DANH', '[{"row":2,"hoc_sinh_ma_cu":"HS850-1","ma_lop_cu":"L850-A","ma_ghi_danh_cu":"GD850-1","tinh_trang_moi":"Đang học","ngay_vao_lop":"2026-08-01","thoi_luong_buoi":"1.5","gio_du_kien":"30","gio_da_hoc":"12","gio_con_lai":"18","hoc_phi_con_du_dong":"1800000"}]'::jsonb, true, 'gd.csv') ->> 'imported'),
          '1', 'Nạp ghi danh em A');
select is(pg_temp.sub('0900850004'), 'L8C', 'Em A: L8C');
select is((select app.import_training_records('GHI_DANH', '[{"row":2,"hoc_sinh_ma_cu":"HS850-2","ma_lop_cu":"L850-B","ma_ghi_danh_cu":"GD850-3","tinh_trang_moi":"Đang học","ngay_vao_lop":"2026-08-01","thoi_luong_buoi":"1.5","gio_du_kien":"30","gio_da_hoc":"12","gio_con_lai":"18","hoc_phi_con_du_dong":"1800000"}]'::jsonb, true, 'gd.csv') ->> 'imported'),
          '1', 'Nạp ghi danh em B (đơn đầu kỳ thứ hai của cơ hội)');
select app.legacy_enrollment_void(array[pg_temp.gd('GD850-1')], 'Nạp nhầm thử');
select is(pg_temp.sub('0900850004'), 'L8C', 'Huỷ em A mà em B còn đơn đầu kỳ: vẫn L8C');
select app.legacy_enrollment_void(array[pg_temp.gd('GD850-3')], 'Nạp nhầm thử');
select is(pg_temp.sub('0900850004'), 'L8D', 'Huỷ nốt em B: về L8D');
select is(pg_temp.notes('0900850004', 'Hệ thống chuyển L8C%đơn đầu kỳ%'), 0, 'Huỷ nốt em B: bỏ ghi chú «chuyển L8C» (gắn với đơn của em A)');

-- Cơ hội đổi tiếp sau lần nạp: chặn, để người làm tay.
select is((select app.import_training_records('GHI_DANH', '[{"row":2,"hoc_sinh_ma_cu":"HS850-1","ma_lop_cu":"L850-A","ma_ghi_danh_cu":"GD850-1","tinh_trang_moi":"Đang học","ngay_vao_lop":"2026-08-01","thoi_luong_buoi":"1.5","gio_du_kien":"30","gio_da_hoc":"12","gio_con_lai":"18","hoc_phi_con_du_dong":"1800000"}]'::jsonb, true, 'gd.csv') ->> 'imported'),
          '1', 'Nạp lại lần nữa');
select pg_temp.sudo($$update app.opportunity set substage_code = 'L8B' where id = pg_temp.oid('0900850004')$$);
select is(pg_temp.err($$select app.legacy_enrollment_void(array[pg_temp.gd('GD850-1')], 'Nạp nhầm thử')$$), 'HMT_HUY_NAP_VUONG',
          'Chặn: cơ hội lần nạp đổi sang L8C đã bị sửa (sang L8B), không tự trả về được');

select * from finish();
rollback;
