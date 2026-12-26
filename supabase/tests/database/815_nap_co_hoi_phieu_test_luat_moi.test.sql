-- Code C (migration 815, KHO 3.5): nạp Cơ hội và Phiếu test theo luật hiện hành (anh chốt 08/12/2026). Dữ liệu giả.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();
-- Mig 1115 (C3): người dùng không còn đọc thẳng student_test.legacy_ref, search_text. Bài này soát dữ liệu bằng hai cột đó nên cấp lại
-- trong giao dịch của bài (rollback là mất). Quyền thật kiểm ở bài 1115.
grant select (legacy_ref, search_text) on app.student_test to authenticated;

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
create function pg_temp.st(p_res jsonb, p_row integer) returns text language sql as
  $$ select r ->> 'status' from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
create function pg_temp.msg(p_res jsonb, p_row integer) returns text language sql as
  $$ select r ->> 'message' from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
create function pg_temp.line(p_res jsonb, p_row integer, p_key text) returns text language sql as
  $$ select r ->> p_key from jsonb_array_elements(p_res -> 'rows') r where (r ->> 'row')::integer = p_row $$;
create function pg_temp.opp(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_cu', '09008150' || lpad(p_n::text, 2, '0'), 'ngay_tao', '2026-09-15', 'ho_ten_ph', 'Phụ huynh giả ' || p_n,
    'sdt_ph', '09008150' || lpad(p_n::text, 2, '0'), 'danh_sach_em', 'Em Một', 'nam_sinh', '2013', 'khoi', '7', 'nhu_cau', 'Học Toán',
    'nguon_goc', 'Marketing', 'nguon', 'Facebook Ads', 'medium', 'Facebook Ads: Inbox', 'co_so', 'CS5', 'nguoi_phu_trach', 'sale.cs5.n815',
    'tinh_trang_cu', 'Đã hẹn test', 'giai_doan', 'L2') || p_over $$;
create function pg_temp.pt(p_n integer, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'ma_cu', 'PT815-' || p_n, 'sdt_ph', '09008150' || lpad(p_n::text, 2, '0'),
    'ngay_test', '2026-09-14', 'gio_test', '17:30', 'ho_ten_hs', 'Em Một', 'khoi', '7', 'diem', '7,5', 'trang_thai_phieu', 'Hoàn thành') || p_over $$;
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('sale5'), ('sale5b'), ('gv5');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap815.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password, legacy_ref)
select u.id, 'Giả ' || u.key, u.key || '@nap815.hoamatoan.invalid', (select id from app.branch where code = 'CS5'), false,
       case u.key when 'sale5' then 'sale.cs5.n815' end from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' when 'gv5' then 'TEACHER' else 'SALES' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
-- sale5b chỉ có tên đăng nhập hiện tại (không có mã cũ); gv5 có mã nhân viên cũ (mig 812).
select pg_temp.sudo($$update app.user_account set username = 'sale.moi.n815' where id = (select id from pg_temp.u where key = 'sale5b')$$);
select pg_temp.sudo($$update app.user_account set legacy_staff_code = 'GVCU-815' where id = (select id from pg_temp.u where key = 'gv5')$$);

set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- ================= Cơ hội =================
create temp table co (j jsonb);
grant all on co to public;
insert into co select app.import_records('CO_HOI', jsonb_build_array(
  pg_temp.opp(1),
  pg_temp.opp(2, '{"giai_doan":"L8","nhom_con":"L8C"}'),
  pg_temp.opp(3, '{"giai_doan":"L5","nhom_con":"L5B"}'),
  pg_temp.opp(4, '{"giai_doan":"L6","nhom_con":"L6A"}'),
  pg_temp.opp(5, '{"nguon_goc":"","nguon":"Cold Call","medium":"Flyer"}'),
  pg_temp.opp(6, '{"nguoi_phu_trach":"sale.moi.n815"}'),
  pg_temp.opp(7, '{"giai_doan":"L6"}'),
  pg_temp.opp(8, '{"nguon_goc":"chữ tự do","nguon":"Event","medium":"Indoor"}')), true, 'co.csv');
select is((select (j ->> 'imported') || '/' || (j ->> 'errors') from co), '8/0', 'Cơ hội: cả 8 dòng nạp được');
select is((select count(*)::int from app.opportunity where legacy_ref like '09008150%' and lead_id is null), 8,
          'Không tạo lead gốc: cơ hội nạp là «tạo trực tiếp» (anh chốt 08/12 16:40)');
select is((select count(*)::int from app.lead where legacy_ref like '09008150%'), 0, 'Không có lead nào mang mã cũ của cơ hội');
select is((select stage_code || '/' || substage_code from app.opportunity where legacy_ref = '0900815002'), 'L8/L8A',
          'L8: nhóm con theo tiến độ đơn (chưa có đơn là L8A), không nhận L8C từ file (mig 789)');
select ok((select n.body from app.note n join app.opportunity o on o.id = n.entity_id where o.legacy_ref = '0900815002') like '%Nhóm con cũ: L8C%',
          'Nhóm con cũ của file vào ghi chú');
-- Mig 1044 thay câu 5 của mig 815: L5, L6 chưa có phiếu test thì giữ nhóm con của file (bài 1044 kiểm chi tiết).
select is((select stage_code || '/' || substage_code from app.opportunity where legacy_ref = '0900815003'), 'L5/L5B',
          'L5 chưa có phiếu: giữ nhóm con của file (mig 1044)');
select is((select substage_code from app.opportunity where legacy_ref = '0900815004'), 'L6A',
          'L6 chưa có phiếu nạp: giữ L6A của file (mig 1044); nạp phiếu hoàn thành sau thì thành L6B');
select is((select source_type_code || '/' || source_code from app.opportunity where legacy_ref = '0900815005'), 'TELEMARKETING/' ||
          (select code from app.catalog_item where catalog_code = 'SOURCE' and name = 'Cold Call'), 'Loại nguồn trống: suy từ mục cha của nguồn (Telemarketing)');
select is((select source_type_code from app.opportunity where legacy_ref = '0900815008'), 'EVENT', 'Loại nguồn chữ tự do: suy từ mục cha của nguồn (Event)');
select is((select owner_id from app.opportunity where legacy_ref = '0900815006'), pg_temp.uid('sale5b'), 'Người phụ trách tra được theo tên đăng nhập hiện tại');
select ok((select n.body from app.note n join app.opportunity o on o.id = n.entity_id where o.legacy_ref = '0900815001') like '%Nạp dữ liệu cũ%',
          'Ghi chú đánh dấu cơ hội nạp từ dữ liệu cũ');
select is((select count(*)::int from app.note n join app.opportunity o on o.id = n.entity_id
            where o.legacy_ref like '09008150%' and n.body like '%09008150%'), 0, 'Ghi chú cơ hội nạp không chứa mã cũ (SĐT)');
select is((select app.import_records('CO_HOI', jsonb_build_array(pg_temp.opp(9, '{"nguoi_phu_trach":"khong.co.ai"}')), false, 'co.csv') -> 'rows' -> 0 ->> 'error_code'),
          'HMT_NGUOI_PHU_TRACH_SAI', 'Chặn: người phụ trách không có tài khoản');
select is((select app.import_records('CO_HOI', jsonb_build_array(pg_temp.opp(10, '{"nguon_goc":"","nguon":"Không có nguồn này"}')), false, 'co.csv') -> 'rows' -> 0 ->> 'error_code'),
          'HMT_NGUON_SAI', 'Chặn: nguồn không có trong danh mục');

-- ================= Học sinh nền cho phiếu =================
select is((select app.import_records('HOC_SINH', jsonb_build_array(
  jsonb_build_object('row', 2, 'ma_cu', 'HS815-4', 'ho_ten', 'Em Một', 'ngay_sinh', '2013-01-01', 'sdt_ph', '0900815004', 'khoi', '7', 'co_so', 'CS5'),
  jsonb_build_object('row', 3, 'ma_cu', 'HS815-7', 'ho_ten', 'Em Một', 'ngay_sinh', '2013-01-01', 'sdt_ph', '0900815007', 'khoi', '7', 'co_so', 'CS5'),
  jsonb_build_object('row', 4, 'ma_cu', 'HS815-1', 'ho_ten', 'Em Một', 'ngay_sinh', '2013-01-01', 'sdt_ph', '0900815001', 'khoi', '7', 'co_so', 'CS5')), true, 'hs.csv') ->> 'imported'),
  '3', 'Học sinh nền nạp được');

-- ================= Phiếu test =================
create temp table pt (j jsonb);
grant all on pt to public;
insert into pt select app.import_training_records('PHIEU_TEST', jsonb_build_array(
  pg_temp.pt(4, '{"cap_de":"Nâng cao","gv_cham":"GVCU-815"}'),
  pg_temp.pt(7, '{"diem":"","trang_thai_phieu":"Chờ GV chấm","gv_cham":"khong.co.gv"}'),
  pg_temp.pt(1, '{"hinh_thuc_test":"Bay trên mây"}')), true, 'pt.csv');
select is((select (j ->> 'imported') || '/' || (j ->> 'errors') from pt), '2/1', 'Phiếu test: 2 nạp, 1 lỗi');
select is((select mode_code || '/' || level_code from app.student_test where legacy_ref = 'PT815-4'), 'KHONG_RO/NANG_CAO',
          'Hình thức trống: «Không rõ (dữ liệu cũ)»; cấp đề theo danh mục (anh chốt 08/12)');
select is((select count(*)::int from app.catalog_item where code = 'KHONG_RO' and catalog_code in ('TEST_MODE', 'TEST_LEVEL') and not is_active), 2,
          'Mục «Không rõ (dữ liệu cũ)» ở trạng thái Ngừng (không chọn được ở màn)');
select is((select subject_code from app.student_test where legacy_ref = 'PT815-4'), (select code from app.catalog_item where catalog_code = 'SUBJECT' and name = 'Toán'),
          'Môn trống: Toán');
select is((select status_code from app.student_test where legacy_ref = 'PT815-4'), 'COMPLETED_LEGACY', 'Phiếu Hoàn thành có điểm: Hoàn thành (dữ liệu cũ)');
select is((select grader_id from app.student_test where legacy_ref = 'PT815-4'), pg_temp.uid('gv5'), 'Giáo viên chấm ghép theo mã nhân viên cũ');
select ok(pg_temp.line((select j from pt), 7, 'warnings') like '%Chưa ghép được giáo viên chấm%', 'Không thấy giáo viên chấm: cảnh báo, vẫn nạp');
select is(pg_temp.line((select j from pt), 1, 'error_code'), 'HMT_NAP_HINH_THUC_SAI', 'Chặn: hình thức test không có trong danh mục');
reset role;
select is((select completed from app.opportunity_test_state((select id from app.opportunity where legacy_ref = '0900815004'))), 1,
          'Phiếu Hoàn thành (dữ liệu cũ) tính là Hoàn thành (R-V2-31)');
select is((select substage_code from app.opportunity where legacy_ref = '0900815004'), 'L6B', 'L6 có phiếu hoàn thành: L6B');
select is((select substage_code from app.opportunity where legacy_ref = '0900815007'), 'L6A', 'L6 có phiếu chờ chấm, chưa phiếu nào hoàn thành: L6A (tính lại khi nạp phiếu)');

select * from finish();
rollback;
