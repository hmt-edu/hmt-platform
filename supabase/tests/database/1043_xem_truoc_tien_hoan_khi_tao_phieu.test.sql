-- Mig 1043 (Soi UX CSKH dòng 36): app.preview_refund_task xem trước tiền hoàn khi tạo phiếu Hoàn học phí.
-- Dựng nền như bài 814 (ghi danh đầu kỳ có tiền còn dư). Dữ liệu giả.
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
insert into u (key) values ('admin'), ('qlcs5'), ('qlcs1'), ('gv5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@p1043.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@p1043.hoamatoan.invalid', (select id from app.branch where code = case when u.key = 'qlcs1' then 'CS1' else 'CS5' end), false from u;
insert into app.user_role (user_id, role_code)
select id, case key when 'admin' then 'ADMIN' when 'gv5' then 'TEACHER' else 'BRANCH_MANAGER' end from u;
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
select is((select app.import_records('PHU_HUYNH', '[{"row":2,"ma_cu":"PH1043-1","ho_ten":"Phụ huynh giả","sdt":"0900104301","co_so":"CS5"}]'::jsonb, true, 'ph.csv')
          ->> 'imported'), '1', 'Phụ huynh nền nạp được');
select is((select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"HS1043-1","ho_ten":"Em Giả Một","ngay_sinh":"2014-01-01","sdt_ph":"0900104301","khoi":"6","co_so":"CS5"},
 {"row":3,"ma_cu":"HS1043-2","ho_ten":"Em Giả Hai","ngay_sinh":"2013-01-01","sdt_ph":"0900104301","khoi":"7","co_so":"CS5"}]'::jsonb, true, 'hs.csv')
          ->> 'imported'), '2', 'Học sinh nền nạp được');
select is((select app.import_training_records('LOP', '[
 {"row":2,"ma_lop_cu":"L1043-A","loai_lop":"Lớp chung","mon":"Toán","khoi":"6","lich_hoc":"Thứ 2 (18h00-19h30)","ngay_khai_giang":"2026-07-18","tinh_trang":"Đang chạy","co_so":"CS5","phan_loai":"CB","trinh_do":"A","so_buoi":"10","nam_hoc":"2627"},
 {"row":3,"ma_lop_cu":"L1043-DONG","loai_lop":"Lớp chung","mon":"Toán","khoi":"6","lich_hoc":"Thứ 2 (18h00-19h30)","ngay_khai_giang":"2026-07-18","tinh_trang":"Đã đóng","co_so":"CS5","phan_loai":"CB","trinh_do":"A","so_buoi":"0","nam_hoc":"2627"}]'::jsonb, true, 'lop.csv')
          ->> 'imported'), '1', 'Lớp nền: lớp mở nạp, lớp đóng không nạp');

create function pg_temp.gd(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'hoc_sinh_ma_cu', 'HS1043-1', 'ma_lop_cu', 'L1043-A', 'tinh_trang_moi', 'Đang học', 'ngay_vao_lop', '2026-08-01',
    'thoi_luong_buoi', '1.5', 'gio_du_kien', '30', 'gio_da_hoc', '12', 'gio_con_lai', '18', 'hoc_phi_con_du_dong', '1800000') || p_over $$;
grant execute on function pg_temp.gd(integer, jsonb) to public;
create temp table gd (j jsonb);
grant all on gd to public;
insert into gd select app.import_training_records('GHI_DANH', jsonb_build_array(
  pg_temp.gd(2, '{"ma_ghi_danh_cu":"GD1043-1"}'),
  pg_temp.gd(3, '{"ma_ghi_danh_cu":"GD1043-THIEU","hoc_phi_con_du_dong":""}'),
  pg_temp.gd(4, '{"ma_ghi_danh_cu":"GD1043-AM","hoc_phi_con_du_dong":"-1"}'),
  pg_temp.gd(5, '{"ma_ghi_danh_cu":"GD1043-HETGIO","gio_du_kien":"12","gio_con_lai":"0","hoc_phi_con_du_dong":"500000"}'),
  pg_temp.gd(6, '{"ma_ghi_danh_cu":"GD1043-XONG","gio_du_kien":"12","gio_con_lai":"0","hoc_phi_con_du_dong":"0"}'),
  pg_temp.gd(7, '{"hoc_sinh_ma_cu":"HS1043-2","ma_lop_cu":"L1043-DONG","ma_ghi_danh_cu":"GD1043-DONG","hoc_phi_con_du_dong":"900000","gio_du_kien":"21","gio_con_lai":"9"}')),
  true, 'gd.csv');

select is((select (j ->> 'imported') from gd), '3', 'Nền: ghi danh nạp (GD1043-1 có đơn đầu kỳ, XONG không có đơn, DONG của em khác)');

-- Ticket Đề nghị của em một ở CS5 (chèn bằng quyền chủ).
reset role;
insert into app.ticket (code, ticket_type, branch_id, title, description, channel_code, category_code, priority_code, status_code,
                        parent_id, student_id, response_due_at, resolve_due_at)
select 'TK1043', 'DN', b.id, 'Đề nghị giả hoàn phí', 'Giả', 'X',
       (select c.code from app.ticket_category c where c.business_type = 'HOAN_PHI' order by c.code limit 1), 'THUONG', 'DANG_XU_LY',
       (select s.parent_id from app.student s where s.legacy_ref = 'HS1043-1'), (select s.id from app.student s where s.legacy_ref = 'HS1043-1'),
       now() + interval '2 days', now() + interval '2 days'
  from app.branch b where b.code = 'CS5';
create function pg_temp.tk() returns uuid language sql stable security definer as $$ select id from app.ticket where code = 'TK1043' $$;
create function pg_temp.en(p_ref text) returns uuid language sql stable security definer as $$ select id from app.enrollment where legacy_ref = p_ref $$;
create function pg_temp.pv(p_enr text, p_kind text, p_hours numeric default null) returns jsonb language sql as $$
  select app.preview_refund_task(pg_temp.tk(), pg_temp.en(p_enr), p_kind, p_hours) $$;
grant execute on all functions in schema pg_temp to public;
set local role authenticated;

-- ================= Luật R-TIEN-28: số tiền do đúng app.compute_refund tính =================
select pg_temp.claims(pg_temp.uid('qlcs5'), 'aal1');
select is((pg_temp.pv('GD1043-1', 'TOAN_BO') ->> 'refund_amount')::bigint,
          (pg_temp.j($$select app.compute_refund(pg_temp.en('GD1043-1'), 'TOAN_BO')$$) ->> 'refund_amount')::bigint,
          'Hoàn toàn bộ: số hoàn xem trước bằng đúng app.compute_refund');
select ok((pg_temp.pv('GD1043-1', 'TOAN_BO') ->> 'refund_amount')::bigint > 0, 'Hoàn toàn bộ: có số tiền hoàn (lớn hơn 0)');
select is((pg_temp.pv('GD1043-1', 'MOT_PHAN', 5) ->> 'refund_amount')::bigint,
          (pg_temp.j($$select app.compute_refund(pg_temp.en('GD1043-1'), 'MOT_PHAN', 5)$$) ->> 'refund_amount')::bigint,
          'Hoàn một phần 5 giờ: số hoàn xem trước bằng đúng app.compute_refund');
select is(pg_temp.pv('GD1043-1', 'MOT_PHAN', 5) ->> 'hours_refund', '5', 'Hoàn một phần: trả số giờ hoàn');
select is((pg_temp.pv('GD1043-1', 'TOAN_BO') ->> 'paid_amount')::bigint - (pg_temp.pv('GD1043-1', 'TOAN_BO') ->> 'used_amount')::bigint
            - (pg_temp.pv('GD1043-1', 'TOAN_BO') ->> 'prior_refund_amount')::bigint,
          (pg_temp.pv('GD1043-1', 'TOAN_BO') ->> 'base_amount')::bigint,
          'Bảng cộng khớp: đã đóng − giờ đã học − đã hoàn trước = còn lại trước phí');

-- ================= Lỗi nghiệp vụ trả về mã và câu, không làm hỏng hộp thoại =================
select is(pg_temp.pv('GD1043-1', 'MOT_PHAN', 999) ->> 'refund_error', 'HMT_HOAN_PHI_GIO_SAI', 'Giờ hoàn quá giờ còn lại: trả mã lỗi');
select ok(pg_temp.pv('GD1043-1', 'MOT_PHAN', 999) ->> 'refund_error_message' like 'Giờ hoàn phải lớn hơn 0%', 'Giờ hoàn sai: trả câu tiếng Việt của hàm tính tiền');
select ok(pg_temp.pv('GD1043-1', 'MOT_PHAN', 999) -> 'refund_amount' = 'null'::jsonb, 'Giờ hoàn sai: không có số hoàn');
select is(pg_temp.pv('GD1043-XONG', 'TOAN_BO') ->> 'refund_error', 'HMT_HOAN_PHI_KHONG_CO_DON',
          'Ghi danh không có dòng đơn: báo thiếu giá ngay khi chọn ghi danh (không chờ bấm Tạo)');

-- ================= Luật phạm vi và quyền =================
select is(pg_temp.err($$select pg_temp.pv('GD1043-DONG', 'TOAN_BO')$$), 'HMT_PHIEU_DU_LIEU_SAI', 'Chặn: ghi danh của em khác, không gắn với ticket');
select pg_temp.claims(pg_temp.uid('qlcs1'), 'aal1');
select isnt(pg_temp.err($$select pg_temp.pv('GD1043-1', 'TOAN_BO')$$), 'KHONG_LOI', 'Chặn: Trưởng cơ sở khác (CS1) không xem tiền hoàn ticket CS5');
select pg_temp.claims(pg_temp.uid('gv5'), 'aal1');
select is(pg_temp.err($$select pg_temp.pv('GD1043-1', 'TOAN_BO')$$), 'HMT_KHONG_CO_QUYEN', 'Chặn: người chỉ là giáo viên (R-GV-25)');
select pg_temp.claims(pg_temp.uid('qlcs5'), 'aal1');
select isnt(pg_temp.err($$select app.preview_refund_task(gen_random_uuid(), pg_temp.en('GD1043-1'), 'TOAN_BO')$$), 'KHONG_LOI', 'Chặn: ticket không có');

-- ================= Chỉ đọc =================
reset role;
select is((select provolatile::text from pg_proc where oid = 'app.preview_refund_task(uuid, uuid, text, numeric)'::regprocedure), 's',
          'Hàm chỉ đọc (stable), không ghi gì');
select ok(not has_function_privilege('anon', 'app.preview_refund_task(uuid, uuid, text, numeric)', 'execute'), 'Khách chưa đăng nhập không gọi được');

select * from finish();
rollback;
