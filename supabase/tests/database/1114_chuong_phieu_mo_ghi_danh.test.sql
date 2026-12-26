-- Mig 1114 (Chat 17:29 25/12, cách a): chuông của phiếu Hoàn phí, Dừng học, Bảo lưu, Chuyển lớp mở hồ sơ ghi danh.
-- Thử bằng phiếu Bảo lưu (cùng một đường cho bốn loại: app.notification_enrollment_of và cột enrollment_id). Dữ liệu giả, mã lớp giả 9Z14.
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
create function pg_temp.line(p_res jsonb, p_row integer, p_key text) returns text language sql as
  $$ select r ->> p_key from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
create function pg_temp.n(p_sql text) returns numeric language plpgsql security definer as $$ declare v numeric; begin execute p_sql into v; return v; end $$;
create function pg_temp.t(p_sql text) returns text language plpgsql security definer as $$ declare v text; begin execute p_sql into v; return v; end $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('gv'), ('ph');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@chuong1114.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@chuong1114.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'gv' then 'TEACHER' when 'ph' then 'PARENT' else 'ADMIN' end from u;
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

select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH1114-1","ho_ten":"Phụ huynh giả","sdt":"0900111401","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS1114-1","ho_ten":"Em Giả Một","ngay_sinh":"2011-01-01","sdt_ph":"0900111401","khoi":"9","co_so":"CS5"},
 {"row":3,"ma_cu":"HS1114-2","ho_ten":"Em Giả Hai","ngay_sinh":"2011-01-01","sdt_ph":"0900111401","khoi":"9","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '2', 'Học sinh nền nạp được');

create function pg_temp.lop(p_n integer, p_ref text, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_lop_cu', p_ref, 'loai_lop', 'Lớp riêng', 'mon', 'Toán', 'khoi', '9', 'lich_hoc', 'Thứ 2 (18h00-19h30)',
    'ngay_khai_giang', '2026-03-02', 'tinh_trang', 'Kết thúc', 'co_so', 'CS5', 'so_buoi', '0', 'so_buoi_da_hoc', '20', 'nam_hoc', '2627') || p_over $$;
create function pg_temp.c(p_ref text) returns app.class language sql security definer as $$ select * from app.class where legacy_ref = p_ref $$;
create function pg_temp.e(p_ref text) returns app.enrollment language sql security definer as $$ select * from app.enrollment where legacy_ref = p_ref $$;
create function pg_temp.unknown(p_ref text) returns boolean language sql security definer as
  $$ select k.hours_unknown from app.legacy_enrollment_check k join app.enrollment e on e.id = k.enrollment_id where e.legacy_ref = p_ref $$;
grant execute on all functions in schema pg_temp to public;

-- Hàm phụ tạo dưới vai chủ (postgres) để security definer ghi được sổ giờ.
reset role;
create function pg_temp.ln(p_ref text) returns app.sales_order_line language sql security definer as
  $$ select l.* from app.sales_order_line l join app.enrollment e on e.order_line_id = l.id where e.legacy_ref = p_ref $$;
create function pg_temp.orders(p_ref text) returns integer language sql security definer as
  $$ select count(*)::integer from app.sales_order o where o.is_opening and o.legacy_ref = p_ref $$;
create function pg_temp.adjust(p_ref text, p_hours numeric) returns void language sql security definer as $$
  insert into app.hour_ledger (enrollment_id, branch_id, entry_type, hours, reason_code, note)
  select e.id, e.branch_id, 'DIEU_CHINH', p_hours,
         (select code from app.catalog_item where catalog_code = 'HOURS_ADJUST_REASON' and is_active order by sort_order limit 1), 'Thử 1114'
    from app.enrollment e where e.legacy_ref = p_ref $$;
grant execute on all functions in schema pg_temp to public;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Lớp nền đang chạy (Chờ xếp lớp nạp vào mã lớp này nhưng chưa có dòng xếp lớp).
select is((select app.import_training_records('LOP', jsonb_build_array(jsonb_build_object('row', 2, 'ma_lop_cu', '9Z14-CHAY', 'loai_lop', 'Lớp riêng',
  'mon', 'Toán', 'khoi', '9', 'lich_hoc', 'Thứ 2 (18h00-19h30)', 'ngay_khai_giang', '2026-03-02', 'tinh_trang', 'Đang chạy', 'co_so', 'CS5',
  'so_buoi', '20', 'so_buoi_da_hoc', '0', 'nam_hoc', '2627')), true, 'lop.csv') ->> 'imported'), '1', 'Lớp nền nạp được');

create function pg_temp.gd(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'hoc_sinh_ma_cu', 'HS1114-1', 'ma_lop_cu', '9Z14-CHAY', 'tinh_trang_moi', 'Chờ xếp lớp',
    'thoi_luong_buoi', '1.5', 'gio_du_kien', '', 'gio_da_hoc', '', 'gio_con_lai', '', 'hoc_phi_con_du_dong', '0') || p_over $$;
grant execute on all functions in schema pg_temp to public;
reset role;
select app.import_training_records('GHI_DANH', jsonb_build_array(
  pg_temp.gd(2, '{"ma_ghi_danh_cu":"GD1114-A","tinh_trang_moi":"Đang học","ngay_vao_lop":"2026-03-02","gio_du_kien":"20","gio_da_hoc":"5","gio_con_lai":"15"}')
), true, 'gd.csv') is not null;

-- Phiếu bảo lưu chờ duyệt, người tạo là gv (người duyệt khác người tạo nên kết quả duyệt có báo). Mỗi ghi danh chỉ một phiếu mở,
-- nên phiếu thứ hai tạo sau khi phiếu đầu bị từ chối: đúng ca khoá không giữ id phiếu sẽ chặn mất thông báo của phiếu sau.
create temp table hold (key text primary key, id uuid not null default gen_random_uuid());
insert into hold (key) values ('h1'), ('h2');
create function pg_temp.hid(p_key text) returns uuid language sql stable as $$ select id from hold where key = p_key $$;
create function pg_temp.enr() returns uuid language sql stable security definer as $$ select id from app.enrollment where legacy_ref = 'GD1114-A' $$;
create function pg_temp.new_hold(p_key text) returns void language sql as $$
  insert into app.enrollment_hold (id, enrollment_id, student_id, branch_id, kind_code, reason_code, status_code, created_by)
  select pg_temp.hid(p_key), e.id, e.student_id, e.branch_id, 'MOI',
         (select code from app.catalog_item where catalog_code = 'HOLD_REASON' and is_active order by sort_order limit 1), 'CHO_DUYET', pg_temp.uid('gv')
    from app.enrollment e where e.legacy_ref = 'GD1114-A' $$;
/* Trigger điền người tạo theo người đăng nhập: tạo phiếu dưới tên gv, rồi trở lại admin (người duyệt). */
create function pg_temp.new_hold_as_gv(p_key text) returns void language plpgsql as $$
begin
  perform pg_temp.claims(pg_temp.uid('gv'), 'aal1');
  perform pg_temp.new_hold(p_key);
  perform pg_temp.claims(pg_temp.uid('admin'), 'aal2');
end $$;
create function pg_temp.cnt(p_key text, p_kind text, p_unread boolean default false) returns integer language sql stable as $$
  select count(*)::int from app.notification where user_id = pg_temp.uid(p_key) and kind = p_kind and ref_kind = 'BAO_LUU'
     and (not p_unread or read_at is null) $$;
grant execute on all functions in schema pg_temp to public;
select pg_temp.new_hold_as_gv('h1');

-- ================= CHO_DUYET =================
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select app.notification_generate_mine();
select is(pg_temp.cnt('admin', 'CHO_DUYET'), 1, 'Chờ duyệt: phiếu bảo lưu chờ duyệt ra một thông báo');
select is((select entity_type || ':' || entity_id::text from app.notification where user_id = pg_temp.uid('admin') and kind = 'CHO_DUYET' and ref_kind = 'BAO_LUU'),
          'ENROLLMENT:' || pg_temp.enr()::text, 'Chờ duyệt: gắn entity ENROLLMENT là ghi danh của phiếu (mở hồ sơ ghi danh)');
select is((select ref_key from app.notification where user_id = pg_temp.uid('admin') and kind = 'CHO_DUYET' and ref_kind = 'BAO_LUU'),
          'BAO_LUU:1:' || pg_temp.hid('h1')::text, 'Chờ duyệt: khoá «loại:cấp:id phiếu»');
select app.notification_generate_mine();
select is(pg_temp.cnt('admin', 'CHO_DUYET', true), 1, 'Chờ duyệt: sinh lại không tạo thêm, không tự đánh dấu đã đọc khi phiếu còn chờ');

-- ================= KET_QUA_DUYET; phiếu thứ hai cùng ghi danh =================
update app.enrollment_hold set status_code = 'TU_CHOI' where id = pg_temp.hid('h1');
select is((select count(*)::int from app.notification where user_id = pg_temp.uid('gv') and kind = 'KET_QUA_DUYET'
             and entity_type = 'ENROLLMENT' and entity_id = pg_temp.enr() and ref_kind = 'BAO_LUU'), 1,
          'Kết quả duyệt: phiếu bảo lưu bị từ chối báo người tạo, gắn ghi danh');
select ok((select ref_key from app.notification where user_id = pg_temp.uid('gv') and kind = 'KET_QUA_DUYET') like 'TU_CHOI:' || pg_temp.hid('h1')::text || ':%',
          'Kết quả duyệt: khoá giữ id phiếu');
select app.notification_generate_mine();
select is(pg_temp.cnt('admin', 'CHO_DUYET', true), 0, 'Chờ duyệt: phiếu đã có kết quả thì tự hết nhắc (khoá mới vẫn khớp)');

select pg_temp.new_hold_as_gv('h2');
select app.notification_generate_mine();
select is(pg_temp.cnt('admin', 'CHO_DUYET', true), 1, 'Chờ duyệt: phiếu thứ hai cùng ghi danh vẫn ra thông báo mới (khoá giữ id phiếu)');
select is(pg_temp.cnt('admin', 'CHO_DUYET'), 2, 'Chờ duyệt: hai phiếu cùng ghi danh là hai thông báo');
update app.enrollment_hold set status_code = 'TU_CHOI' where id = pg_temp.hid('h2');
select is(pg_temp.cnt('gv', 'KET_QUA_DUYET'), 2, 'Kết quả duyệt: hai phiếu cùng ghi danh, cùng giao dịch vẫn ra hai thông báo');

-- ================= Loại khác giữ như 1106 =================
select is(app.notification_enrollment_of('DON_HANG', pg_temp.enr()), null::uuid, 'Đơn hàng, phiếu thu, lớp: không đổi sang ghi danh');

-- ================= L3: không có quyền xem ghi danh thì chỉ có tiêu đề =================
/* Mọi vai nhân viên đều có Ghi danh · Xem trong ma trận mẫu; bài tắt tạm quyền này của Giáo viên trong giao dịch thử (rollback là mất). */
reset role;
update app.permission set is_active = false where role_code = 'TEACHER' and module_code = 'ENROLLMENT' and action_code = 'XEM';
insert into app.notification (user_id, kind, title, entity_type, entity_id, ref_key, ref_kind)
values (pg_temp.uid('gv'), 'KET_QUA_DUYET', 'Phiếu bảo lưu thử', 'ENROLLMENT', pg_temp.enr(), 'THU:1114', 'BAO_LUU'),
       (pg_temp.uid('admin'), 'KET_QUA_DUYET', 'Phiếu bảo lưu thử', 'ENROLLMENT', pg_temp.enr(), 'THU:1114', 'BAO_LUU');
set local role authenticated;
select pg_temp.claims(pg_temp.uid('gv'), 'aal1');
select is((select r -> 'entity_type' from jsonb_array_elements(app.list_my_notifications() -> 'rows') r where r ->> 'title' = 'Phiếu bảo lưu thử'),
          'null'::jsonb, 'Không có quyền Ghi danh · Xem: danh sách không trả entity_type');
select is((select r -> 'entity_id' from jsonb_array_elements(app.list_my_notifications() -> 'rows') r where r ->> 'title' = 'Phiếu bảo lưu thử'),
          'null'::jsonb, 'Không có quyền Ghi danh · Xem: danh sách không trả entity_id');
select is((select r ->> 'ref_kind' from jsonb_array_elements(app.list_my_notifications() -> 'rows') r where r ->> 'title' = 'Phiếu bảo lưu thử'),
          'BAO_LUU', 'Không có quyền: vẫn nhận thông báo (tiêu đề, loại phiếu)');
select is((select r -> 'entity_id' from jsonb_array_elements(app.notification_poll(now() - interval '1 day') -> 'items') r
             where r ->> 'title' = 'Phiếu bảo lưu thử'), 'null'::jsonb, 'Không có quyền: chuông (poll) không trả entity_id');
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');
select is((select r ->> 'entity_type' from jsonb_array_elements(app.list_my_notifications() -> 'rows') r where r ->> 'title' = 'Phiếu bảo lưu thử'),
          'ENROLLMENT', 'Có quyền: danh sách trả entity ENROLLMENT');
select is((select (r ->> 'entity_id')::uuid from jsonb_array_elements(app.notification_poll(now() - interval '1 day') -> 'items') r
             where r ->> 'title' = 'Phiếu bảo lưu thử'), pg_temp.enr(), 'Có quyền: chuông trả ghi danh để mở');

select * from finish();
rollback;
