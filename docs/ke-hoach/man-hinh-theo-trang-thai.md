# Màn hình theo trạng thái (sinh tự động)

Sinh bằng `node scripts/man-hinh-theo-trang-thai.ts` từ `docs/design/ban-do-man-hinh.md`, `src/nav/crmMenu.ts`, `src/app/routes.tsx`, đầu file màn trong `src/`, `supabase/migrations/`, `e2e/`, `design/` và các bảng rà tay. **199 mã màn: 167 có màn, 10 chỉ có DB (chưa thấy màn), 2 chưa có, 18 tạm dừng, 2 bỏ.**

## Số theo cổng

| Cổng | Tổng | Có màn | Chỉ có DB | Chưa có | Tạm dừng | Bỏ |
|---|---|---|---|---|---|---|
| CRM (còn lại) | 157 | 148 | 3 | 2 | 2 | 2 |
| Giáo viên (GV) | 18 | 16 | 0 | 0 | 2 | 0 |
| Học sinh (HT) | 9 | 0 | 0 | 0 | 9 | 0 |
| Phụ huynh (PH) | 5 | 0 | 0 | 0 | 5 | 0 |
| Báo cáo (BC) | 10 | 3 | 7 | 0 | 0 | 0 |

Cách đọc: **Có màn** = mục menu có tuyến thật, hoặc mã màn nằm ở đầu file màn/hộp thoại, hoặc file ghi tay đã kiểm. **Chỉ có DB** = migration nhắc mã (hàm đã có) nhưng chưa thấy màn: có thể là hộp thoại nằm trong màn khác, người giữ xác nhận. **Chưa có** = không thấy gì. **Tạm dừng** = anh dừng (08/12: cổng Học sinh, Phụ huynh và màn đi kèm), ghi kèm màn đã có. **Bỏ** = anh chốt bỏ (tên màn gạch ngang trong bản đồ). Mã nhắc ở file không phải màn (hàm tiện ích, hộp thoại của màn khác) KHÔNG được tính, để không báo thừa. «Đúng canvas» lấy từ các bảng rà tay (`ra-ui-*.md`, `doi-chieu-ui-*.md`, `doi-chieu-cot-gop.md`, `doi-chieu-chung-01-13.md`, `docs/ke-hoach/doi-chieu-ghi-tay.md`): nhiều bảng cùng nói về một màn thì **bảng mới nhất** (ngày commit cuối) thắng, trong ngoặc ghi bảng và ngày; chưa có bảng nào thì «chưa kiểm». Không sửa tay bảng này: sửa bảng đối chiếu rồi chạy lại script. «Ai giữ» theo vùng ở HANG-DOI.md (gần đúng).

| Mã | Tên màn | Mức | Trạng thái (bằng chứng) | Khung canvas | Đúng canvas | e2e nhắc | Ai giữ |
|---|---|---|---|---|---|---|---|
| CHUNG-01 | Đăng nhập nhân viên, giáo viên | A | **Có màn** `src/pages/auth/LoginPages.tsx` | không có khung | Đúng (doi-chieu-chung-01-13.md, 23/11) | smoke.spec.ts | Code D |
| CHUNG-02 | Xác thực hai bước (nhập mã TOTP) | B | **Có màn** `src/pages/auth/MfaPages.tsx` | không có khung | Đúng (doi-chieu-chung-01-13.md, 23/11) | auth.spec.ts | Code D |
| CHUNG-03 | Thiết lập xác thực hai bước lần đầu | B | **Có màn** `src/pages/auth/TotpEnroll.tsx` | không có khung | Đúng (doi-chieu-chung-01-13.md, 23/11) | auth.spec.ts | Code D |
| CHUNG-04 | Quên mật khẩu (liên hệ quản trị viên) **(theo thiết kế P1 v4, 18/10)** | B | **Có màn** `src/pages/auth/PasswordPages.tsx` | không có khung | Đúng (doi-chieu-chung-01-13.md, 23/11) | smoke.spec.ts | Code D |
| CHUNG-05 | Đặt mật khẩu mới (từ link email) **(HOÃN, thiết kế P1 v4)** | C | **Chưa có** | không có khung | chưa kiểm | smoke.spec.ts | Code D |
| CHUNG-06 | Đăng nhập học sinh (mã HS) | A | **Có màn** `src/pages/auth/LoginPages.tsx` | không có khung | Đúng (doi-chieu-chung-01-13.md, 23/11) | auth.spec.ts, smoke.spec.ts | Code D |
| CHUNG-07 | Đổi mật khẩu bắt buộc lần đầu | B | **Có màn** `src/pages/auth/PasswordPages.tsx` | không có khung | chưa kiểm | auth.spec.ts, so-sanh-dang-nhap.spec.ts | Code D |
| CHUNG-08 | Không thể đăng nhập **(chốt 12/10; chữ theo thiết kế P1 v4)** | C | **Có màn** `src/pages/auth/PasswordPages.tsx` | không có khung | Đúng (doi-chieu-ghi-tay.md, 23/11: khớp tiêu đề, một câu chung, nút «Quay lại đăng nhập», dòng «Cần hỗ trợ đăng nhập»; không nói lý do hay thời gian khoá (S03-18)) | smoke.spec.ts | Code D |
| CHUNG-09 | Hết phiên làm việc | C | **Có màn** `src/pages/auth/SessionEndDialog.tsx` | không có khung | Đúng (doi-chieu-chung-01-13.md, 23/11) | auth.spec.ts | Code D |
| CHUNG-10 | Khung ứng dụng CRM (menu trái, thanh trên, chọn cơ sở; điện thoại: menu thu gọn) | A | **Có màn** `src/layout/CrmShell.tsx` | không có khung | Đúng (doi-chieu-chung-01-13.md, 23/11) | auth.spec.ts | Code D |
| CHUNG-11 | Tìm kiếm toàn hệ thống | B | **Có màn** `src/layout/GlobalSearch.tsx` | không có khung | Đúng (doi-chieu-chung-01-13.md, 23/11) | — | Code D |
| CHUNG-12 | Trung tâm thông báo | B | **Có màn** `src/layout/NotificationBell.tsx` | không có khung | Đúng (doi-chieu-chung-01-13.md, 23/11) | chung-12-chuong-thong-bao.spec.ts | Code D |
| CHUNG-13 | Hồ sơ cá nhân (đổi mật khẩu, hai bước, phiên đăng nhập) | C | **Có màn** `src/pages/common/ProfilePage.tsx` | không có khung | Đúng (doi-chieu-chung-01-13.md, 23/11) | auth.spec.ts | Code D |
| CHUNG-14 | Trang chủ CRM rút gọn (canvas 1bcc: ba ô đếm, «Gấp nhất», «Xem tất cả» mở Việc của tôi; thay khối K09b) | A | **Có màn** `src/pages/home/CrmHome.tsx` | có (2 khung) | chưa kiểm | trang-chu.spec.ts | Code D |
| CHUNG-16 | Không có quyền truy cập | C | **Có màn** `src/pages/common/PortalPages.tsx` | không có khung | chưa kiểm | auth.spec.ts, quan-tri-chan-quyen.spec.ts | Code D |
| CHUNG-17 | Không tìm thấy / lỗi hệ thống | C | **Có màn** `src/pages/common/PortalPages.tsx` | không có khung | chưa kiểm | smoke.spec.ts | Code D |
| CHUNG-18 | Xuất file (có nhật ký) | C | **Có màn** `src/pages/lead/LeadListPage.tsx` | không có khung | chưa kiểm | — | Code D |
| CHUNG-19 | Lưu bộ lọc yêu thích | C | **Có màn** `src/list/Favorites.tsx` | không có khung | chưa kiểm | — | Code D |
| CHUNG-20 | Huỷ bản ghi nhập nhầm (lead: quyền theo R-CRM-45; khôi phục R-CRM-46) | C | **Có màn** `src/pages/lead/BulkLeadDialogs.tsx` | không có khung | chưa kiểm | — | Code D |
| CHUNG-22 | Ghi chú trao đổi + lịch sử thay đổi (cột phải mọi bản ghi) | A | **Có màn** `src/ui/Chatter.tsx` | không có khung | chưa kiểm | — | Code D |
| CHUNG-24 | Phân hệ chưa bật ở cơ sở này | C | **Có màn** `src/pages/common/PortalPages.tsx` | không có khung | chưa kiểm | auth.spec.ts, so-sanh.spec.ts | Code D |
| CHUNG-25 | Chọn cổng (người có nhiều vai trò) | C | **Có màn** `src/pages/common/ChoosePortalPage.tsx` | không có khung | chưa kiểm | — | Code D |
| CHUNG-26 | Hộp thoại xác nhận chung + cảnh báo rời trang chưa lưu | B | **Có màn** `src/ui/Dialogs.tsx` | không có khung | chưa kiểm | — | Code D |
| QT-01 | Người dùng (danh sách) | B | **Có màn** `/crm/quan-tri/nguoi-dung` | không có khung | Lệch → đã sửa (ra-ui-quan-tri-d50.md, 19/11) | nguoi-dung.spec.ts | Code C |
| QT-02 | Người dùng (bản ghi) | B | **Có màn** `src/pages/nguoi-dung/UserDialogs.tsx` | có (3 khung) | Gần đúng (doi-chieu-ui-nhom-a-tuyen-sinh-qt.md, 19/11) | nguoi-dung.spec.ts | Code C |
| QT-03 | Tạo người dùng | B | **Có màn** `src/pages/nguoi-dung/UserDialogs.tsx` | có (4 khung) | Gần đúng (doi-chieu-ui-nhom-a-tuyen-sinh-qt.md, 19/11) | nguoi-dung.spec.ts | Code C |
| QT-04 | Vai trò (danh sách + mô tả) | B | **Có màn** `/crm/quan-tri/vai-tro` | không có khung | chưa kiểm | khung-trang-cau-hinh.spec.ts, ma-tran-quyen.spec.ts | Code C |
| QT-05 | Ma trận quyền (vai trò × phân hệ × hành động × phạm vi) | A | **Có màn** `/crm/quan-tri/ma-tran-quyen` | không có khung | chưa kiểm | khung-trang-cau-hinh.spec.ts, ma-tran-quyen.spec.ts | Code C |
| QT-06 | Danh mục (danh sách các danh mục) | B | **Có màn** `/crm/quan-tri/danh-muc` | không có khung | chưa kiểm | danh-muc.spec.ts, khung-trang-cau-hinh.spec.ts | Code C |
| QT-07 | Danh mục (sửa các mục) | A | **Có màn** `src/pages/danh-muc/CatalogDialogs.tsx` | có (11 khung) | Đúng (ra-ui-quan-tri-d50.md, 19/11) | danh-muc.spec.ts, khung-trang-cau-hinh.spec.ts | Code C |
| QT-08 | Cơ sở và phòng học | B | **Có màn** `/crm/quan-tri/co-so` | có (7 khung) | Đúng (ra-ui-quan-tri-d50.md, 19/11) | ticket-sla.spec.ts | Code C |
| QT-09 | Cài đặt tham số nghiệp vụ | A | **Có màn** `/crm/quan-tri/tham-so` | có (9 khung) | Lệch → đã sửa (ra-ui-quan-tri-d50.md, 19/11) | gv-gio-day.spec.ts, khung-trang-cau-hinh.spec.ts | Code C |
| QT-10 | Công tắc tính năng theo cơ sở | B | **Có màn** `/crm/quan-tri/cong-tac` | không có khung | chưa kiểm | cong-tac.spec.ts, khung-trang-cau-hinh.spec.ts | Code C |
| QT-11 | Nhật ký thao tác | B | **Có màn** `/crm/quan-tri/nhat-ky` | không có khung | chưa kiểm | danh-muc.spec.ts | Code C |
| QT-12 | Nhật ký đăng nhập và xuất file | C | **Có màn** `/crm/quan-tri/nhat-ky-dang-nhap` | không có khung | chưa kiểm | danh-muc.spec.ts | Code C |
| QT-13 | Tài khoản học sinh (cấp, khoá, đặt lại mật khẩu) | B | **Có màn** `/crm/quan-tri/tai-khoan-hoc-sinh` | không có khung | chưa kiểm | tai-khoan-hoc-sinh.spec.ts | Code C |
| VC-01 | Việc của tôi | A | **Có màn** `/crm/viec-cua-toi` | có (3 khung) | chưa kiểm | — | Code D |
| CHUNG-15 | Hàng việc chờ tôi duyệt (gộp mọi loại) | A | **Có màn** `/crm/viec-cho-duyet` | có (28 khung) | Đúng (doi-chieu-cot-gop.md, 19/11) | auth.spec.ts, viec-cho-duyet.spec.ts | Code D |
| CHUNG-21 | Đính kèm tệp (tải lên, xem trước) | C | **Chỉ có DB** `20261124000664_stored_file_so_tep.sql` | có (9 khung) | chưa kiểm | — | Code D |
| CH-01 | Gói bán / sản phẩm (danh sách) | B | **Có màn** `/crm/cau-hinh/goi-ban` | có (4 khung) | Đúng (ra-ui-quan-tri-d50.md, 19/11) | goi-ban.spec.ts, khung-trang-cau-hinh.spec.ts | Code C |
| CH-02 | Gói bán (bản ghi) | C | **Có màn** `src/pages/goi-ban/PackageRecordPage.tsx` | không có khung | chưa kiểm | goi-ban-ban-ghi.spec.ts, khung-trang-cau-hinh.spec.ts | Code C |
| CH-03 | Bảng giá có ngày hiệu lực | B | **Có màn** `/crm/cau-hinh/bang-gia` | có (6 khung) | Gần đúng (doi-chieu-ui-nhom-a-tuyen-sinh-qt.md, 19/11) | bang-gia.spec.ts, khung-trang-cau-hinh.spec.ts | Code C |
| CH-04 | Chính sách chiết khấu | B | **Có màn** `/crm/cau-hinh/chiet-khau` | có (4 khung) | Lệch → đã sửa (doi-chieu-ghi-tay.md, 08/12: theo code: cột «Áp dụng cho» (migration 476), nút «Lịch sử thay đổi» (migration 601), «Giá trị» và «Mức tối đa» hai cột riêng; còn vênh có chủ đích theo DB: không có kiểu «Số tiền cố định») | chiet-khau.spec.ts, khung-trang-cau-hinh.spec.ts | Code C |
| CH-08 | Chiến dịch marketing | C | **Có màn** `/crm/cau-hinh/chien-dich` | không có khung | chưa kiểm | chien-dich.spec.ts, khung-trang-cau-hinh.spec.ts | Code C |
| CH-09 | Điều khoản thanh toán (các đợt, hạn đóng) | C | **Có màn** `/crm/cau-hinh/dieu-khoan-thanh-toan` | có (4 khung) | Đúng (ra-ui-quan-tri-d50.md, 19/11) | dieu-khoan.spec.ts | Code C |
| TS-01 | Lead (danh sách / kanban theo giai đoạn) | A | **Có màn** `/crm/lead` | có (12 khung) | Lệch → đã sửa (doi-chieu-ui-dao-tao.md, 08/12) | lead.spec.ts, so-sanh.spec.ts | Code D |
| TS-02 | Lead (bản ghi) | B | **Có màn** `src/pages/lead/LeadRecordPage.tsx` | có (17 khung) | Gần đúng (doi-chieu-ghi-tay.md, 23/11: so chữ lại (11 khung): chữ nhãn, nút, hộp khớp; phần còn lại là dữ liệu mẫu) | lead-ban-ghi.spec.ts, so-sanh.spec.ts | Code D |
| TS-03 | Tạo lead nhanh (kèm kiểm trùng SĐT) | B | **Có màn** `src/pages/lead/LeadRecordPage.tsx` | có (5 khung) | Gần đúng (doi-chieu-ghi-tay.md, 23/11: so chữ lại (khung TS03): khớp) | lead-ban-ghi.spec.ts, so-sanh.spec.ts | Code D |
| TS-04 | Nhập lead từ file | C | **Có màn** `src/pages/lead/ImportLeadsDialog.tsx` | có (5 khung) | Đúng (doi-chieu-ghi-tay.md, 23/11: so chữ lại (khung TS04): khớp) | nhap-lead.spec.ts | Code D |
| TS-05 | Giao người phụ trách (lead, cơ hội, phiếu tái tục, ticket) | C | **Có màn** `src/features/assign/AssignDialog.tsx` | không có khung | chưa kiểm | lead.spec.ts, so-sanh.spec.ts | Code D |
| TS-06 | Tạo cơ hội từ lead (cảnh báo đã có cơ hội) | B | **Có màn** `src/pages/co-hoi/CreateOpportunityDialog.tsx` | có (13 khung) | Gần đúng (doi-chieu-ghi-tay.md, 23/11: so chữ lại (6 khung): khớp, cảnh báo «Lead này đã có N cơ hội đang dùng» dựng từ mẫu chữ) | co-hoi.spec.ts, t4-duong-hoc-sinh-moi.spec.ts | Code D |
| TS-07 | Cơ hội (danh sách / kanban L1–L8) | B | **Có màn** `/crm/co-hoi` | có (14 khung) | Lệch → đã sửa (doi-chieu-ui-dao-tao.md, 08/12) | co-hoi.spec.ts | Code D |
| TS-08 | Cơ hội (bản ghi) | A | **Có màn** `src/pages/co-hoi/OpportunityRecordPage.tsx` | có (36 khung) | Gần đúng (doi-chieu-ghi-tay.md, 23/11: so chữ lại (24 khung): khung gộp nhóm «Liên hệ và học sinh», code tách hai nhóm; khung TS08_loi_mang chữ riêng, code báo lỗi mạng chung (lib/db.ts)) | co-hoi.spec.ts | Code D |
| TS-09 | Chuyển giai đoạn cơ hội (chọn nhóm con, lý do) | C | **Có màn** `src/pages/co-hoi/OpportunityListPage.tsx` | có (25 khung) | Đúng (doi-chieu-ghi-tay.md, 23/11: so chữ lại (5 khung TS09, TS09a..d): khớp bước chọn nhóm con, lý do) | co-hoi.spec.ts | Code D |
| TS-10 | Gộp lead / cơ hội trùng | C | **Có màn** `src/features/merge/MergeDialog.tsx` | có (14 khung) | Đúng (doi-chieu-ghi-tay.md, 23/11: so chữ lại (3 khung): khớp) | gop-trung.spec.ts | Code D |
| TS-11 | Lịch hẹn (danh sách + lịch tuần) | A | **Có màn** `src/features/appointments/CompleteAppointmentDialog.tsx` | có (20 khung) | Đúng (doi-chieu-ui-dao-tao.md, 08/12) | — | Code D |
| TS-12 | Việc tuyển sinh hôm nay (lọc sẵn) | C | **Có màn** `src/pages/home/CrmHome.tsx` | không có khung | chưa kiểm | — | Code D |
| TS-13 | Tạo / dời lịch hẹn | B | **Có màn** `src/features/appointments/AppointmentDialog.tsx` | có (5 khung) | Đúng (doi-chieu-ghi-tay.md, 23/11: so chữ lại (khung TS13): khớp) | lead-ban-ghi.spec.ts, so-sanh.spec.ts | Code D |
| TS-14 | Cảnh báo trùng khách hàng | C | **Có màn** `src/ui/Dialogs.tsx` | không có khung | chưa kiểm | lead-ban-ghi.spec.ts, so-sanh.spec.ts | Code D |
| TS-15 | Tạo phiếu kiểm tra từ cơ hội (gồm xếp lịch, đổi lịch) | B | **Có màn** `src/pages/phieu/CreateTestDialog.tsx` | có (9 khung) | Gần đúng (doi-chieu-ghi-tay.md, 23/11: so chữ lại (3 khung): khớp) | phieu.spec.ts | Code D |
| TS-16 | Phiếu kiểm tra (danh sách + Kanban + lịch) | B | **Có màn** `/crm/phieu-kiem-tra` | có (15 khung) | Lệch → đã sửa (doi-chieu-ui-dao-tao.md, 08/12) | phieu.spec.ts | Code D |
| TS-17 | Phiếu kiểm tra (bản ghi) | A | **Có màn** `src/pages/phieu/TestDialogs.tsx` | có (5 khung) | Gần đúng (doi-chieu-ghi-tay.md, 23/11: so chữ lại (khung TS17): khớp) | phieu.spec.ts | Code D |
| KH-01 | Phụ huynh (danh sách) | B | **Có màn** `/crm/phu-huynh` | có (24 khung) | Gần đúng (doi-chieu-ui-nhom-a-kh-bh-tc.md, 08/12) | khach-hang.spec.ts | Code D |
| KH-02 | Phụ huynh (bản ghi) | B | **Có màn** `src/pages/khach-hang/ParentRecordPage.tsx` | có (45 khung) | Gần đúng (doi-chieu-ui-nhom-a-kh-bh-tc.md, 08/12) | khach-hang.spec.ts | Code D |
| KH-03 | Sửa phụ huynh (không có Tạo tay) | C | **Có màn** `src/pages/khach-hang/ParentRecordPage.tsx` | có (10 khung) | Gần đúng (doi-chieu-ui-nhom-a-kh-bh-tc.md, 08/12) | khach-hang.spec.ts | Code D |
| KH-04 | Học sinh (danh sách) | B | **Có màn** `/crm/hoc-sinh` | có (24 khung) | Gần đúng (doi-chieu-ui-nhom-a-kh-bh-tc.md, 08/12) | khach-hang.spec.ts | Code D |
| KH-05 | Học sinh (hồ sơ 360°) | B | **Có màn** `src/pages/khach-hang/StudentRecordPage.tsx` | có (70 khung) | Gần đúng (doi-chieu-ui-nhom-a-kh-bh-tc.md, 08/12) | khach-hang.spec.ts | Code D |
| KH-06 | Sửa học sinh (không có Tạo tay) | C | **Có màn** `src/pages/khach-hang/StudentRecordPage.tsx` | có (10 khung) | Gần đúng (doi-chieu-ui-nhom-a-kh-bh-tc.md, 08/12) | khach-hang.spec.ts | Code D |
| KH-07 | Gộp phụ huynh / học sinh trùng | C | **Có màn** `src/pages/khach-hang/ParentRecordPage.tsx` | có (24 khung) | Gần đúng (doi-chieu-ui-nhom-a-kh-bh-tc.md, 08/12) | — | Code D |
| BH-01 | Báo giá (danh sách) | B | **Có màn** `/crm/bao-gia` | có (16 khung) | Đúng (doi-chieu-cot-gop.md, 19/11) | bao-gia.spec.ts | Code C |
| BH-02 | Báo giá (bản ghi, dòng gói) | A | **Có màn** `src/pages/bao-gia/QuotationCreatePage.tsx` | có (65 khung) | Gần đúng (doi-chieu-ui-nhom-a-kh-bh-tc.md, 08/12) | bao-gia.spec.ts | Code C |
| BH-03 | Bản in / gửi báo giá cho phụ huynh | B | **Có màn** `src/pages/bao-gia/QuotationPrintPage.tsx` | có (4 khung) | Gần đúng (doi-chieu-ui-nhom-a-kh-bh-tc.md, 08/12) | bao-gia.spec.ts | Code C |
| BH-04 | Từ chối báo giá (lý do) | C | **Có màn** `src/pages/bao-gia/QuotationRecordPage.tsx` | không có khung | Đúng (doi-chieu-ui-ban-hang-thu-chi-c.md, 23/11) | bao-gia.spec.ts | Code C |
| BH-05 | Đơn hàng (bản ghi) | A | **Có màn** `src/pages/don-hang/OrderCreatePage.tsx` | có (91 khung) | Lệch → đã sửa (doi-chieu-ui-ban-hang-thu-chi-c.md, 23/11) | don-hang-ban-ghi.spec.ts | Code C |
| BH-06 | Đơn hàng (danh sách) | B | **Có màn** `/crm/don-hang` | có (16 khung) | Đúng (doi-chieu-cot-gop.md, 19/11) | don-hang-ban-ghi.spec.ts, don-hang.spec.ts | Code C |
| BH-07 | Duyệt / từ chối đơn hàng | B | **Có màn** `src/pages/don-hang/OrderApproveDialogs.tsx` | có (8 khung) | Đúng (doi-chieu-ui-ban-hang-thu-chi.md, 23/11) | don-hang-duyet.spec.ts, t4-duong-hoc-sinh-moi.spec.ts | Code C |
| BH-08 | Chọn lớp và ngày vào lớp cho dòng đơn | A | **Có màn** `src/pages/don-hang/OrderCreatePage.tsx` | có (20 khung) | Đúng (doi-chieu-ui-ban-hang-thu-chi.md, 23/11) | chon-lop-don.spec.ts | Code C |
| BH-09 | Bật "Cho học trước, đóng tiền sau" | B | **Có màn** `src/pages/don-hang/PayLaterDialog.tsx` | có (4 khung) | Đúng (doi-chieu-ui-nhom-a-kh-bh-tc.md, 08/12) | don-hang-cho-hoc-truoc.spec.ts | Code C |
| BH-10 | Huỷ đơn hàng (lý do) | C | **Có màn** `src/pages/don-hang/OrderRecordPage.tsx` | không có khung | Gần đúng (doi-chieu-ui-ban-hang-thu-chi-c.md, 23/11) | — | Code C |
| BH-11 | Cảnh báo cơ hội đã có đơn nháp | C | **Có màn** `src/pages/don-hang/OrderCreatePage.tsx` | không có khung | Đúng (doi-chieu-ui-ban-hang-thu-chi-c.md, 23/11) | don-hang-tao.spec.ts | Code C |
| BH-12 | Bản in đơn hàng | B | **Có màn** `src/pages/don-hang/OrderPrintPage.tsx` | không có khung | chưa kiểm | don-hang-ban-ghi.spec.ts | Code C |
| TC-01 | Phiếu thu (danh sách) | B | **Có màn** `/crm/phieu-thu` | có (17 khung) | Lệch → đã sửa (doi-chieu-ui-ban-hang-thu-chi.md, 23/11) | — | Code C |
| TC-02 | Phiếu thu (bản ghi) | A | **Có màn** `src/pages/phieu-thu/CreateReceiptDialog.tsx` | có (69 khung) | Lệch (chưa sửa) (doi-chieu-ui-ban-hang-thu-chi-c.md, 23/11) | phieu-thu-no-dau-ky.spec.ts, phieu-thu.spec.ts | Code C |
| TC-03 | Tạo phiếu thu từ đơn hàng | B | **Có màn** `src/pages/phieu-thu/CreateReceiptDialog.tsx` | có (6 khung) | Gần đúng (doi-chieu-ui-nhom-a-kh-bh-tc.md, 08/12) | phieu-thu.spec.ts, t4-duong-hoc-sinh-moi.spec.ts | Code C |
| TC-04 | Hàng chờ kế toán duyệt | B | **Có màn** `/crm/cho-ke-toan-duyet` | có (20 khung) | Lệch (chưa sửa) (doi-chieu-ghi-tay.md, 08/12: còn thiếu cột «Xử lý»; đang sửa ở KHO-VIEC 1.9 (Code C); gộp xong thì sửa dòng này) | — | Code C |
| TC-05 | Kế toán duyệt / từ chối phiếu thu | A | **Có màn** `src/pages/phieu-thu/ReceiptRecordPage.tsx` | có (24 khung) | Lệch (chưa sửa) (doi-chieu-ui-ban-hang-thu-chi-c.md, 23/11) | phieu-thu.spec.ts, t4-duong-hoc-sinh-moi.spec.ts | Code C |
| TC-06 | Huỷ phiếu thu (lý do) | C | **Có màn** `src/pages/phieu-thu/ReceiptRecordPage.tsx` | không có khung | Đúng (doi-chieu-ui-ban-hang-thu-chi-c.md, 23/11) | — | Code C |
| TC-07 | Bản in phiếu thu / biên nhận | B | **Có màn** `src/pages/phieu-chi/VoucherPrintPage.tsx` | có (4 khung) | Gần đúng (doi-chieu-ui-nhom-a-kh-bh-tc.md, 08/12) | phieu-thu.spec.ts | Code C |
| TC-08 | Khoản tiền vào (sổ thu tiền) | B | **Có màn** `/crm/khoan-tien-vao` | có (20 khung) | Đúng (doi-chieu-ui-ban-hang-thu-chi.md, 23/11) | thu-tien.spec.ts | Code C |
| TC-09 | Đảo khoản tiền (lý do) | B | **Có màn** `src/pages/thu-tien/TreasuryListPages.tsx` | có (8 khung) | Gần đúng (doi-chieu-ui-ban-hang-thu-chi-c.md, 23/11) | cskh-khieu-nai-bao-luu.spec.ts, duong-ke-toan.spec.ts | Code C |
| TC-13 | Công nợ (đơn chưa thu đủ) | B | **Có màn** `/crm/cong-no` | có (16 khung) | Đúng (doi-chieu-ui-ban-hang-thu-chi.md, 23/11) | thu-tien.spec.ts | Code C |
| TC-15 | Đối soát thu tiền | B | **Có màn** `/crm/doi-soat-thu-tien` | có (16 khung) | Lệch (chưa sửa) (doi-chieu-ghi-tay.md, 23/11: đúng nhãn (TC15, _tai, _trong, _khong_quyen); khung có nút «Xuất» ở đầu trang, màn chưa có (cần hàm xuất có nhật ký như BC-08)) | duong-ke-toan.spec.ts | Code C |
| GV-15 | Chấm kiểm tra đầu vào | B | **Có màn** `src/pages/gv/TeacherTodoPage.tsx` | có (10 khung) | Đúng (doi-chieu-ui-cong-giao-vien.md, 19/11) | — | Code E |
| QT-14 | Ngày nghỉ lễ | B | **Có màn** `/crm/cau-hinh/ngay-nghi` | không có khung | chưa kiểm | ngay-nghi.spec.ts | Code C |
| QT-15 | Cấu hình người duyệt ticket theo nhóm con | B | **Có màn** `/crm/cau-hinh/nguoi-duyet-ticket` | không có khung | chưa kiểm | — | Code C |
| QT-16 | Giáo viên, trợ giảng (hồ sơ dạy) | B | **Có màn** `/crm/quan-tri/giao-vien` | không có khung | chưa kiểm | ho-so-day.spec.ts | Code C |
| CH-05 | Khung chương trình (danh sách phiên bản) | B | **Có màn** `/crm/cau-hinh/khung-chuong-trinh` | có (14 khung) | Đúng (doi-chieu-ghi-tay.md, 23/11: 7 khung: khớp chữ, nút, hộp Tạo bản mới/Ngừng, trạng thái trống/tải/quyền) | khung-trang-cau-hinh.spec.ts, lop.spec.ts | Code C |
| CH-06 | Khung chương trình (danh sách bài học) | B | **Có màn** `src/pages/khung-chuong-trinh/CurriculumFramePage.tsx` | có (14 khung) | Gần đúng (doi-chieu-ghi-tay.md, 23/11: 7 khung: khớp; lệch có chủ đích: kéo tay nắm → nút Lên/Xuống; «Nhập từ file» chỉ nút mờ (thiếu khuôn T5)) | khung-trang-cau-hinh.spec.ts | Code C |
| KH-08 | Lên khối đầu năm học (hàng loạt) | C | **Có màn** `/crm/len-khoi-dau-nam` | không có khung | Đúng (doi-chieu-ghi-tay.md, 23/11: đúng luật và khuôn K08 (xem trước từng em, loại trừ, xác nhận, hoàn tác theo tham số, chỉ Admin); không có khung canvas) | len-khoi-dau-nam.spec.ts | Code D |
| TC-10 | Phiếu chi (danh sách) | B | **Có màn** `/crm/phieu-chi` | có (16 khung) | Đúng (doi-chieu-ui-nhom-a-kh-bh-tc.md, 08/12) | phieu-chi-so-du.spec.ts | Code C |
| TC-11 | Phiếu chi (bản ghi) | B | **Có màn** `src/pages/phieu-chi/VoucherRecordPage.tsx` | có (12 khung) | Gần đúng (doi-chieu-ui-nhom-a-kh-bh-tc.md, 08/12) | phieu-chi-so-du.spec.ts | Code C |
| TC-12 | Bản in phiếu chi | C | **Có màn** `src/pages/phieu-chi/VoucherPrintPage.tsx` | không có khung | Lệch → đã sửa (doi-chieu-ui-ban-hang-thu-chi-c.md, 23/11) | — | Code C |
| TC-14 | Số dư khách hàng (tiền dư giữ lại) | C | **Có màn** `/crm/so-du-khach-hang` | không có khung | Gần đúng (doi-chieu-ghi-tay.md, 23/11: danh sách và lịch sử đúng luật; nút «Cấn vào đơn mới» nằm ở đơn hàng (TC-16); không có khung) | phieu-chi-so-du.spec.ts | Code C |
| TC-16 | Dùng số dư khách hàng cho đơn mới | C | **Có màn** `src/pages/don-hang/UseBalanceDialog.tsx` | không có khung | Đúng (doi-chieu-ui-ban-hang-thu-chi-c.md, 23/11) | don-hang-dung-so-du.spec.ts | Code C |
| TC-17 | Quản lý duyệt phiếu thu | B | **Có màn** `src/features/approver-reassign/ReassignApproverDialog.tsx` | có (9 khung) | Lệch → đã sửa (doi-chieu-ui-ban-hang-thu-chi-c.md, 23/11) | — | Code C |
| GD-01 | Ghi danh (danh sách) | B | **Có màn** `/crm/ghi-danh` | có (16 khung) | Đúng (doi-chieu-ui-dao-tao.md, 08/12) | ghi-danh.spec.ts, t4-duong-hoc-sinh-moi.spec.ts | Code A |
| GD-02 | Ghi danh (bản ghi) | A | **Có màn** `src/pages/ghi-danh/AssignClassDialog.tsx` | có (36 khung) | Lệch (chưa sửa) (doi-chieu-ui-ban-hang-thu-chi.md, 23/11) | ghi-danh.spec.ts | Code A |
| GD-03 | Xếp lớp cho ghi danh (theo nhóm hoặc theo lớp) | A | **Có màn** `src/pages/ghi-danh/AssignClassDialog.tsx` | có (24 khung) | Đúng (doi-chieu-ui-ban-hang-thu-chi.md, 23/11) | duong-di-hoc-sinh.spec.ts, ghi-danh-nhom.spec.ts | Code A |
| GD-04 | Sổ giờ của ghi danh | B | **Có màn** `src/pages/ghi-danh/EnrollmentLedgerPage.tsx` | có (16 khung) | Lệch → đã sửa (doi-chieu-ui-dao-tao.md, 08/12) | ghi-danh-dieu-chinh-gio.spec.ts, ghi-danh.spec.ts | Code A |
| GD-05 | Điều chỉnh giờ (dòng ngược dấu, bắt buộc lý do) | B | **Có màn** `src/pages/ghi-danh/AdjustHoursDialog.tsx` | có (4 khung) | Gần đúng (doi-chieu-ui-nhom-a-kh-bh-tc.md, 08/12) | ghi-danh-dieu-chinh-gio.spec.ts, ghi-danh.spec.ts | Code A |
| GD-06 | ~~Hàng chờ xếp lớp~~ **(27/11: bỏ màn)** | B | **Bỏ** (anh chốt bỏ, xem bản đồ; chỉ có DB `20261110000101_d1b_ghi_danh_so_gio.sql`) | có (16 khung) | Đúng (doi-chieu-ui-dao-tao.md, 08/12) | — | Code A |
| GD-07 | Sắp hết giờ / dự báo hết giờ | B | **Có màn** `/crm/sap-het-gio` | có (16 khung) | Lệch → đã sửa (doi-chieu-ui-dao-tao.md, 08/12) | sap-het-gio.spec.ts | Code A |
| TT-01 | Phiếu tái tục (danh sách / kanban L1–L8) | B | **Có màn** `/crm/tai-tuc` | có (10 khung) | Lệch → đã sửa (doi-chieu-ui-tai-tuc.md, 19/11) | — | Code B |
| TT-02 | Phiếu tái tục (bản ghi) | B | **Có màn** `src/pages/tai-tuc/UpsaleListPage.tsx` | có (16 khung) | Gần đúng (doi-chieu-ui-nhom-a-kh-bh-tc.md, 08/12) | tai-tuc.spec.ts | Code B |
| TT-03 | Tạo phiếu tái tục thủ công | C | **Có màn** `src/pages/tai-tuc/CreateUpsaleDialog.tsx` | có (2 khung) | Gần đúng (doi-chieu-ui-nhom-a-kh-bh-tc.md, 08/12) | ghi-danh.spec.ts | Code B |
| LOP-01 | Lớp (danh sách / kanban theo bước duyệt) | B | **Có màn** `/crm/lop` | có (17 khung) | Lệch → đã sửa (doi-chieu-ui-dao-tao.md, 08/12) | lop.spec.ts | Code A |
| LOP-02 | Lớp (bản ghi) | A | **Có màn** `src/pages/lop/ClassRecordPage.tsx` | có (27 khung) | Gần đúng (doi-chieu-ghi-tay.md, 21/11: so lại (#407, #420, #471)) | lop.spec.ts | Code A |
| LOP-03 | Tạo / sửa lớp (chỉ ở Nháp, Từ chối) | B | **Có màn** `src/pages/lop/ClassFormPage.tsx` | có (26 khung) | Gần đúng (doi-chieu-ghi-tay.md, 21/11: so lại (#407)) | lop.spec.ts | Code A |
| LOP-04 | Thời khoá biểu lớp **(đã gộp vào LOP-03, 26/10, R-LOP-10)** | A | **Có màn** `src/pages/lop/ClassFormPage.tsx` | không có khung | Gần đúng (doi-chieu-ghi-tay.md, 21/11: gộp vào LOP-03, so cùng LOP-03) | — | Code A |
| LOP-05 | Trình / xác nhận / duyệt / từ chối lớp | B | **Có màn** `src/pages/lop/ClassRecordPage.tsx` | có (12 khung) | Gần đúng (doi-chieu-ui-lop-buoi-gv.md, 19/11) | lop.spec.ts | Code A |
| LOP-06 | Đóng / huỷ lớp (bị chặn thì liệt kê lý do) | B | **Có màn** `src/pages/lop/ClassRecordPage.tsx` | có (6 khung) | Gần đúng (doi-chieu-ui-lop-buoi-gv.md, 19/11) | lop.spec.ts | Code A |
| LOP-07 | Đổi giáo viên và sinh lại buổi chưa diễn ra **(đã gộp vào LOP-03, 26/10, R-LOP-10, R-LOP-11)** | B | **Có màn** `src/pages/lop/ClassFormPage.tsx` | không có khung | Gần đúng (doi-chieu-ghi-tay.md, 21/11: gộp vào LOP-03, so cùng LOP-03) | lop.spec.ts | Code A |
| LOP-08 | Lịch tuần cơ sở (theo phòng, giáo viên) | A | **Có màn** `/crm/lich-tuan` | có (9 khung) | Lệch → đã sửa (doi-chieu-ui-lop-buoi-gv.md, 19/11) | lich-tuan-truong-cs.spec.ts, lop.spec.ts | Code A |
| LOP-09 | Danh sách học sinh của lớp (dòng xếp lớp) | C | **Có màn** `src/pages/lop/ClassStudentsPage.tsx` | có (4 khung) | Gần đúng (doi-chieu-ghi-tay.md, không rõ ngày: #415) | duong-di-hoc-sinh.spec.ts | Code A |
| LOP-10 | Đổi lịch cố định của lớp đã duyệt **(đã gộp vào LOP-03, 26/10, R-LOP-10)** | B | **Có màn** `src/pages/lop/ClassFormPage.tsx` | không có khung | Gần đúng (doi-chieu-ghi-tay.md, 21/11: gộp vào LOP-03, so cùng LOP-03) | — | Code A |
| BUOI-01 | Buổi học (danh sách, mặc định hôm nay) | B | **Có màn** `/crm/buoi-hoc` | có (8 khung) | Đúng (doi-chieu-ui-dao-tao.md, 08/12) | buoi-a.spec.ts, buoi-b.spec.ts | Code A |
| BUOI-02 | Buổi học (bản ghi) | A | **Có màn** `src/pages/buoi/ProxyAttendanceDialog.tsx` | có (16 khung) | Gần đúng (doi-chieu-ui-lop-buoi-gv.md, 19/11) | buoi-a.spec.ts, buoi-done.spec.ts | Code A |
| BUOI-03 | Điểm danh phía vận hành + lý do liên hệ | B | **Có màn** `src/pages/buoi/SessionOpsPage.tsx` | có (8 khung) | Đúng (doi-chieu-ui-cong-giao-vien.md, 19/11) | buoi-a.spec.ts, duong-di-hoc-sinh.spec.ts | Code A |
| BUOI-04 | Huỷ buổi (trung tâm huỷ / học sinh huỷ lớp riêng) | A | **Có màn** `src/pages/buoi/CancelSessionDialog.tsx` | có (6 khung) | Gần đúng (doi-chieu-ui-lop-buoi-gv.md, 19/11) | buoi-b.spec.ts, yeu-cau-buoi.spec.ts | Code A |
| BUOI-05 | Dời một buổi (đổi ngày, giờ, phòng) | B | **Có màn** `src/pages/buoi/MoveSessionDialog.tsx` | có (2 khung) | Đúng (doi-chieu-ui-lop-buoi-gv.md, 19/11) | buoi-b.spec.ts | Code A |
| BUOI-06 | Thêm học sinh học thử vào buổi | B | **Có màn** `src/pages/buoi/AddTrialDialog.tsx` | có (2 khung) | Đúng (doi-chieu-ui-lop-buoi-gv.md, 19/11) | buoi-hoc-thu.spec.ts | Code A |
| BUOI-07 | Yêu cầu học bù (tạo) | B | **Có màn** `src/pages/yeu-cau-buoi/SessionRequestMakeupPage.tsx` | có (11 khung) | Gần đúng (doi-chieu-ui-dao-tao.md, 08/12) | yeu-cau-buoi.spec.ts | Code A |
| BUOI-08 | Yêu cầu buổi củng cố (tạo) | B | **Có màn** `src/pages/yeu-cau-buoi/SessionRequestCreatePage.tsx` | có (11 khung) | Gần đúng (doi-chieu-ui-lop-buoi-gv.md, 19/11) | yeu-cau-buoi.spec.ts | Code A |
| BUOI-09 | Yêu cầu học bổ trợ (tạo từ lớp) | B | **Có màn** `src/pages/yeu-cau-buoi/SessionRequestListPage.tsx` | có (11 khung) | Gần đúng (doi-chieu-ui-lop-buoi-gv.md, 19/11) | yeu-cau-buoi.spec.ts | Code A |
| BUOI-10 | Yêu cầu buổi (danh sách + duyệt) | B | **Có màn** `/crm/yeu-cau-buoi` | có (10 khung) | Đúng (doi-chieu-ui-dao-tao.md, 08/12) | yeu-cau-buoi.spec.ts | Code A |
| BUOI-11 | Điểm danh **(26/11: gộp BUOI-11 và BUOI-15; 27/11: đã làm, #845; 28/11: đổi thành một bảng; 29/11: đã dựng, mig 714)** | B | **Có màn** `/crm/diem-danh` | có (8 khung) | Đúng (doi-chieu-ui-lop-buoi-gv.md, 19/11) | buoi-a.spec.ts | Code A |
| BUOI-12 | Theo dõi buổi chưa Done, GV chưa hoàn tất **(26/11: không còn màn riêng; chưa làm trong mã)** | B | **Có màn** `/crm/buoi-chua-done` | có (8 khung) | Đúng (doi-chieu-ui-dao-tao.md, 08/12) | buoi-b.spec.ts, buoi-done.spec.ts | Code A |
| BUOI-13 | Đổi giáo viên / trợ giảng cho một buổi (dạy thay) | B | **Có màn** `src/pages/buoi/ChangeStaffDialog.tsx` | có (2 khung) | Đúng (doi-chieu-ui-lop-buoi-gv.md, 19/11) | buoi-doi-giao-vien.spec.ts | Code A |
| BUOI-14 | Sửa điểm danh sau khi buổi Done | C | **Có màn** `src/pages/buoi/CorrectAttendanceDialog.tsx` | có (2 khung) | Đúng (doi-chieu-ui-lop-buoi-gv.md, 19/11) | buoi-sua-diem-danh.spec.ts | Code A |
| CS-01 | Ticket (danh sách / kanban theo bước) | B | **Có màn** `/crm/ticket` | có (9 khung) | Lệch (chưa sửa) (doi-chieu-ui-cham-soc-khach-hang.md, 19/11) | ticket-danh-sach.spec.ts | Code B |
| CS-02 | Ticket đề nghị (bản ghi) | A | **Có màn** `src/pages/ticket/TicketRecordPage.tsx` | có (3 khung) | Lệch → đã sửa (doi-chieu-ui-cham-soc-khach-hang.md, 19/11) | phieu-bao-luu-toan-luong.spec.ts | Code B |
| CS-03 | Ticket khiếu nại (bản ghi) | A | **Có màn** `src/pages/ticket/TicketRecordPage.tsx` | có (17 khung) | Lệch → đã sửa (doi-chieu-ui-cham-soc-khach-hang.md, 19/11) | don-hang-dung-so-du.spec.ts | Code B |
| CS-04 | Tạo ticket (chọn loại, nhóm, nhóm con) | B | **Có màn** `src/pages/ghi-danh/EnrollmentRecordPage.tsx` | có (9 khung) | Gần đúng (doi-chieu-ghi-tay.md, không rõ ngày: so khung CSN03 (#264); chưa mở staging) | — | Code B |
| CS-05 | Thực hiện hoàn tiền (bảng tính hoàn) | A | **Có màn** `/crm/phieu-nghiep-vu` | có (5 khung) | chưa kiểm | — | Code B |
| CS-06 | Thực hiện chuyển lớp (cùng môn) | B | **Có màn** `src/pages/phieu/TaskRecordPage.tsx` | có (33 khung) | Lệch → đã sửa (doi-chieu-ui-cham-soc-khach-hang.md, 19/11) | cskh-khieu-nai-bao-luu.spec.ts | Code B |
| CS-07 | Thực hiện chuyển cơ sở | B | **Có màn** `/crm/phieu-chuyen-co-so-den` | có (3 khung) | chưa kiểm | phieu-chuyen-co-so.spec.ts | Code B |
| CS-08 | Duyệt / từ chối ticket (từng cấp) | B | **Có màn** `src/pages/phieu/TaskRecordPage.tsx` | có (7 khung) | Gần đúng (doi-chieu-ghi-tay.md, không rõ ngày: so khung CSN05, CSN06 (#268, #295, #390); chưa mở staging) | cskh-khieu-nai-bao-luu.spec.ts | Code B |
| CS-09 | Thực hiện bảo lưu (mới, gia hạn, quay lại sớm) | B | **Có màn** `src/pages/phieu/BusinessTaskDialog.tsx` | có (5 khung) | Gần đúng (doi-chieu-ghi-tay.md, không rõ ngày: so khung CSN06b (#237, #295); chưa mở staging) | — | Code B |
| CS-10 | Thực hiện chuyển phí (sang môn khác, anh chị em, gói khác) | B | **Chỉ có DB** `20261119000479_qt15_nguoi_duyet_ticket_hieu_luc.sql` | có (6 khung) | chưa kiểm | gv-ticket.spec.ts, phieu-chuyen-phi-dung-hoc.spec.ts | Code B |
| CS-11 | Thực hiện đổi lịch học (dời buổi, đổi ca, xin học bù) | B | **Có màn** `src/pages/phieu/ScheduleTaskDialog.tsx` | không có khung | chưa kiểm | — | Code B |
| CS-12 | Từ chối / khách huỷ ticket (lý do) | C | **Chưa có** | không có khung | chưa kiểm | ticket.spec.ts | Code B |
| CS-13 | Nâng cấp / mở lại khiếu nại | C | **Có màn** `src/pages/ticket/TicketRecordPage.tsx` | không có khung | chưa kiểm | cskh-khieu-nai-bao-luu.spec.ts | Code B |
| CS-14 | Thực hiện dừng học (ticket nhóm Dừng học) | C | **Chỉ có DB** `20261119000427_c60_dung_hoc_qua_phieu.sql` | không có khung | chưa kiểm | phieu-chuyen-phi-dung-hoc.spec.ts | Code B |
| CH-07 | Rubric nhận xét (tiêu chí, mô tả mức 1–5, theo môn) | B | **Có màn** `/crm/cau-hinh/rubric` | có (14 khung) | Gần đúng (doi-chieu-ghi-tay.md, 23/11: 7 khung: khớp; lệch luật: tab Câu mẫu theo R-V2-39; chưa có Ngừng/Dùng lại tiêu chí (khung không có nút)) | khung-trang-cau-hinh.spec.ts | Code C |
| CS-16 | ~~Nhận xét chờ gửi phụ huynh~~ **(Bỏ 30/11)** (28/11 anh bỏ mục menu; 30/11 anh chốt bỏ màn: GV tự xuất và gửi Zalo, CSKH không có danh sách này, R-V2-40) | B | **Bỏ** (anh chốt bỏ, xem bản đồ; chỉ có DB `20261123000622_cs16_nhan_xet_cho_gui.sql`) | không có khung | chưa kiểm | — | Code B |
| GV-01 | Khung cổng giáo viên (điện thoại: thanh dưới · laptop: menu trái thu gọn) | B | **Có màn** `src/layout/TeacherShell.tsx` | có (4 khung) | Gần đúng (doi-chieu-ghi-tay.md, 11/12: dựng lại theo canvas «Cổng Giáo viên» 10/12 (#1234): thanh bên sáng, có chuông; menu giữ đủ 5 mục (canvas vẽ 2)) | auth.spec.ts, gv-lich-day.spec.ts | Code E |
| GV-02 | Hôm nay (buổi dạy, việc sắp trễ hạn) | A | **Có màn** `src/pages/gv/TeacherTodayPage.tsx` | có (9 khung) | Gần đúng (doi-chieu-ghi-tay.md, 11/12: S01 Trang chủ theo canvas 10/12 (#1234): số tổng quan theo tháng, không đường xu hướng; không dòng «Buổi quá hạn» (R-V2-37)) | — | Code E |
| GV-03 | Lịch dạy (tuần, tháng) | B | **Có màn** `src/pages/gv/TeacherSchedulePage.tsx` | có (8 khung) | Gần đúng (doi-chieu-ghi-tay.md, 11/12: S02, S02a–c Lịch dạy theo canvas 10/12 (#1234): thanh tìm và bộ lọc giữ khuôn danh sách chung) | gv-lich-day.spec.ts | Code E |
| GV-04 | Buổi dạy (tổng quan các bước cần làm) | A | **Có màn** `src/pages/gv/SessionOverviewPage.tsx` | có (16 khung) | Gần đúng (doi-chieu-ghi-tay.md, 11/12: S03 Buổi dạy theo canvas 10/12 (#1236): không chip «Xin nghỉ» (R-DD-05); thanh bước theo canvas (#1239); có «Buổi trước», «BTVN cần chấm», tổng số buổi (#1238, #1242)) | gv-cham-kiem-tra.spec.ts, gv-hoan-tat.spec.ts | Code E |
| GV-05 | Điểm danh (4 trạng thái) | A | **Có màn** `src/pages/gv/TeacherAttendancePage.tsx` | có (14 khung) | Gần đúng (doi-chieu-ghi-tay.md, 11/12: S05 Điểm danh theo canvas 10/12 (#1236): không ô «Ghi chú», không «Lưu nháp», «Làm lại» (tự lưu)) | buoi-a.spec.ts, gv-diem-danh.spec.ts | Code E |
| GV-06 | Nội dung buổi + giao BTVN | B | **Có màn** `src/pages/gv/SessionContentPage.tsx` | có (16 khung) | Gần đúng (doi-chieu-ghi-tay.md, 11/12: S06 Nội dung buổi theo canvas 10/12 (#1237): không trình soạn chữ (dữ liệu là các dòng); không «Đây là buổi Kiểm tra» (loại buổi do vận hành đặt); không ô «Không giao BTVN» (R-V2-35)) | gv-noi-dung.spec.ts, t4-duong-hoc-sinh-moi.spec.ts | Code E |
| GV-07 | Chấm nhận xét từng em | A | **Có màn** `src/pages/gv/ReviewGradingPage.tsx` | có (35 khung) | Gần đúng (doi-chieu-ghi-tay.md, 11/12: S07 Nhận xét theo canvas 10/12 (#1237): laptop bảng cả lớp; không «Xem mô tả tiêu chí», «Đánh dấu đã xong»; BTVN buổi trước chấm ở bước «Chấm BTVN cũ». S08 Chấm kiểm tra (#1237): laptop mỗi em một dòng) | gv-cham-btvn.spec.ts, gv-cham-kiem-tra.spec.ts | Code E |
| GV-08 | Chấm BTVN của buổi trước (5 trạng thái) | A | **Có màn** `src/pages/gv/HomeworkGradingPage.tsx` | có (25 khung) | Gần đúng (doi-chieu-ghi-tay.md, 11/12: S09 Chấm BTVN theo canvas 10/12 (#1237, #1239): điểm thang 1–5 theo R-GV-11 (canvas vẽ thang 10); không «Làm lại», «Lưu nháp» (tự lưu)) | gv-cham-btvn.spec.ts, gv-gio-day.spec.ts | Code E |
| GV-09 | Kiểm còn thiếu (QĐ-Đ21) | B | **Có màn** `src/pages/gv/CompleteDialog.tsx` | có (6 khung) | Gần đúng (doi-chieu-ui-cong-giao-vien.md, 19/11) | gv-diem-danh.spec.ts, gv-hoan-tat.spec.ts | Code E |
| GV-10 | Lớp của tôi (danh sách) | B | **Có màn** `src/pages/gv/TeacherClassesPage.tsx` | có (8 khung) | Đúng (doi-chieu-ui-cong-giao-vien.md, 19/11) | gv-chi-tiet-lop.spec.ts, gv-lop-cua-toi.spec.ts | Code E |
| GV-11 | Lớp (chi tiết cho giáo viên) | B | **Có màn** `src/pages/gv/TeacherClassPage.tsx` | có (8 khung) | Gần đúng (doi-chieu-ui-lop-buoi-gv.md, 19/11) | gv-cham-btvn.spec.ts, gv-chi-tiet-lop.spec.ts | Code E |
| GV-12 | Việc cần làm / quá hạn | B | **Có màn** `src/pages/gv/TeacherTodoPage.tsx` | có (8 khung) | Đúng (doi-chieu-ui-cong-giao-vien.md, 19/11) | gv-viec-can-lam.spec.ts | Code E |
| GV-13 | Hồ sơ học sinh cho giáo viên (GV2-05, đợt 1: Tổng quan, Chuyên cần, Lời nhắn) | C | **Có màn** `src/pages/gv/TeacherStudentPage.tsx` | có (8 khung) | Đúng (doi-chieu-ui-cong-giao-vien.md, 19/11) | gv-chi-tiet-lop.spec.ts, gv-gio-day.spec.ts | Code E |
| GV-14 | Tạo ticket từ cổng giáo viên + ticket lớp tôi | B | **Có màn** `src/pages/gv/TeacherTicketCreatePage.tsx` | có (12 khung) | Đúng (doi-chieu-ui-cong-giao-vien.md, 19/11) | gv-ticket.spec.ts | Code E |
| GV-16 | Giờ dạy của tôi (căn cứ lương) | B | **Có màn** `src/pages/gv/TeacherReportPage.tsx` | có (12 khung) | Lệch → đã sửa (doi-chieu-ui-cong-giao-vien.md, 19/11) | gv-gio-day.spec.ts | Code E |
| BC-08 | Giáo viên trễ hạn hằng tháng | B | **Có màn** `/crm/bao-cao/giao-vien-tre-han` | có (10 khung) | Lệch (chưa sửa) (doi-chieu-ghi-tay.md, 23/11: 5 khung: khớp bảng, thẻ tổng, trống, tải; chưa có «Xuất CSV»; chữ trang không quyền chưa theo khung) | bc08-tre-han.spec.ts | Code D |
| BC-09 | Giờ dạy giáo viên (căn cứ tính lương) | B | **Có màn** `/crm/bao-cao/gio-day` | có (16 khung) | Lệch (chưa sửa) (doi-chieu-ghi-tay.md, 23/11: 8 khung: khớp bảng, trống, tải; chưa có Chốt tháng, trạng thái Chưa chốt/Đã chốt, hộp Chốt, Xuất CSV) | bc09-gio-day.spec.ts | Code D |
| CHUNG-23 | Đăng nhập phụ huynh | C | **Tạm dừng** (anh dừng 08/12; có màn `src/pages/tai-khoan-phu-huynh/ParentAccountPage.tsx`) | có (3 khung) | chưa kiểm | — | Code D |
| QT-17 | Tài khoản phụ huynh (cấp, khoá, mở khoá, đặt lại) | C | **Tạm dừng** (anh dừng 08/12; có màn `/crm/quan-tri/tai-khoan-phu-huynh`) | có (8 khung) | chưa kiểm | hoc-nop-bai.spec.ts, tai-khoan-phu-huynh.spec.ts | Code C |
| QT-18 | Nhập dữ liệu cũ (chọn loại, tải file CSV, xem trước từng dòng, nạp, tải dòng lỗi) | B | **Có màn** `/crm/quan-tri/nhap-du-lieu` | có (10 khung) | Đúng (ra-ui-quan-tri-d50.md, 19/11) | khung-trang-cau-hinh.spec.ts, nhap-du-lieu.spec.ts | Code C |
| GV-17 | Giao bài trên LMS (đề, tệp, hạn nộp) | B | **Tạm dừng** (anh dừng 08/12; có màn `src/pages/gv/LmsAssignmentFormPage.tsx`) | không có khung | chưa kiểm | gv-lms-giao-bai.spec.ts | Code E |
| GV-18 | Chấm bài nộp online | B | **Tạm dừng** (anh dừng 08/12; có màn `src/pages/gv/LmsGradingListPage.tsx`) | không có khung | chưa kiểm | gv-lich-day.spec.ts, gv-lms-cham-bai.spec.ts | Code E |
| HT-01 | Trang chủ học sinh | A | **Tạm dừng** (anh dừng 08/12; có màn `src/pages/hoc/StudentHomePage.tsx`) | có (8 khung) | chưa kiểm | phieu-chi-so-du.spec.ts, phieu-thu-no-dau-ky.spec.ts | tạm dừng |
| HT-02 | Bài tập (cần làm, đã nộp, đã chấm) | B | **Tạm dừng** (anh dừng 08/12; có màn `src/pages/hoc/StudentAssignmentsPage.tsx`) | có (12 khung) | chưa kiểm | auth.spec.ts | tạm dừng |
| HT-03 | Chi tiết bài tập | B | **Tạm dừng** (anh dừng 08/12; có màn `src/pages/hoc/StudentAssignmentPage.tsx`) | có (10 khung) | chưa kiểm | — | tạm dừng |
| HT-04 | Nộp bài (chụp ảnh, tải tệp) | A | **Tạm dừng** (anh dừng 08/12; có màn `src/pages/hoc/StudentAssignmentPage.tsx`) | có (16 khung) | chưa kiểm | hoc-nop-bai.spec.ts | tạm dừng |
| HT-05 | Kết quả bài và nhận xét | B | **Tạm dừng** (anh dừng 08/12; có màn `src/pages/hoc/StudentAssignmentPage.tsx`) | có (8 khung) | chưa kiểm | gv-lms-cham-bai.spec.ts | tạm dừng |
| HT-06 | Lịch học của em | B | **Tạm dừng** (anh dừng 08/12; có màn `src/pages/hoc/StudentSchedulePage.tsx`) | có (8 khung) | chưa kiểm | phieu-thu.spec.ts | tạm dừng |
| HT-07 | Kết quả học tập (tiêu chí theo thời gian) | B | **Tạm dừng** (anh dừng 08/12; có màn `src/pages/hoc/StudentResultsPage.tsx`) | có (8 khung) | chưa kiểm | — | tạm dừng |
| HT-08 | Nhận xét các buổi học | C | **Tạm dừng** (anh dừng 08/12; có màn `src/pages/hoc/StudentHomePage.tsx`) | có (8 khung) | chưa kiểm | — | tạm dừng |
| HT-09 | Khung cổng học tập (điện thoại: thanh dưới · laptop: menu trái, nội dung một cột giữa trang) | B | **Tạm dừng** (anh dừng 08/12; chưa có màn) | có (4 khung) | chưa kiểm | so-sanh.spec.ts | tạm dừng |
| PH-01 | Trang chủ phụ huynh (các con) | B | **Tạm dừng** (anh dừng 08/12; có màn `src/pages/ph/ParentHomePage.tsx`) | có (8 khung) | chưa kiểm | — | tạm dừng |
| PH-02 | Kết quả và nhận xét của con | B | **Tạm dừng** (anh dừng 08/12; có màn `src/pages/ph/ParentResultsPage.tsx`) | có (10 khung) | chưa kiểm | — | tạm dừng |
| PH-03 | Học phí và giờ học của con | B | **Tạm dừng** (anh dừng 08/12; có màn `src/pages/ph/ParentFeesPage.tsx`) | có (12 khung) | chưa kiểm | — | tạm dừng |
| PH-04 | Gửi đề nghị / khiếu nại và theo dõi | B | **Tạm dừng** (anh dừng 08/12; có màn `src/pages/ph/ParentRequestsPages.tsx`) | có (20 khung) | chưa kiểm | — | tạm dừng |
| PH-05 | Lịch học của con | B | **Tạm dừng** (anh dừng 08/12; có màn `src/pages/ph/ParentSchedulePage.tsx`) | có (8 khung) | chưa kiểm | — | tạm dừng |
| BC-01 | Tổng quan Ban giám đốc | A | **Có màn** `/crm/bao-cao/tong-quan` | không có khung | chưa kiểm | — | Code D |
| BC-02 | Báo cáo tuyển sinh (phễu lead → đăng ký) | Looker (không vẽ) | **Chỉ có DB** `20261116000214_bao_cao_view.sql` | không có khung | chưa kiểm | — | Code D |
| BC-03 | Doanh thu ghi nhận theo buổi Done | Looker (không vẽ) | **Chỉ có DB** `20261116000214_bao_cao_view.sql` | không có khung | chưa kiểm | — | Code D |
| BC-04 | Thu tiền và giờ chưa dạy (quỹ giờ còn) | Looker (không vẽ) | **Chỉ có DB** `20261116000214_bao_cao_view.sql` | không có khung | chưa kiểm | — | Code D |
| BC-05 | Tái tục | Looker (không vẽ) | **Chỉ có DB** `20261116000214_bao_cao_view.sql` | không có khung | chưa kiểm | — | Code D |
| BC-06 | Sĩ số, lấp đầy lớp, chuyên cần | Looker (không vẽ) | **Chỉ có DB** `20261116000214_bao_cao_view.sql` | không có khung | chưa kiểm | — | Code D |
| BC-07 | BTVN (tỉ lệ làm bài, điểm TB) | Looker (không vẽ) | **Chỉ có DB** `20261116000214_bao_cao_view.sql` | không có khung | chưa kiểm | — | Code D |
| BC-10 | Báo cáo ticket | Looker (không vẽ) | **Chỉ có DB** `20261116000214_bao_cao_view.sql` | không có khung | chưa kiểm | — | Code D |
