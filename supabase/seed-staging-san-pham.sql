-- Nạp DANH MỤC SẢN PHẨM, GIÁ và CHÍNH SÁCH ƯU ĐÃI từ file cấu hình của công ty (HMT_CRM_01_Config, sheet «11.Product», «12.Discount»)
-- CHỈ cho hmt-staging (anh hỏi 22:42 01/12 «sản phẩm ở file config chưa đẩy hết vào hệ thống à»; Chat duyệt 23:05). Đây là cấu hình,
-- không phải dữ liệu cá nhân. Bản chạy thật nạp ở bước chuyển dữ liệu, KHÔNG chạy tệp này.
-- Chạy lại được: mã đã có thì bỏ qua (on conflict do nothing), không sửa dòng cũ. Giữ 5 mã giả của seed.sql (DV-CSGK, TL-MATOAN trùng mã
-- với file cấu hình nên giữ bản seed.sql). Tệp này SINH TỰ ĐỘNG từ file cấu hình: sửa file rồi sinh lại, đừng sửa tay.
-- Quy đổi: Loại lớp Lớp chung→LC, VIP 1:1 & 1:2→VIP, VIP nhóm nhỏ→VNN, Kèm riêng→KR; nhóm Dịch vụ→DV, Tài liệu→TL (không gắn môn, khối);
-- Cấp→danh mục PRODUCT_GRADE (5NC→K05NC, 12 HSA→K12_HSA, Chuyên sâu, Toán tiếng Anh, SAT); «Ngừng bán»→is_active false SAU khi thêm giá
-- (trigger package_price_rules chặn thêm giá cho sản phẩm đã ngừng), và chỉ ngừng mã vừa thêm ở lần chạy này (chạy lại không đụng mã cũ);
-- giá Offline = đơn giá niêm yết, Online = đơn giá online (bỏ trống thì không bán Online), hiệu lực 01/09/2026.
-- Ưu đãi: mã đổi «-» thành «_» (mã chính sách chỉ nhận chữ in, số, gạch dưới); «Giờ học» → áp loại LC, VIP, VNN, KR; mức 100% là chính sách
-- «Tặng» (dòng tặng, mig 676). KHÔNG nạp: CK-000 (mức 0%: dòng mặc định «không chiết khấu», hệ thống không cần); CK-GT500 (loại «Số tiền» chưa có trong hệ thống (chỉ % và tặng giờ)).
-- Chốt chặn môi trường (15/12/2026, Chat giao 03:12, trước mốc deploy bản chạy thật CS4): chỉ chạy khi DB mang khoá STAGING
-- (app.deployment_env, cùng cách seed-staging-gv.sql), hoặc ở máy local / CI khi lệnh chạy truyền -v cho_phep_local=1
-- (npm run db:*, ci.yml). Bản chạy thật không có cả hai: in một dòng và dừng, không ghi gì.
\set ON_ERROR_STOP on
\if :{?cho_phep_local}
\else
select not exists (select from app.deployment_env where env_code = 'STAGING') as not_staging \gset
\if :not_staging
\echo 'seed-staging-san-pham: DB không có khoá môi trường STAGING, bỏ qua.'
\quit
\endif
\endif
begin;

-- Mã thêm mới ở lần chạy này (để chỉ ngừng đúng các mã này ở cuối).
create temp table nap_san_pham_moi (code text primary key) on commit drop;
with ins as (
  insert into app.sales_package (code, name, package_type_code, subject_code, grade_codes, hours_per_month, standard_class_size,
                                 hours_per_session, sessions_per_week, note)
  values
  ('TOAN-LC-2', 'Toán lớp chung - Khối 2', 'LC', 'TOAN', '{K02}'::text[], 8, 9, 2, 1, null),
  ('TOAN-LC-3', 'Toán lớp chung - Khối 3', 'LC', 'TOAN', '{K03}'::text[], 8, 9, 2, 1, null),
  ('TOAN-LC-4', 'Toán lớp chung - Khối 4', 'LC', 'TOAN', '{K04}'::text[], 10, 9, 2, 1, null),
  ('TOAN-LC-5', 'Toán lớp chung - Khối 5', 'LC', 'TOAN', '{K05}'::text[], 10, 9, 2, 1, null),
  ('TOAN-LC-5NC', 'Toán lớp chung - Khối 5NC', 'LC', 'TOAN', '{K05NC}'::text[], 12, 9, 2, 1, null),
  ('TOAN-LC-6', 'Toán lớp chung - Khối 6', 'LC', 'TOAN', '{K06}'::text[], 12, 12, 2, 1, null),
  ('TOAN-LC-7', 'Toán lớp chung - Khối 7', 'LC', 'TOAN', '{K07}'::text[], 12, 12, 2, 1, null),
  ('TOAN-LC-7NC', 'Toán lớp chung - Khối 7NC', 'LC', 'TOAN', '{K07NC}'::text[], 12, 15, 2, 1, null),
  ('TOAN-LC-8', 'Toán lớp chung - Khối 8', 'LC', 'TOAN', '{K08}'::text[], 16, 15, 2, 1, null),
  ('TOAN-LC-8NC', 'Toán lớp chung - Khối 8NC', 'LC', 'TOAN', '{K08NC}'::text[], 12, 15, 2, 1, null),
  ('TOAN-LC-9', 'Toán lớp chung - Khối 9', 'LC', 'TOAN', '{K09}'::text[], 16, 15, 2, 1, null),
  ('TOAN-LC-9NC', 'Toán lớp chung - Khối 9NC', 'LC', 'TOAN', '{K09NC}'::text[], 16, 15, 2, 1, 'Poster ghi 12 giờ/tháng, gói 6 tháng lại 96 giờ — cần xác nhận'),
  ('TOAN-LC-10', 'Toán lớp chung - Khối 10', 'LC', 'TOAN', '{K10}'::text[], 12, 15, 2, 1, null),
  ('TOAN-LC-11', 'Toán lớp chung - Khối 11', 'LC', 'TOAN', '{K11}'::text[], 16, 15, 2, 1, null),
  ('TOAN-LC-12', 'Toán lớp chung - Khối 12', 'LC', 'TOAN', '{K12}'::text[], 18, 15, 2, 1, null),
  ('TOAN-LC-12HSA', 'Toán lớp chung - Khối 12 HSA', 'LC', 'TOAN', '{K12_HSA}'::text[], 18, 15, 2, 1, null),
  ('TOAN-VIP-7', 'Toán VIP nhóm nhỏ - Khối 7', 'VNN', 'TOAN', '{K07}'::text[], 12, 8, 2, 1, 'Cam kết sĩ số tối đa 8 học sinh. Quỹ dùng được cho buổi bù nền nhóm nhỏ'),
  ('TOAN-VIP-8', 'Toán VIP nhóm nhỏ - Khối 8', 'VNN', 'TOAN', '{K08}'::text[], 12, 8, 2, 1, 'Cam kết sĩ số tối đa 8 học sinh. Quỹ dùng được cho buổi bù nền nhóm nhỏ'),
  ('TOAN-VIP-9', 'Toán VIP nhóm nhỏ - Khối 9', 'VNN', 'TOAN', '{K09}'::text[], 12, 8, 2, 1, 'Cam kết sĩ số tối đa 8 học sinh. Quỹ dùng được cho buổi bù nền nhóm nhỏ'),
  ('TOAN-V12-TH1', 'Toán VIP 1:1 & 1:2 - Khối 3, 4, 5, 5 chuyên, 6, 7', 'VIP', 'TOAN', '{K03,K04,K05,K05NC,K06,K07}'::text[], 12, 2, 2, 1, 'Giáo viên trên 5 năm. Quỹ này dùng cho cả buổi VIP nâng cao và buổi bù nền'),
  ('TOAN-V12-TH2', 'Toán VIP 1:1 & 1:2 - Khối 8, 9, 10, 11, 12', 'VIP', 'TOAN', '{K08,K09,K10,K11,K12}'::text[], 12, 2, 2, 1, 'Giáo viên trên 5 năm. Quỹ này dùng cho cả buổi VIP nâng cao và buổi bù nền'),
  ('TOAN-V12-CS', 'Toán VIP 1:1 & 1:2 - Định hướng chuyên sâu, HSA', 'VIP', 'TOAN', '{CHUYEN_SAU}'::text[], 12, 2, 2, 1, 'Giáo viên trên 5 năm. Quỹ này dùng cho cả buổi VIP nâng cao và buổi bù nền'),
  ('TOAN-V12-TA', 'Toán VIP 1:1 & 1:2 - Toán tiếng Anh', 'VIP', 'TOAN', '{TOAN_TIENG_ANH}'::text[], 12, 2, 2, 1, 'Giáo viên trên 5 năm. Quỹ này dùng cho cả buổi VIP nâng cao và buổi bù nền'),
  ('TOAN-V12-SAT', 'Toán VIP 1:1 & 1:2 - SAT', 'VIP', 'TOAN', '{SAT}'::text[], 12, 2, 2, 1, 'Giáo viên trên 5 năm. Quỹ này dùng cho cả buổi VIP nâng cao và buổi bù nền'),
  ('ANH-LC-4', 'Tiếng Anh lớp chung - Khối 4', 'LC', 'ANH', '{K04}'::text[], 8, 9, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('ANH-LC-5', 'Tiếng Anh lớp chung - Khối 5', 'LC', 'ANH', '{K05}'::text[], 8, 9, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('ANH-LC-6', 'Tiếng Anh lớp chung - Khối 6', 'LC', 'ANH', '{K06}'::text[], 8, 9, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('ANH-LC-7', 'Tiếng Anh lớp chung - Khối 7', 'LC', 'ANH', '{K07}'::text[], 8, 9, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('ANH-LC-8', 'Tiếng Anh lớp chung - Khối 8', 'LC', 'ANH', '{K08}'::text[], 8, 9, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('ANH-LC-9', 'Tiếng Anh lớp chung - Khối 9', 'LC', 'ANH', '{K09}'::text[], 12, 12, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('ANH-LC-10', 'Tiếng Anh lớp chung - Khối 10', 'LC', 'ANH', '{K10}'::text[], 8, 12, 2, 1, 'Poster ghi 10 giờ/tháng, gói 6 tháng lại 48 giờ — cần xác nhận'),
  ('ANH-LC-11', 'Tiếng Anh lớp chung - Khối 11', 'LC', 'ANH', '{K11}'::text[], 8, 12, 2, 1, 'Poster ghi 10 giờ/tháng, gói 6 tháng lại 48 giờ — cần xác nhận'),
  ('ANH-LC-12', 'Tiếng Anh lớp chung - Khối 12', 'LC', 'ANH', '{K12}'::text[], 10, 12, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('VAN-LC-4', 'Ngữ văn lớp chung - Khối 4', 'LC', 'VAN', '{K04}'::text[], 8, 9, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('VAN-LC-5', 'Ngữ văn lớp chung - Khối 5', 'LC', 'VAN', '{K05}'::text[], 8, 9, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('VAN-LC-6', 'Ngữ văn lớp chung - Khối 6', 'LC', 'VAN', '{K06}'::text[], 8, 9, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('VAN-LC-7', 'Ngữ văn lớp chung - Khối 7', 'LC', 'VAN', '{K07}'::text[], 8, 9, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('VAN-LC-8', 'Ngữ văn lớp chung - Khối 8', 'LC', 'VAN', '{K08}'::text[], 8, 9, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('VAN-LC-9', 'Ngữ văn lớp chung - Khối 9', 'LC', 'VAN', '{K09}'::text[], 12, 12, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('VAN-LC-10', 'Ngữ văn lớp chung - Khối 10', 'LC', 'VAN', '{K10}'::text[], 8, 12, 2, 1, 'Poster ghi 10 giờ/tháng, gói 6 tháng lại 48 giờ — cần xác nhận'),
  ('VAN-LC-11', 'Ngữ văn lớp chung - Khối 11', 'LC', 'VAN', '{K11}'::text[], 8, 12, 2, 1, 'Poster ghi 10 giờ/tháng, gói 6 tháng lại 48 giờ — cần xác nhận'),
  ('VAN-LC-12', 'Ngữ văn lớp chung - Khối 12', 'LC', 'VAN', '{K12}'::text[], 10, 12, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('LY-LC-4', 'Vật lý lớp chung - Khối 4', 'LC', 'LY', '{K04}'::text[], 8, 9, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('LY-LC-5', 'Vật lý lớp chung - Khối 5', 'LC', 'LY', '{K05}'::text[], 8, 9, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('LY-LC-6', 'Vật lý lớp chung - Khối 6', 'LC', 'LY', '{K06}'::text[], 8, 9, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('LY-LC-7', 'Vật lý lớp chung - Khối 7', 'LC', 'LY', '{K07}'::text[], 8, 9, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('LY-LC-8', 'Vật lý lớp chung - Khối 8', 'LC', 'LY', '{K08}'::text[], 8, 9, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('LY-LC-9', 'Vật lý lớp chung - Khối 9', 'LC', 'LY', '{K09}'::text[], 12, 12, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('LY-LC-10', 'Vật lý lớp chung - Khối 10', 'LC', 'LY', '{K10}'::text[], 8, 12, 2, 1, 'Poster ghi 10 giờ/tháng, gói 6 tháng lại 48 giờ — cần xác nhận'),
  ('LY-LC-11', 'Vật lý lớp chung - Khối 11', 'LC', 'LY', '{K11}'::text[], 8, 12, 2, 1, 'Poster ghi 10 giờ/tháng, gói 6 tháng lại 48 giờ — cần xác nhận'),
  ('LY-LC-12', 'Vật lý lớp chung - Khối 12', 'LC', 'LY', '{K12}'::text[], 10, 12, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('HOA-LC-4', 'Hóa học lớp chung - Khối 4', 'LC', 'HOA', '{K04}'::text[], 8, 9, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('HOA-LC-5', 'Hóa học lớp chung - Khối 5', 'LC', 'HOA', '{K05}'::text[], 8, 9, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('HOA-LC-6', 'Hóa học lớp chung - Khối 6', 'LC', 'HOA', '{K06}'::text[], 8, 9, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('HOA-LC-7', 'Hóa học lớp chung - Khối 7', 'LC', 'HOA', '{K07}'::text[], 8, 9, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('HOA-LC-8', 'Hóa học lớp chung - Khối 8', 'LC', 'HOA', '{K08}'::text[], 8, 9, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('HOA-LC-9', 'Hóa học lớp chung - Khối 9', 'LC', 'HOA', '{K09}'::text[], 12, 12, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('HOA-LC-10', 'Hóa học lớp chung - Khối 10', 'LC', 'HOA', '{K10}'::text[], 8, 12, 2, 1, 'Poster ghi 10 giờ/tháng, gói 6 tháng lại 48 giờ — cần xác nhận'),
  ('HOA-LC-11', 'Hóa học lớp chung - Khối 11', 'LC', 'HOA', '{K11}'::text[], 8, 12, 2, 1, 'Poster ghi 10 giờ/tháng, gói 6 tháng lại 48 giờ — cần xác nhận'),
  ('HOA-LC-12', 'Hóa học lớp chung - Khối 12', 'LC', 'HOA', '{K12}'::text[], 10, 12, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('KHTN-LC-4', 'KHTN lớp chung - Khối 4', 'LC', 'KHTN', '{K04}'::text[], 8, 9, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('KHTN-LC-5', 'KHTN lớp chung - Khối 5', 'LC', 'KHTN', '{K05}'::text[], 8, 9, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('KHTN-LC-6', 'KHTN lớp chung - Khối 6', 'LC', 'KHTN', '{K06}'::text[], 8, 9, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('KHTN-LC-7', 'KHTN lớp chung - Khối 7', 'LC', 'KHTN', '{K07}'::text[], 8, 9, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('KHTN-LC-8', 'KHTN lớp chung - Khối 8', 'LC', 'KHTN', '{K08}'::text[], 8, 9, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('KHTN-LC-9', 'KHTN lớp chung - Khối 9', 'LC', 'KHTN', '{K09}'::text[], 12, 12, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('KHTN-LC-10', 'KHTN lớp chung - Khối 10', 'LC', 'KHTN', '{K10}'::text[], 8, 12, 2, 1, 'Poster ghi 10 giờ/tháng, gói 6 tháng lại 48 giờ — cần xác nhận'),
  ('KHTN-LC-11', 'KHTN lớp chung - Khối 11', 'LC', 'KHTN', '{K11}'::text[], 8, 12, 2, 1, 'Poster ghi 10 giờ/tháng, gói 6 tháng lại 48 giờ — cần xác nhận'),
  ('KHTN-LC-12', 'KHTN lớp chung - Khối 12', 'LC', 'KHTN', '{K12}'::text[], 10, 12, 2, 1, 'Xóa dòng nếu cơ sở không dạy khối này'),
  ('DV-CSGK', 'Chăm sóc và gắn kết', 'DV', null, '{}'::text[], null, null, null, null, 'Ăn nhẹ, liên hoan, sự kiện lớp. Thường tặng 100%'),
  ('TL-MATOAN', 'Tài liệu MA Toán', 'TL', null, '{}'::text[], null, null, null, null, 'Bộ sách, vở bài tập, bảng công thức'),
  ('TOAN-BT-00', 'Giờ bổ trợ kèm riêng - Toán', 'KR', 'TOAN', '{}'::text[], null, null, 2, 1, 'Kèm riêng ngoài lớp chung. Phần tặng kèm lộ trình dùng chính dòng này với chiết khấu 100% | Ngừng bán 2/11: v1 bỏ quỹ bù nền, bổ trợ'),
  ('TOAN-BN-TH1', 'Giờ bù nền - Khối 3, 4, 5, 5 chuyên, 6, 7', 'VIP', 'TOAN', '{K03,K04,K05,K05NC,K06,K07}'::text[], 12, 2, 2, 1, 'Dạy theo hình thức VIP 1:2, giá bằng VIP cùng khối. Phải có yêu cầu và được quản lý duyệt | Ngừng bán 2/11: v1 bỏ quỹ bù nền, bổ trợ'),
  ('TOAN-BN-TH2', 'Giờ bù nền - Khối 8, 9, 10, 11, 12', 'VIP', 'TOAN', '{K08,K09,K10,K11,K12}'::text[], 12, 2, 2, 1, 'Dạy theo hình thức VIP 1:2, giá bằng VIP cùng khối. Phải có yêu cầu và được quản lý duyệt | Ngừng bán 2/11: v1 bỏ quỹ bù nền, bổ trợ')
  on conflict (code) do nothing
  returning code
)
insert into nap_san_pham_moi select code from ins;

insert into app.package_price (package_id, delivery_mode_code, unit_price, effective_from)
select p.id, v.mode, v.price, date '2026-09-01'
  from (values
  ('TOAN-LC-2', 'OFF', 190000),
  ('TOAN-LC-2', 'ONL', 120000),
  ('TOAN-LC-3', 'OFF', 190000),
  ('TOAN-LC-3', 'ONL', 120000),
  ('TOAN-LC-4', 'OFF', 190000),
  ('TOAN-LC-4', 'ONL', 120000),
  ('TOAN-LC-5', 'OFF', 190000),
  ('TOAN-LC-5', 'ONL', 120000),
  ('TOAN-LC-5NC', 'OFF', 220000),
  ('TOAN-LC-5NC', 'ONL', 120000),
  ('TOAN-LC-6', 'OFF', 220000),
  ('TOAN-LC-6', 'ONL', 120000),
  ('TOAN-LC-7', 'OFF', 220000),
  ('TOAN-LC-7', 'ONL', 120000),
  ('TOAN-LC-7NC', 'OFF', 240000),
  ('TOAN-LC-7NC', 'ONL', 120000),
  ('TOAN-LC-8', 'OFF', 220000),
  ('TOAN-LC-8', 'ONL', 120000),
  ('TOAN-LC-8NC', 'OFF', 240000),
  ('TOAN-LC-8NC', 'ONL', 120000),
  ('TOAN-LC-9', 'OFF', 220000),
  ('TOAN-LC-9', 'ONL', 120000),
  ('TOAN-LC-9NC', 'OFF', 240000),
  ('TOAN-LC-9NC', 'ONL', 120000),
  ('TOAN-LC-10', 'OFF', 220000),
  ('TOAN-LC-10', 'ONL', 120000),
  ('TOAN-LC-11', 'OFF', 220000),
  ('TOAN-LC-11', 'ONL', 120000),
  ('TOAN-LC-12', 'OFF', 220000),
  ('TOAN-LC-12', 'ONL', 120000),
  ('TOAN-LC-12HSA', 'OFF', 220000),
  ('TOAN-LC-12HSA', 'ONL', 120000),
  ('TOAN-VIP-7', 'OFF', 290000),
  ('TOAN-VIP-8', 'OFF', 290000),
  ('TOAN-VIP-9', 'OFF', 290000),
  ('TOAN-V12-TH1', 'OFF', 490000),
  ('TOAN-V12-TH1', 'ONL', 500000),
  ('TOAN-V12-TH2', 'OFF', 560000),
  ('TOAN-V12-TH2', 'ONL', 500000),
  ('TOAN-V12-CS', 'OFF', 890000),
  ('TOAN-V12-CS', 'ONL', 500000),
  ('TOAN-V12-TA', 'OFF', 890000),
  ('TOAN-V12-TA', 'ONL', 500000),
  ('TOAN-V12-SAT', 'OFF', 1100000),
  ('TOAN-V12-SAT', 'ONL', 500000),
  ('ANH-LC-4', 'OFF', 190000),
  ('ANH-LC-4', 'ONL', 120000),
  ('ANH-LC-5', 'OFF', 190000),
  ('ANH-LC-5', 'ONL', 120000),
  ('ANH-LC-6', 'OFF', 220000),
  ('ANH-LC-6', 'ONL', 120000),
  ('ANH-LC-7', 'OFF', 220000),
  ('ANH-LC-7', 'ONL', 120000),
  ('ANH-LC-8', 'OFF', 220000),
  ('ANH-LC-8', 'ONL', 120000),
  ('ANH-LC-9', 'OFF', 220000),
  ('ANH-LC-9', 'ONL', 120000),
  ('ANH-LC-10', 'OFF', 220000),
  ('ANH-LC-10', 'ONL', 120000),
  ('ANH-LC-11', 'OFF', 220000),
  ('ANH-LC-11', 'ONL', 120000),
  ('ANH-LC-12', 'OFF', 220000),
  ('ANH-LC-12', 'ONL', 120000),
  ('VAN-LC-4', 'OFF', 190000),
  ('VAN-LC-4', 'ONL', 120000),
  ('VAN-LC-5', 'OFF', 190000),
  ('VAN-LC-5', 'ONL', 120000),
  ('VAN-LC-6', 'OFF', 220000),
  ('VAN-LC-6', 'ONL', 120000),
  ('VAN-LC-7', 'OFF', 220000),
  ('VAN-LC-7', 'ONL', 120000),
  ('VAN-LC-8', 'OFF', 220000),
  ('VAN-LC-8', 'ONL', 120000),
  ('VAN-LC-9', 'OFF', 220000),
  ('VAN-LC-9', 'ONL', 120000),
  ('VAN-LC-10', 'OFF', 220000),
  ('VAN-LC-10', 'ONL', 120000),
  ('VAN-LC-11', 'OFF', 220000),
  ('VAN-LC-11', 'ONL', 120000),
  ('VAN-LC-12', 'OFF', 220000),
  ('VAN-LC-12', 'ONL', 120000),
  ('LY-LC-4', 'OFF', 190000),
  ('LY-LC-4', 'ONL', 120000),
  ('LY-LC-5', 'OFF', 190000),
  ('LY-LC-5', 'ONL', 120000),
  ('LY-LC-6', 'OFF', 220000),
  ('LY-LC-6', 'ONL', 120000),
  ('LY-LC-7', 'OFF', 220000),
  ('LY-LC-7', 'ONL', 120000),
  ('LY-LC-8', 'OFF', 220000),
  ('LY-LC-8', 'ONL', 120000),
  ('LY-LC-9', 'OFF', 220000),
  ('LY-LC-9', 'ONL', 120000),
  ('LY-LC-10', 'OFF', 220000),
  ('LY-LC-10', 'ONL', 120000),
  ('LY-LC-11', 'OFF', 220000),
  ('LY-LC-11', 'ONL', 120000),
  ('LY-LC-12', 'OFF', 220000),
  ('LY-LC-12', 'ONL', 120000),
  ('HOA-LC-4', 'OFF', 190000),
  ('HOA-LC-4', 'ONL', 120000),
  ('HOA-LC-5', 'OFF', 190000),
  ('HOA-LC-5', 'ONL', 120000),
  ('HOA-LC-6', 'OFF', 220000),
  ('HOA-LC-6', 'ONL', 120000),
  ('HOA-LC-7', 'OFF', 220000),
  ('HOA-LC-7', 'ONL', 120000),
  ('HOA-LC-8', 'OFF', 220000),
  ('HOA-LC-8', 'ONL', 120000),
  ('HOA-LC-9', 'OFF', 220000),
  ('HOA-LC-9', 'ONL', 120000),
  ('HOA-LC-10', 'OFF', 220000),
  ('HOA-LC-10', 'ONL', 120000),
  ('HOA-LC-11', 'OFF', 220000),
  ('HOA-LC-11', 'ONL', 120000),
  ('HOA-LC-12', 'OFF', 220000),
  ('HOA-LC-12', 'ONL', 120000),
  ('KHTN-LC-4', 'OFF', 190000),
  ('KHTN-LC-4', 'ONL', 120000),
  ('KHTN-LC-5', 'OFF', 190000),
  ('KHTN-LC-5', 'ONL', 120000),
  ('KHTN-LC-6', 'OFF', 220000),
  ('KHTN-LC-6', 'ONL', 120000),
  ('KHTN-LC-7', 'OFF', 220000),
  ('KHTN-LC-7', 'ONL', 120000),
  ('KHTN-LC-8', 'OFF', 220000),
  ('KHTN-LC-8', 'ONL', 120000),
  ('KHTN-LC-9', 'OFF', 220000),
  ('KHTN-LC-9', 'ONL', 120000),
  ('KHTN-LC-10', 'OFF', 220000),
  ('KHTN-LC-10', 'ONL', 120000),
  ('KHTN-LC-11', 'OFF', 220000),
  ('KHTN-LC-11', 'ONL', 120000),
  ('KHTN-LC-12', 'OFF', 220000),
  ('KHTN-LC-12', 'ONL', 120000),
  ('DV-CSGK', 'OFF', 200000),
  ('TL-MATOAN', 'OFF', 1000000),
  ('TOAN-BT-00', 'OFF', 350000),
  ('TOAN-BN-TH1', 'OFF', 490000),
  ('TOAN-BN-TH1', 'ONL', 500000),
  ('TOAN-BN-TH2', 'OFF', 560000),
  ('TOAN-BN-TH2', 'ONL', 500000)
       ) v(code, mode, price)
  join app.sales_package p on p.code = v.code
 where p.is_active -- trigger chạy TRƯỚC on conflict: sản phẩm đã ngừng (lần chạy trước, hoặc ai đó ngừng trên staging) thì bỏ qua giá
on conflict (package_id, delivery_mode_code, effective_from) do nothing;

-- «Ngừng bán» trong file cấu hình: ngừng sau khi đã có giá; chỉ mã vừa thêm ở lần chạy này.
update app.sales_package set is_active = false
 where code in (select code from nap_san_pham_moi)
   and code in ('TOAN-BT-00', 'TOAN-BN-TH1', 'TOAN-BN-TH2');

insert into app.discount_policy (code, name, kind, max_value, fixed_value, requires_approval, valid_from, valid_to, package_type_codes, is_gift)
select v.code, v.name, 'PERCENT', v.max_value, v.fixed_value, v.requires_approval, v.valid_from, v.valid_to, v.types, v.is_gift
  from (values
  ('CK_TANG100', 'Tặng 100% hạng mục khuyến mại', 100, true, false, date '2026-09-01', date '2027-08-31', '{}'::text[], true),
  ('CK_LT05', 'Ưu đãi lộ trình 5%', 5, true, false, date '2026-09-01', date '2027-08-31', '{LC,VIP,VNN,KR}'::text[], false),
  ('CK_LT10', 'Ưu đãi lộ trình 10%', 10, true, false, date '2026-09-01', date '2027-08-31', '{}'::text[], false),
  ('CK_SOM05', 'Đăng ký sớm 5%', 5, true, false, date '2026-09-01', date '2027-08-31', '{LC,VIP,VNN,KR}'::text[], false),
  ('CK_ANHEM05', 'Anh chị em cùng học 5%', 5, true, false, date '2026-09-01', date '2027-08-31', '{LC,VIP,VNN,KR}'::text[], false),
  ('CK_TAITUC05', 'Tái tục đúng hạn 5%', 5, true, false, date '2026-09-01', date '2027-08-31', '{LC,VIP,VNN,KR}'::text[], false),
  ('CK_CS', 'Ưu đãi riêng của cơ sở', 10, false, true, date '2026-09-01', date '2027-08-31', '{}'::text[], false),
  ('CK_BGD', 'Ưu đãi đặc biệt do Ban Giám Đốc duyệt', 30, false, true, date '2026-09-01', date '2027-08-31', '{}'::text[], false)
       ) v(code, name, max_value, fixed_value, requires_approval, valid_from, valid_to, types, is_gift)
on conflict (code) do nothing;

commit;
