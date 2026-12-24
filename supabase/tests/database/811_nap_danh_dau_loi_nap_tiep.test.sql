-- Code C (migration 811, KHO 3.2): «Đánh dấu lỗi rồi nạp tiếp» thay chặn cả loại (R-V2-30 sửa 08/12/2026).
-- Luật: dòng lỗi bỏ qua và đánh dấu; dòng thiếu phụ thuộc là Hoãn, lý do trỏ dòng gốc lỗi; nạp lại chỉ nạp phần còn thiếu;
-- app.import_row_result không lưu họ tên, SĐT; chỉ Admin xem. Dữ liệu giả.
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
grant execute on all functions in schema pg_temp to public;

create temp table u (key text primary key, id uuid not null default gen_random_uuid());
insert into u (key) values ('admin'), ('cskh1');
grant select on u to authenticated;
create function pg_temp.uid(p_key text) returns uuid language sql stable as $$ select id from u where key = p_key $$;
grant execute on all functions in schema pg_temp to public;
insert into auth.users (id, aud, role, email) select id, 'authenticated', 'authenticated', key || '@nap811.hoamatoan.invalid' from u;
insert into app.user_account (id, display_name, login_name, branch_id, must_change_password)
select u.id, 'Giả ' || u.key, u.key || '@nap811.hoamatoan.invalid', (select id from app.branch where code = 'CS1'), false from u;
insert into app.user_role (user_id, role_code) select id, case key when 'admin' then 'ADMIN' else 'CSKH' end from u;
update app.user_role set is_active = false where role_code = 'ADMIN' and is_active and user_id not in (select id from u);
select pg_temp.sudo($$insert into app.feature_flag (module_code, branch_id, enabled) select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS1'
  on conflict (module_code, branch_id) do update set enabled = true$$);
select pg_temp.sudo($$insert into app.parent (code, full_name, phone, branch_id, legacy_ref)
  values ('PHNAP811', 'Phụ huynh giả 811', '0900811001', (select id from app.branch where code = 'CS1'), 'PH-811-1')$$);

-- Mig 1012 (R-GV-13): người dùng không còn đọc thẳng cột mã cũ, chữ tìm của học sinh, lớp, ghi danh. Bài này soát kết quả nạp
-- bằng các cột đó nên cấp lại trong giao dịch của bài (rollback là mất). Quyền thật kiểm ở bài 1012.
grant select (legacy_ref, search_text) on app.student, app.class, app.enrollment to authenticated;
set local role authenticated;
select pg_temp.claims(pg_temp.uid('admin'), 'aal2');

-- Lớp nền.
select is((select app.import_training_records('LOP', '[{"row":2,"ma_lop_cu":"L811-A","loai_lop":"Lớp chung","mon":"Toán","khoi":"4","lich_hoc":"Thứ 7 (14h30-17h00)","ngay_khai_giang":"2026-07-18","tinh_trang":"Đang chạy","co_so":"CS1","phan_loai":"CB","trinh_do":"A","so_buoi":"20","nam_hoc":"2627"}]'::jsonb, true, 'lop.csv') ->> 'imported'),
          '1', 'Lớp nền nạp được');

-- Học sinh: dòng 2 đúng, dòng 3 khối sai (Lỗi), dòng 4 SĐT phụ huynh chưa có (Hoãn).
create temp table hs (j jsonb);
grant all on hs to public;
insert into hs select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"M811-HS1","ho_ten":"Em Giả Một","ngay_sinh":"2016-05-10","sdt_ph":"0900811001","khoi":"4","co_so":"CS1"},
 {"row":3,"ma_cu":"M811-HS2","ho_ten":"Em Giả Hai","ngay_sinh":"2016-05-10","sdt_ph":"0900811001","khoi":"13","co_so":"CS1"},
 {"row":4,"ma_cu":"M811-HS3","ho_ten":"Em Giả Ba","ngay_sinh":"2016-05-10","sdt_ph":"0900811999","khoi":"4","co_so":"CS1"}]'::jsonb, true, 'hs.csv');
select is((select (j ->> 'imported') || '/' || (j ->> 'errors') || '/' || (j ->> 'deferred') from hs), '1/1/1',
          'Học sinh: dòng đúng nạp, dòng lỗi bỏ qua, dòng chưa có phụ huynh Hoãn (không chặn cả loại)');
select is(pg_temp.line((select j from hs), 4, 'status'), 'HOAN', 'Thiếu phụ huynh theo SĐT: Hoãn');
select is((select j::text like '%0900811%' or j::text like '%Em Giả%' from hs), false, 'Kết quả không chứa SĐT hay họ tên');
select is((select j::text like '%"ref"%' from hs), false, 'Kết quả không trả khoá nội bộ ref');

-- app.import_row_result ghi đúng dòng Lỗi/Hoãn, không có họ tên, SĐT.
select is((select string_agg(row_no || ':' || status || ':' || coalesce(legacy_ref, '-'), ',' order by row_no) from app.import_row_result where kind = 'HOC_SINH'),
          '3:LOI:M811-HS2,4:HOAN:M811-HS3', 'Bảng kết quả dòng: Lỗi dòng 3 và Hoãn dòng 4, mã cũ là mã học sinh cũ');
select is((select count(*)::int from app.import_row_result where message like '%0900811%' or message like '%Em Giả%'), 0, 'Bảng kết quả dòng không lưu SĐT, họ tên');
select is((select deferred_count || '/' || error_count from app.import_log where kind = 'HOC_SINH' order by created_at desc limit 1), '1/1', 'Nhật ký lần nạp có số Hoãn, số Lỗi');

-- Ghi danh: dòng 2 đúng; dòng 3 của học sinh bị lỗi → Hoãn, lý do trỏ dòng gốc; dòng 4 mã học sinh chưa từng nạp; dòng 5 giờ âm là Lỗi thật.
create function pg_temp.gd(p_n integer, p_stu text, p_over jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('row', p_n, 'hoc_sinh_ma_cu', p_stu, 'ma_lop_cu', 'L811-A', 'tinh_trang_moi', 'Đang học', 'ngay_vao_lop', '2026-08-01',
    'thoi_luong_buoi', '2.5', 'gio_du_kien', '10', 'gio_da_hoc', '4', 'gio_con_lai', '6', 'hoc_phi_con_du_dong', '0') || p_over $$;
grant execute on function pg_temp.gd(integer, text, jsonb) to public;
create temp table gd (j jsonb);
grant all on gd to public;
insert into gd select app.import_training_records('GHI_DANH', jsonb_build_array(
  pg_temp.gd(2, 'M811-HS1'), pg_temp.gd(3, 'M811-HS2'), pg_temp.gd(4, 'M811-KHONG-CO'), pg_temp.gd(5, 'M811-HS1', '{"ma_lop_cu":"L811-KHONG","gio_con_lai":"-6"}'),
  pg_temp.gd(6, 'M811-HS1', '{"gio_du_kien":"4","gio_da_hoc":"10","gio_con_lai":"-6","ma_lop_cu":"L811-A"}')), true, 'gd.csv');
select is((select j ->> 'mode' from gd), 'NHAP', 'Ghi danh có dòng lỗi: vẫn nạp (không còn CHAN_CA_LOAI)');
select is((select (j ->> 'imported') || '/' || (j ->> 'deferred') || '/' || (j ->> 'errors') || '/' || (j ->> 'duplicates') from gd), '1/3/0/1',
          'Ghi danh: 1 nạp, 3 Hoãn (học sinh lỗi, học sinh chưa có, lớp chưa có), dòng 6 trùng mã dòng 2');
select ok(pg_temp.line((select j from gd), 3, 'message') like 'Hoãn: dòng cần có ở tab Học sinh chưa nạp được (dòng 3, lần nạp %: HMT_%',
          'Lý do Hoãn trỏ dòng gốc: tab, số dòng, lần nạp, mã lỗi và lý do gốc (không có mã cũ)');
select is(pg_temp.line((select j from gd), 4, 'message'), 'Hoãn: chưa có Học sinh tương ứng. Nạp tab Học sinh trước rồi nạp lại dòng này.',
          'Học sinh chưa từng nạp: lý do nhắc nạp tab Học sinh trước');
select ok(pg_temp.line((select j from gd), 5, 'message') like 'Hoãn: chưa có Lớp tương ứng.%', 'Lớp chưa có: Hoãn, nhắc tab Lớp');
select is((select count(*)::int from app.enrollment where legacy_ref like 'M811-%'), 1, 'Chỉ dòng đúng được ghi');

-- Lỗi thật của chính dòng vẫn là Lỗi (không bị coi là Hoãn).
select is(pg_temp.line(app.import_training_records('GHI_DANH', jsonb_build_array(
  pg_temp.gd(2, 'M811-HS1', '{"ma_lop_cu":"L811-A","hoc_sinh_ma_cu":"M811-HS1","gio_du_kien":"4","gio_da_hoc":"10","gio_con_lai":"-6"}')), false, 'gd.csv'), 2, 'status'),
          'TRUNG', 'Dòng đã nạp ra Trùng trước khi kiểm giờ (nạp lại không ghi đè)');
select pg_temp.sudo($$insert into app.student (code, parent_id, full_name, birth_year, branch_id, legacy_ref)
  values ('HS811X', (select id from app.parent where code = 'PHNAP811'), 'Học sinh giả 811 X', 2016, (select id from app.branch where code = 'CS1'), 'M811-HS9')$$);
select is(pg_temp.line(app.import_training_records('GHI_DANH', jsonb_build_array(
  pg_temp.gd(2, 'M811-HS9', '{"gio_du_kien":"4","gio_da_hoc":"10","gio_con_lai":"-5"}')), false, 'gd.csv'), 2, 'status'),
          'LOI', 'Giờ lệch (dự kiến trừ đã học): Lỗi của chính dòng, không phải Hoãn (mig 1097: giờ âm đúng phép trừ nay nạp được)');

-- Xem trước không ghi bảng kết quả dòng.
select is((select count(*)::int from app.import_row_result where kind = 'GHI_DANH'), 3, 'Chỉ lần nạp thật ghi bảng kết quả dòng (3 Hoãn), xem trước không ghi');

-- Nạp lại sau khi sửa: học sinh dòng 3 sửa khối rồi nạp lại → ghi danh Hoãn trước đó nay nạp được, dòng đã nạp ra Trùng.
select is((select app.import_records('HOC_SINH', '[{"row":3,"ma_cu":"M811-HS2","ho_ten":"Em Giả Hai","ngay_sinh":"2016-05-10","sdt_ph":"0900811001","khoi":"4","co_so":"CS1"}]'::jsonb, true, 'hs-sua.csv') ->> 'imported'),
          '1', 'Học sinh sửa xong nạp lại được');
select is((select (j ->> 'imported') || '/' || (j ->> 'duplicates') || '/' || (j ->> 'deferred')
             from (select app.import_training_records('GHI_DANH', jsonb_build_array(pg_temp.gd(2, 'M811-HS1'), pg_temp.gd(3, 'M811-HS2')), true, 'gd.csv') j) x),
          '1/1/0', 'Nạp lại ghi danh: chỉ nạp phần còn thiếu (dòng Hoãn cũ), dòng đã nạp ra Trùng');

-- Số dư: học sinh chưa có là Hoãn, dòng đúng vẫn ghi sổ.
select is((select (j ->> 'imported') || '/' || (j ->> 'deferred') from (select app.import_training_records('SO_DU', '[
  {"row":2,"hoc_sinh_ma_cu":"M811-HS1","cong_no_phai_thu_dong":"100000","tien_thu_thua_dong":"0"},
  {"row":3,"hoc_sinh_ma_cu":"M811-HS3","cong_no_phai_thu_dong":"100000","tien_thu_thua_dong":"0"}]'::jsonb, true, 'sd.csv') j) x), '1/1',
  'Số dư: dòng đúng ghi sổ, học sinh chưa nạp là Hoãn (không chặn cả loại)');
select ok((select message from app.import_row_result where kind = 'SO_DU' and legacy_ref = 'M811-HS3') like 'Hoãn: dòng cần có ở tab Học sinh chưa nạp được (dòng 4, lần nạp %: HMT_% Hoãn: chưa có Phụ huynh%',
          'Số dư Hoãn trỏ về dòng Học sinh đang Hoãn (chuỗi phụ thuộc)');

-- Luật nạp: câu Hoãn, câu lỗi không chứa mã cũ (mã cũ có thể mang họ tên, SĐT; ke-hoach-migrate-cs5 mục 1). Mã cũ giả dạng có tên, SĐT.
create temp table lo (j jsonb);
grant all on lo to public;
insert into lo select app.import_records('HOC_SINH', '[
 {"row":2,"ma_cu":"0900811888|Em Giả Lộ|2016-01-01","ho_ten":"Em Giả Lộ","ngay_sinh":"2016-01-01","sdt_ph":"0900811001","khoi":"13","co_so":"CS1"}]'::jsonb, true, 'lo.csv');
insert into lo select app.import_training_records('GHI_DANH', jsonb_build_array(
  pg_temp.gd(2, '0900811888|Em Giả Lộ|2016-01-01'), pg_temp.gd(3, 'M-Nguyễn Văn Giả-0900811777')), true, 'lo2.csv');
select is((select count(*)::int from lo, jsonb_array_elements(j -> 'rows') r
            where r ->> 'message' ~ '(0900811888|0900811777|Giả Lộ|Nguyễn Văn Giả)'), 0,
          'Câu kết quả từng dòng (Lỗi, Hoãn) không chứa mã cũ mang họ tên, SĐT');
select is((select count(*)::int from app.import_row_result where message ~ '(0900811888|0900811777|Giả Lộ|Nguyễn Văn Giả)'), 0,
          'import_row_result.message không chứa mã cũ mang họ tên, SĐT');
select is((select count(*)::int from app.import_row_result where kind = 'GHI_DANH' and status = 'HOAN'
            and legacy_ref in ('0900811888|Em Giả Lộ|2016-01-01|L811-A', 'M-Nguyễn Văn Giả-0900811777|L811-A')), 2,
          'Mã cũ vẫn giữ ở cột legacy_ref (chỉ Admin đọc) để tra');

-- Quyền: chỉ Admin xem bảng kết quả dòng; không ai ghi thẳng.
select pg_temp.claims(pg_temp.uid('cskh1'), 'aal1');
select is((select count(*)::int from app.import_row_result), 0, 'CSKH không xem được bảng kết quả dòng (RLS)');
select throws_ok($$insert into app.import_row_result (import_log_id, kind, row_no, status) values (gen_random_uuid(), 'LOP', 1, 'LOI')$$,
                 '42501', null, 'Không ai ghi thẳng bảng kết quả dòng');
select throws_ok($$select app.import_defer_reason('GHI_DANH', 'HMT_NAP_LOP_CHUA_CO', '{}'::jsonb)$$, '42501', null, 'Hàm nội bộ không gọi thẳng được');

select * from finish();
rollback;
