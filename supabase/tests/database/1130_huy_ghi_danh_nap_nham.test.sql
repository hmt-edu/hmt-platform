-- Mig 1130 (Chat 19:31, 19:55 28/12): Quản trị huỷ ghi danh nạp nhầm, «như chưa nạp». Dữ liệu giả, mã lớp giả 9Z30. Dựng như bài 1125.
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
create function pg_temp.n(p_sql text) returns numeric language plpgsql security definer as $$ declare v numeric; begin execute p_sql into v; return v; end $$;
create function pg_temp.t(p_sql text) returns text language plpgsql security definer as $$ declare v text; begin execute p_sql into v; return v; end $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('tcs');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@huy1130.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@huy1130.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'tcs' then 'BRANCH_MANAGER' else 'ADMIN' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS5'
  on conflict (module_code, branch_id) do update set enabled = true$$);
select pg_temp.sudo($$insert into app.setting_branch (setting_key, branch_id, value, is_active)
  select 'opening_balance_date', id, '2027-01-04', true from app.branch where code = 'CS5'
  on conflict (setting_key, branch_id) do update set value = excluded.value, is_active = true$$);

create function pg_temp.eid(p_ref text) returns uuid language sql security definer as $$ select id from app.enrollment where legacy_ref = p_ref $$;
create function pg_temp.class_size() returns numeric language sql security definer as $$
  select count(*)::numeric from app.enrollment_class ec join app.class c on c.id = ec.class_id where c.legacy_ref = '9Z30-A' and ec.end_date is null $$;
grant execute on all functions in schema pg_temp to public;
create temp table pv (j jsonb);
grant all on pv to public;
create function pg_temp.pr(p_ref text) returns jsonb language sql as
  $$ select r from pv, jsonb_array_elements(pv.j -> 'rows') r where r ->> 'legacy_ref' = p_ref $$;
grant execute on all functions in schema pg_temp to public;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH1130-1","ho_ten":"Phụ huynh giả","sdt":"0901130001","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS1130-1","ho_ten":"Em Giả Một","ngay_sinh":"2011-01-01","sdt_ph":"0901130001","khoi":"9","co_so":"CS5"},
 {"row":3,"ma_cu":"HS1130-2","ho_ten":"Em Giả Hai","ngay_sinh":"2011-01-01","sdt_ph":"0901130001","khoi":"9","co_so":"CS5"},
 {"row":4,"ma_cu":"HS1130-3","ho_ten":"Em Giả Ba","ngay_sinh":"2011-01-01","sdt_ph":"0901130001","khoi":"9","co_so":"CS5"},
 {"row":5,"ma_cu":"HS1130-4","ho_ten":"Em Giả Bốn","ngay_sinh":"2011-01-01","sdt_ph":"0901130001","khoi":"9","co_so":"CS5"},
 {"row":6,"ma_cu":"HS1130-5","ho_ten":"Em Giả Năm","ngay_sinh":"2011-01-01","sdt_ph":"0901130001","khoi":"9","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '5', 'Năm học sinh nền nạp được');
select is((select app.import_training_records('LOP', jsonb_build_array(jsonb_build_object('row', 2, 'ma_lop_cu', '9Z30-A', 'loai_lop', 'Lớp riêng',
          'mon', 'Toán', 'khoi', '9', 'lich_hoc', 'Thứ 2 (18h00-19h30)', 'ngay_khai_giang', '2026-03-02', 'tinh_trang', 'Đang chạy', 'co_so', 'CS5',
          'so_buoi', '40', 'so_buoi_da_hoc', '20', 'nam_hoc', '2627')), true, 'lop.csv') ->> 'imported'), '1', 'Lớp Toán nền nạp được');

create temp table gr (j jsonb);
grant all on gr to public;
create temp table rows1130 (j jsonb);
grant all on rows1130 to public;
insert into rows1130 select jsonb_build_array(
  -- Đang học còn 20 giờ, còn học phí: có đơn đầu kỳ.
  jsonb_build_object('row', 2, 'ma_ghi_danh_cu', 'GD1130-HOC', 'hoc_sinh_ma_cu', 'HS1130-1', 'ma_lop_cu', '9Z30-A', 'tinh_trang_moi', 'Đang học',
    'ngay_vao_lop', '2026-03-02', 'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '10', 'gio_con_lai', '20', 'hoc_phi_con_du_dong', '4000000'),
  -- Dừng: nạp sinh phiếu dừng.
  jsonb_build_object('row', 3, 'ma_ghi_danh_cu', 'GD1130-DUNG', 'hoc_sinh_ma_cu', 'HS1130-2', 'ma_lop_cu', '9Z30-A', 'tinh_trang_moi', 'Dừng',
    'ngay_dung', '', 'ly_do_dung', 'Khó khăn tài chính', 'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '28', 'gio_con_lai', '2',
    'hoc_phi_con_du_dong', '0'),
  -- Hai em dùng thử luật chặn.
  jsonb_build_object('row', 4, 'ma_ghi_danh_cu', 'GD1130-SOGIO', 'hoc_sinh_ma_cu', 'HS1130-3', 'ma_lop_cu', '9Z30-A', 'tinh_trang_moi', 'Đang học',
    'ngay_vao_lop', '2026-03-02', 'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '10', 'gio_con_lai', '20', 'hoc_phi_con_du_dong', '0'),
  jsonb_build_object('row', 5, 'ma_ghi_danh_cu', 'GD1130-GHICHU', 'hoc_sinh_ma_cu', 'HS1130-4', 'ma_lop_cu', '9Z30-A', 'tinh_trang_moi', 'Đang học',
    'ngay_vao_lop', '2026-03-02', 'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '10', 'gio_con_lai', '20', 'hoc_phi_con_du_dong', '0'),
  jsonb_build_object('row', 6, 'ma_ghi_danh_cu', 'GD1130-DUNGTAY', 'hoc_sinh_ma_cu', 'HS1130-5', 'ma_lop_cu', '9Z30-A', 'tinh_trang_moi', 'Đang học',
    'ngay_vao_lop', '2026-03-02', 'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '10', 'gio_con_lai', '20', 'hoc_phi_con_du_dong', '0'));
insert into gr select app.import_training_records('GHI_DANH', (select j from rows1130), true, 'gd.csv');
select is((select (j ->> 'imported')::int from gr), 5, 'Năm ghi danh nền nạp được');

create temp table k (key text primary key, id uuid, order_id uuid, code text);
grant all on k to public;
select pg_temp.sudo($$insert into k select legacy_ref, id, order_id, code from app.enrollment where legacy_ref like 'GD1130-%'$$);

select isnt((select order_id from k where key = 'GD1130-HOC'), null, 'Nền: ghi danh Đang học còn tiền có đơn đầu kỳ');
select is(pg_temp.n($$select count(*) from app.enrollment_stop where enrollment_id = (select id from k where key = 'GD1130-DUNG')$$), 1::numeric,
          'Nền: ghi danh Dừng nạp có phiếu dừng do nạp sinh');
select is(pg_temp.class_size(), 4::numeric, 'Nền: sĩ số lớp 4 em đang học (em Dừng đã ra lớp)');

-- Làm cho hai em vướng luật: dòng sổ giờ phát sinh, ghi chú người dùng.
select pg_temp.sudo($$insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours, reason_code, note)
  select id, branch_id, 'DIEU_CHINH', 1, 'KHAC', 'thử' from app.enrollment where legacy_ref = 'GD1130-SOGIO'$$);
select pg_temp.sudo($$insert into app.note (entity_type, entity_id, body) select 'ENROLLMENT', id, 'ghi chú thử' from app.enrollment where legacy_ref = 'GD1130-GHICHU'$$);

-- Phiếu dừng lập tay cùng câu «Nạp dữ liệu cũ» (người khác lập, không cùng giao dịch nạp): không coi là phiếu của lần nạp.
select pg_temp.claims(pg_temp.uid('tcs'), 'aal2');
select pg_temp.sudo($$insert into app.enrollment_stop (enrollment_id, student_id, parent_id, branch_id, reason_code, note,
    hours_left, hours_paid_left, hours_cancelled, unit_price_net, balance_amount, status_code)
  select e.id, e.student_id, e.parent_id, e.branch_id, (select s.reason_code from app.enrollment_stop s where s.enrollment_id = (select id from k where key = 'GD1130-DUNG')),
         'Nạp dữ liệu cũ', 0, 0, 0, 0, 0, 'CHO_QL' from app.enrollment e where e.legacy_ref = 'GD1130-DUNGTAY'$$);
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Quyền.
select pg_temp.claims(pg_temp.uid('tcs'), 'aal2');
select throws_ok($$select app.legacy_enrollment_void_preview(array[(select id from k where key = 'GD1130-HOC')])$$, null, null,
                 'Chặn: Trưởng cơ sở không xem trước được');
select throws_ok($$select app.legacy_enrollment_void(array[(select id from k where key = 'GD1130-HOC')], 'nạp nhầm')$$, null, null,
                 'Chặn: Trưởng cơ sở không huỷ được');
select is(pg_temp.n($$select count(*) from app.enrollment where legacy_ref = 'GD1130-HOC'$$), 1::numeric, 'Trưởng cơ sở gọi bị chặn: ghi danh còn nguyên');
select throws_ok($$select app.legacy_enrollment_void_blockers((select id from k where key = 'GD1130-HOC'))$$, '42501', null,
                 'Chặn: người dùng không gọi thẳng hàm luật chặn nội bộ');
select throws_ok($$select app.legacy_enrollment_void_one((select id from k where key = 'GD1130-HOC'), 'x', '{}'::uuid[])$$, '42501', null,
                 'Chặn: người dùng không gọi thẳng hàm xoá nội bộ (bỏ qua kiểm luật)');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Xem trước.
insert into pv select app.legacy_enrollment_void_preview(array(select id from k order by key));
select is((pg_temp.pr('GD1130-HOC') ->> 'can_void')::boolean, true, 'Xem trước: ghi danh nạp chưa phát sinh gì huỷ được');
select is((pg_temp.pr('GD1130-HOC') ->> 'opening_hours')::numeric, 20::numeric, 'Xem trước: hiện giờ đầu kỳ 20');
select is((pg_temp.pr('GD1130-HOC') ->> 'opening_amount')::numeric, 4000000::numeric, 'Xem trước: hiện tiền đơn đầu kỳ');
select is(pg_temp.pr('GD1130-HOC') ->> 'order_code', (select code from app.sales_order where id = (select order_id from k where key = 'GD1130-HOC')),
          'Xem trước: hiện mã đơn đầu kỳ sẽ xoá cùng');
select is((pg_temp.pr('GD1130-SOGIO') -> 'blockers' -> 0 ->> 'code'), 'SO_GIO_PHAT_SINH', 'Chặn (xem trước): sổ giờ có dòng phát sinh sau nạp');
select is((pg_temp.pr('GD1130-GHICHU') -> 'blockers' -> 0 ->> 'code'), 'CO_GHI_CHU', 'Chặn (xem trước): đã có ghi chú người dùng');
select is((pg_temp.pr('GD1130-DUNGTAY') -> 'blockers' -> 0 ->> 'code'), 'CO_DUNG_HOC',
          'Chặn (xem trước): phiếu dừng lập tay cùng câu «Nạp dữ liệu cũ» không phải phiếu của lần nạp');
select is((select (j ->> 'can_void_all')::boolean from pv), false, 'Xem trước: lô có em vướng thì can_void_all = false');
select is(pg_temp.n($$select count(*) from app.enrollment where legacy_ref like 'GD1130-%'$$), 5::numeric, 'Xem trước không ghi gì');

-- Lý do, danh sách rỗng.
select throws_ok($$select app.legacy_enrollment_void(array[(select id from k where key = 'GD1130-HOC')], '  ')$$, null, null,
                 'Chặn: thiếu lý do');
select throws_ok($$select app.legacy_enrollment_void('{}'::uuid[], 'nạp nhầm')$$, null, null, 'Chặn: chưa chọn ghi danh nào');

-- Cả lô hoặc không gì: một em vướng thì không em nào bị huỷ; thông báo không có tên học sinh.
create temp table err (msg text);
grant all on err to public;
do $$ begin
  perform app.legacy_enrollment_void(array(select id from k where key in ('GD1130-HOC', 'GD1130-SOGIO')), 'nạp nhầm');
exception when others then insert into err values (sqlerrm);
end $$;
select ok((select msg from err) like '%' || (select code from k where key = 'GD1130-SOGIO') || '%', 'Chặn cả lô: lỗi nêu mã ghi danh vướng');
select ok((select msg from err) not like '%Em Giả%', 'Lỗi không có tên học sinh');
select is(pg_temp.n($$select count(*) from app.enrollment where legacy_ref = 'GD1130-HOC'$$), 1::numeric, 'Chặn cả lô: em không vướng vẫn còn nguyên');

-- Làm thật: hai em huỷ được.
create temp table res (j jsonb);
grant all on res to public;
insert into res select app.legacy_enrollment_void(array(select id from k where key in ('GD1130-HOC', 'GD1130-DUNG')), 'Nạp nhầm dòng 2, 3 của tệp thử');
select is(jsonb_array_length((select j -> 'voided' from res)), 2, 'Đúng: huỷ hai ghi danh');
select is(pg_temp.n($$select count(*) from app.enrollment where legacy_ref in ('GD1130-HOC', 'GD1130-DUNG')$$), 0::numeric, 'Đúng: ghi danh không còn');
select is(pg_temp.n($$select count(*) from app.enrollment_class where enrollment_id in (select id from k where key in ('GD1130-HOC', 'GD1130-DUNG'))$$),
          0::numeric, 'Đúng: dòng xếp lớp không còn');
select is(pg_temp.n($$select count(*) from app.hour_ledger where enrollment_id in (select id from k where key in ('GD1130-HOC', 'GD1130-DUNG'))$$),
          0::numeric, 'Đúng: số dư giờ đầu kỳ không còn');
select is(pg_temp.n($$select count(*) from app.sales_order where id = (select order_id from k where key = 'GD1130-HOC')$$), 0::numeric,
          'Đúng: đơn đầu kỳ (số dư tiền đầu kỳ) không còn');
select is(pg_temp.n($$select count(*) from app.sales_order_line where order_id = (select order_id from k where key = 'GD1130-HOC')$$), 0::numeric,
          'Đúng: dòng đơn đầu kỳ không còn');
select is(pg_temp.n($$select count(*) from app.enrollment_stop where enrollment_id = (select id from k where key = 'GD1130-DUNG')$$), 0::numeric,
          'Đúng: phiếu dừng do nạp sinh không còn, không sinh phiếu dừng mới');
select is(pg_temp.n($$select count(*) from app.legacy_enrollment_check where enrollment_id in (select id from k where key in ('GD1130-HOC', 'GD1130-DUNG'))$$),
          0::numeric, 'Đúng: dòng đối chiếu file cũ không còn');
select is(pg_temp.n($$select count(*) from app.refund_request where enrollment_id in (select id from k)$$), 0::numeric, 'Không sinh tiền hoàn');
select is(pg_temp.class_size(), 3::numeric, 'Đúng: sĩ số lớp về như chưa nạp em Đang học (4 → 3)');
select is(pg_temp.n($$select count(*) from app.student where legacy_ref in ('HS1130-1', 'HS1130-2')$$), 2::numeric, 'Học sinh giữ nguyên');

-- Nhật ký.
select is(pg_temp.n($$select count(*) from app.legacy_enrollment_void_log where enrollment_id in (select id from k)$$), 2::numeric,
          'Nhật ký: mỗi ghi danh huỷ một dòng');
select isnt(pg_temp.t($$select order_code from app.legacy_enrollment_void_log where enrollment_id = (select id from k where key = 'GD1130-HOC')$$), null,
            'Nhật ký: ghi mã đơn đầu kỳ đã bỏ (trống số DH)');
select is(pg_temp.t($$select enrollment_code from app.legacy_enrollment_void_log where enrollment_id = (select id from k where key = 'GD1130-HOC')$$),
          (select code from k where key = 'GD1130-HOC'), 'Nhật ký: ghi mã ghi danh đã bỏ (trống số GD)');
select is((select count(*)::int from app.legacy_enrollment_void_log where enrollment_id in (select id from k)), 2, 'Quản trị đọc được nhật ký');
select ok(pg_temp.n($$select count(*) from app.audit_log where action = 'D' and record_id = (select id from k where key = 'GD1130-HOC')
                      and changes ->> 'reason' like 'Huỷ ghi danh nạp nhầm:%'$$) = 1, 'audit_log giữ bản chụp dòng ghi danh đã xoá kèm lý do');
select pg_temp.claims(pg_temp.uid('tcs'), 'aal2');
select is((select count(*)::int from app.legacy_enrollment_void_log), 0, 'Chặn: Trưởng cơ sở không đọc nhật ký (có tên học sinh)');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Nạp lại cùng dòng: tạo ghi danh mới như chưa từng nạp.
delete from gr;
insert into gr select app.import_training_records('GHI_DANH', jsonb_build_array((select j -> 0 from rows1130)), true, 'gd.csv');
select is((select (j ->> 'imported')::int from gr), 1, 'Nạp lại cùng mã cũ sau khi huỷ: nạp được');
select isnt(pg_temp.eid('GD1130-HOC'), (select id from k where key = 'GD1130-HOC'), 'Nạp lại: ghi danh mới, không dùng lại dòng đã xoá');
select is(pg_temp.class_size(), 4::numeric, 'Nạp lại: sĩ số lớp về 4');

select * from finish();
rollback;
