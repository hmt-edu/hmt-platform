# Nạp dữ liệu cũ theo loại (màn Nhập, chỉ Admin)

Luật: `docs/spec/04` mục 14, R-V2-29 đến R-V2-34 (anh Trường chốt 04/11/2026, Đ285). File mẫu dữ liệu giả `HMT5_FILE_MAU_NAP_DU_LIEU_GIA.xlsx` nằm trong `_inbox/` (không commit). Thứ tự nạp: Người dùng, Lớp, **Phụ huynh, Học sinh**, Ghi danh, Số dư, Cơ hội, Phiếu test. T4a (migration 068) làm Phụ huynh và Học sinh; T4b (migration 069, Edge Function `import-users`) làm Người dùng; các loại còn lại làm ở các bước sau.

## Quy tắc chung (mọi loại)
- Giao diện đọc file, gửi tối đa `import_max_rows` hàng (Cài đặt, mặc định 300 từ migration 216, 1 đến 5000) dạng JSON; quá thì chặn cả lô.
- **Xem trước rồi nạp:** cùng một hàm, `p_commit = false` chạy hết rồi hoàn tác nên kết quả luôn khớp nạp thật.
- Mỗi dòng có trạng thái: `HOP_LE` (nạp), `TRUNG` (đã có, bỏ qua, nêu mã hồ sơ có sẵn), `LOI` (kèm câu tiếng Việt). Dòng lỗi và trùng không chặn dòng hợp lệ (nhóm CRM). Nạp lại thì dòng đã nạp thành `TRUNG`: **không ghi đè, không gộp**.
- Mã cũ (`ma_cu`) lưu vào `legacy_ref`, có chỉ mục. Mã mới cấp theo chuẩn mã (`PH`, `HS`).
- **Không in dữ liệu cá nhân:** kết quả, thông báo lỗi và nhật ký nạp không có họ tên, SĐT, mã cũ. Mỗi dòng chỉ có số dòng trong file và chữ cái đầu của tên (không dấu, viết hoa), ví dụ `Dòng 12 (N.)`. Lỗi hệ thống lạ chỉ báo mã lỗi, không chép nội dung. (Nhật ký thao tác `audit_log` của từng hồ sơ mới tạo ghi giá trị như mọi hồ sơ khác trong hệ thống; khác với nhật ký nạp.)
- Nhật ký nạp: `app.import_log` (loại, người nạp, tên file, tổng, số nạp, trùng, lỗi). Admin đọc.

## Người dùng và Lớp theo luật hiện hành (Code C, 08/12/2026, migration 812)
Anh chốt 08/12 (QUYET-DINH-ANH 16:43, rà 3.1). Kiểm thử: `812_nap_nguoi_dung_lop_luat_moi.test.sql`.
- **Người dùng** (`app.import_users_resolve`, `app.import_user_create`): tên đăng nhập kiểm cùng dạng ràng buộc DB `^[a-z][a-z0-9._-]{1,39}$` (trước đây bước kiểm lỏng hơn nên xem trước Hợp lệ mà nạp thật lỗi). **Không nạp vai trò ADMIN** (`HMT_NAP_KHONG_NAP_ADMIN`, kiểm sau bước trùng: dòng Admin đã có tài khoản vẫn ra Trùng; chặn lại ở bước tạo). Mã nhân viên cũ `ma_nv` lưu ở cột mới `user_account.legacy_staff_code` (chỉ mục); `legacy_ref` vẫn là tên đăng nhập cũ. Trùng `ma_nv` trong file hoặc với người khác là lỗi. Nhiều cơ sở: cảnh báo liệt kê đủ, cơ sở đầu là chính, các cơ sở còn lại Admin gán tay.
- **Ngày chốt số dư theo từng cơ sở:** `opening_balance_date` cho ghi đè theo cơ sở (Cài đặt); nạp Lớp đọc theo cơ sở của lớp. (Ghi danh, Số dư đọc theo cơ sở: 3.4.)
- **Lớp** (`app.import_one_class`): **không nạp lớp đóng** (lớp hết thật; «Đóng» trên Sheet là ngừng tuyển, bộ gom ghi «Đang chạy», Q-127) (`HMT_NAP_LOP_DONG`, ghi vào `import_row_result` để nạp Ghi danh biết); `tinh_trang` chỉ nhận giá trị chuẩn (mở: Đang chạy, Đang học, Hoạt động, Sắp khai giảng, Chưa khai giảng; đóng: Đã đóng, Đóng, Kết thúc, Huỷ; khác: `HMT_NAP_TINH_TRANG_SAI`). Lớp riêng nhận `phan_loai` CB/NC (trống: CB kèm cảnh báo, mig 771). Cột mới không bắt buộc `hinh_thuc` (danh mục STUDY_MODE, trống: Offline; sai: `HMT_NAP_HINH_THUC_SAI`). Buổi đầu sinh từ ngày muộn hơn trong (ngày chốt của cơ sở, ngày khai giảng) (R-LOP-13). Giáo viên ghép theo `legacy_staff_code` = `ma_gv`, không thấy thì mã nhân sự `GV`+`ma_gv` hoặc đúng `ma_gv`. **Lớp riêng để trống `lich_hoc` (mig 927, Chat 22/12):** vẫn tạo lớp ở Đã duyệt, không sinh buổi, cảnh báo «Cần xem: lớp riêng chưa có lịch, xếp lịch tay.» (xếp ở màn Lớp, lưu thời khoá biểu thì tự sinh buổi, đánh số nối tiếp); ghi danh vào lớp đó nạp bình thường. Lớp chung trống lịch vẫn `HMT_NAP_LICH_SAI`. Kiểm thử: `927_nap_lop_rieng_khong_lich.test.sql`.
- **Chưa làm, chờ Chat chốt cách:** tổng buổi + buổi đã học, đánh số buổi nối tiếp (đụng hàm đánh số và các hàm đọc tiến độ lớp).

## Đánh dấu lỗi rồi nạp tiếp, dòng Hoãn (Code C, 08/12/2026, migration 811)
Luật R-V2-30 sửa 08/12 (anh chốt, QUYET-DINH-ANH 16:43): **không loại nào chặn cả loại nữa**, kể cả Ghi danh, Số dư. Kiểm thử: `811_nap_danh_dau_loi_nap_tiep.test.sql`.
- Trạng thái dòng mới `HOAN`: dòng thiếu dòng phụ thuộc, không tính là lỗi của chính nó. Mã lỗi là Hoãn: `HMT_NAP_HOC_SINH_CHUA_CO` (Ghi danh, Số dư, Phiếu test, Điểm danh), `HMT_NAP_LOP_CHUA_CO` (Ghi danh, Buổi học, Điểm danh), `HMT_NAP_CO_HOI_CHUA_CO` (Phiếu test), `HMT_PHU_HUYNH_KHONG_KHOP` (Học sinh). Mọi mã khác là `LOI`.
- **Lý do Hoãn trỏ dòng gốc:** có mã cũ của dòng gốc (học sinh, lớp) thì tra `app.import_row_result` lần nạp gần nhất: «Hoãn: dòng cần có ở tab Học sinh chưa nạp được (dòng N, lần nạp dd/mm hh:mm: mã lỗi, lý do gốc)…»; chưa từng nạp: «Hoãn: chưa có Học sinh tương ứng. Nạp tab Học sinh trước…». Câu Hoãn **không chứa mã cũ** (mã cũ có thể mang họ tên, SĐT); mã cũ chỉ ở cột `legacy_ref` để tra. Phụ thuộc khoá theo SĐT (phụ huynh của Học sinh, cơ hội của Phiếu test) chỉ nhắc tab cần nạp, vì không lưu SĐT.
- Kết quả thêm `deferred` (số Hoãn); `mode` chỉ còn `XEM_TRUOC`, `NHAP` (bỏ `CHAN_CA_LOAI`). Báo cáo `errors_by_type` chỉ đếm dòng Lỗi.
- Bảng `app.import_row_result` (mỗi dòng Lỗi/Hoãn của lần nạp thật: lần nạp, loại, số dòng, mã cũ, trạng thái, mã lỗi, cột, câu lỗi). **Không lưu họ tên, SĐT**: mã cũ chỉ ghi cho Phụ huynh, Học sinh, Lớp, Ghi danh, Số dư; Cơ hội, Phiếu test (khoá SĐT) để trống. Chỉ Admin đọc (RLS ADMIN·XEM); chỉ hàm nạp ghi. Chỉ mục `(kind, legacy_ref, created_at desc)` để tra dòng gốc, `(import_log_id, row_no)` cho danh sách sai một lần nạp. `app.import_log.deferred_count`.
- Nạp lại chỉ nạp phần còn thiếu: dòng đã nạp ra Trùng (như cũ); dòng Hoãn tự nạp được khi dòng gốc đã có.
- Hàm nội bộ: `app.import_row_ref` (mã cũ của dòng), `app.import_defer_reason` (câu Hoãn), `app.import_classify_error` (dòng Lỗi/Hoãn), `app.import_write_log` (nhật ký + dòng Lỗi/Hoãn), `app.import_strip_refs`.
- Giao diện QT-18: bỏ cờ `blockOnError`; ô «Hoãn (nạp sau)» chỉ hiện khi có, nhãn «Hoãn» trong bảng, hộp báo xanh giải thích; file tải về gồm dòng Lỗi, Hoãn, Trùng (`ket_qua` = Hoãn).

## Phụ huynh, Học sinh, Ghi danh, Số dư theo luật hiện hành (Code C, 08/12/2026, migration 813)
Anh chốt 08/12 (QUYET-DINH-ANH 16:43). Kiểm thử: `813_nap_phhs_ghi_danh_so_du_luat_moi.test.sql`.
- **Phụ huynh:** cột mới không bắt buộc `email` (chữ thường, đúng dạng như `parent_email_format`; sai: `HMT_EMAIL_SAI`).
- **Học sinh:** `ngay_sinh` nhận `yyyy-mm-dd` hoặc chỉ năm `yyyy`; chỉ năm thì vẫn nạp, ngày sinh trống, cảnh báo «thiếu ngày sinh». Nạp xong tự nối em trong danh sách em của cơ hội (cùng phụ huynh, tên chuẩn hoá, năm sinh trùng hoặc em chưa có năm sinh): `app.import_link_prospect_student`.
- **Ghi danh** (`app.import_one_enrollment`, tách `app.import_enrollment_status`, `app.import_enrollment_hold`):
  - Cột mới `ma_ghi_danh_cu`: mã cũ của ghi danh. Hai ghi danh của một em trong cùng lớp hợp lệ (R-GIO-04). Trống thì mã cũ là `hoc_sinh_ma_cu|ma_lop_cu` như trước.
  - «Đã xếp lớp» giữ `DA_XEP_LOP` (R-GD-05) và có dòng xếp lớp; chưa có ngày vào lớp thì dòng xếp lớp tính từ ngày chốt của cơ sở.
  - Bảo lưu: cột mới `bao_luu_den` (bắt buộc để có hạn) và `bao_luu_tu` (trống: ngày chốt). Có hạn thì tạo bảo lưu đang chạy: lý do «Khác», ghi chú «Nạp dữ liệu cũ», trả về Đang học khi hết. Thiếu hạn thì chỉ cảnh báo để lập phiếu bảo lưu tay.
  - Lớp đóng (mig 812 không nạp): ghi danh của lớp đó nạp ở **Chờ xếp lớp**, không có dòng xếp lớp, vẫn giữ giờ còn lại. Môn lấy từ cột `mon` nếu có. Hệ thống nhận ra lớp đóng nhờ `import_row_result` của lần nạp Lớp (`HMT_NAP_LOP_DONG`). `legacy_enrollment_check.class_id` cho phép trống.
  - Ghi danh lấy hình thức học theo lớp.
- **Ngày chốt theo cơ sở:** `add_opening_hours` (dòng Số dư đầu kỳ) và `import_one_balance` (cột `ngay_chot` trống) đọc `opening_balance_date` theo cơ sở. Số dư tính bằng **đồng** (script gom đổi từ nghìn đồng).
- **Chưa làm (mig 814, chờ anh chốt):** «đơn đầu kỳ» cho ghi danh nạp, để Dừng học, Chuyển phí, Hoàn phí chạy theo luật thường.

## Ghi danh «Dừng» kèm phiếu dừng học; đối soát Dừng, Bảo lưu (Code E, 21/12/2026, migration 922)
Thẻ 16.4 (PR A + D), Chat chốt 21/12 22:11. Kiểm thử: `922_nap_ghi_danh_dung_hoc.test.sql`.
- Dòng Ghi danh `tinh_trang_moi` = Dừng nhận hai cột mới: `ngay_dung` (yyyy-mm-dd, bắt buộc đến mig 947; từ mig 947 để trống được, cảnh báo `[DUNG_THIEU_NGAY]`; không trước `ngay_vao_lop`; sai: `HMT_NAP_THIEU_COT`, `HMT_NAP_NGAY_SAI`) và `ly_do_dung` (danh mục Lý do dừng học `STOP_REASON`; trống: «Lý do khác» kèm cảnh báo; không có trong danh mục: `HMT_NAP_LY_DO_DUNG_SAI`). Hai cột bỏ qua ở tình trạng khác.
- Tạo **phiếu dừng đã duyệt** (`app.enrollment_stop`, `DA_DUYET`, ghi chú «Nạp dữ liệu cũ», không người duyệt, số liệu tiền và giờ bằng 0); ngày dừng cũ lưu ở cột mới `enrollment_stop.legacy_stop_date`. Hàm nội bộ `app.import_enrollment_stop_check`, `app.import_enrollment_stop_create`.
- **Luật tiền:** ghi danh Dừng **không sinh đơn đầu kỳ**, giờ còn lại ghi sổ **0** (dòng đối chiếu `legacy_enrollment_check` giữ số của file). File còn giờ hoặc `hoc_phi_con_du_dong` > 0 cho dòng Dừng: dòng vẫn nạp, cảnh báo **«Cần xem: …»**, hệ thống không tự xử tiền.
- Tab DOI_SOAT thêm `so_ghi_danh_dung`, `so_ghi_danh_bao_luu` (đơn vị `ban_ghi`): ghi danh có mã cũ ở tình trạng Dừng, Bảo lưu (`app.import_reconcile_value`).

## Ghi danh «Dừng» không cần lớp (Code E, 22/12/2026, migration 928)
Chat giao 03:15 22/12 sau lần nạp 16.2 staging (ghi danh Dừng ở lớp cũ đã đóng bị chuyển Chờ xếp lớp kèm giờ còn lại của file). Kiểm thử: `928_nap_dung_khong_can_lop.test.sql`.
- `app.import_one_enrollment`: tình trạng Dừng thì **không cần lớp**. Lớp cũ đã đóng (không nạp) hay mã lớp không có trong tab Lớp đều nạp ghi danh **Dừng**, giờ còn lại 0, phiếu dừng Đã duyệt, không đơn đầu kỳ, không xếp lớp (luật 922 giữ nguyên; `ngay_dung` không còn bắt buộc từ mig 947).
- Tình trạng khác giữ luật cũ: lớp đã đóng → Chờ xếp lớp (mig 812); không tìm thấy lớp → `HMT_NAP_LOP_CHUA_CO`.
- **Sửa dữ liệu đã nạp (Chat chốt phương án A 03:36 22/12):** nạp lại file Ghi danh; dòng **trùng** mã cũ mà file là Dừng, ghi danh trên máy đang Chờ xếp lớp thì `app.import_enrollment_fix_stop` chuyển Dừng: giờ còn lại về 0 (dòng điều chỉnh `CHUYEN_DU_LIEU_CU`), huỷ đơn đầu kỳ (lý do Khác), phiếu dừng Đã duyệt. Chỉ khi `app.import_enrollment_fix_stop_block` trả rỗng: chỉ staging; chưa xếp lớp; không điểm danh, sổ giờ chỉ có dòng đầu kỳ; không bảo lưu, dừng, chuyển lớp, hoàn phí, số dư khách; đơn chỉ là đơn đầu kỳ 0đ chưa thu tiền; dòng file đủ ngày dừng. Thiếu điều kiện: cảnh báo «Cần xem: … chưa sửa (lý do)». Dòng sửa vẫn đếm Trùng, cảnh báo «Đã sửa: …» để đếm ở xem trước.

## Ghi danh học sinh khác cơ sở lớp; Dừng thiếu ngày dừng (Code A, 22/12/2026, migration 947)
Chat giao 15:06, OK phân tích 15:25 22/12 sau lần nạp staging (~26 em học ở cơ sở khác cơ sở hồ sơ bị chặn; 231 ghi danh Dừng không có ngày dừng trong nguồn). Kiểm thử: `947_nap_ghi_danh_khac_co_so.test.sql`.
- `app.import_one_enrollment` bỏ chặn `HMT_NAP_KHAC_CO_SO`: học sinh hồ sơ cơ sở A học lớp cơ sở B vẫn nạp. **Ghi danh theo cơ sở lớp** (`enrollment.branch_id` = cơ sở lớp, như `app.move_enrollment_class` khi chuyển cơ sở, R-GD-10); hồ sơ học sinh giữ cơ sở tiếp nhận (R-CRM-28). Dòng xếp lớp, sổ giờ, đơn đầu kỳ, phiếu dừng, dòng đối chiếu `legacy_enrollment_check` theo cơ sở ghi danh. Cảnh báo `[HS_KHAC_CO_SO_LOP]`. Không có lớp (Dừng, lớp đóng không nạp): theo cơ sở học sinh như cũ.
- Quản trị phạm vi cơ sở (`ADMIN · Tạo` phạm vi `CO_SO`) chỉ nạp ghi danh vào cơ sở mình (cơ sở của ghi danh): `HMT_NAP_NGOAI_CO_SO`.
- `app.import_enrollment_stop_check`: `ngay_dung` **không còn bắt buộc** (thay luật 922). Trống: phiếu dừng `legacy_stop_date` để trống, cảnh báo `[DUNG_THIEU_NGAY]` (cơ sở điền sau). Có ghi mà sai dạng vẫn `HMT_NAP_NGAY_SAI`. Nhánh sửa Chờ xếp lớp → Dừng (mig 928) theo cùng luật: dòng file thiếu ngày dừng nay được sửa.
- Báo cáo: M13 (luồng ghi danh) đếm theo cơ sở ghi danh, nên em học khác cơ sở tính cho cơ sở lớp; không báo cáo nào đọc `legacy_stop_date`, ngày dừng trống không đổi số.
- Lớp nguồn «Đóng» (ngừng tuyển, Q-127): bộ gom ghi «Đang chạy»; ghi danh đã nạp về Chờ xếp lớp được gắn lại khi nạp lại (mig 961). Chưa làm: phiếu tái tục của em học khác cơ sở vẫn chặn `HMT_HOC_SINH_KHAC_CO_SO` (mig 713).

## Nạp lại: gắn lớp cho ghi danh đã về Chờ xếp lớp vì lớp «Đóng» (Code A, 22/12/2026, migration 961)
Q-127 (anh nói 15:44 22/12): «Đóng» trên Sheet là **ngừng tuyển, lớp vẫn chạy**; hệ thống không quản lý ngừng tuyển (Q-128). Chat 16:00 + 16:02. Kiểm thử: `961_nap_lai_gan_lop_ngung_tuyen.test.sql`.
- Bộ gom (`Khuon.gs` quy đổi mẫu, `Gom.gs`) quy đổi «Đóng» → «Đang chạy»; chỉ «Đã đóng», «Kết thúc», «Huỷ» là lớp hết thật (không nạp, như hàm nạp mig 927). Đối soát từng dòng (`scripts/doi-soat/tung-dong.ts`) nhóm «Đóng» vào lớp mở. Hàm nạp lớp không đổi.
- `app.import_one_enrollment_one` (bản mig 947) thêm nhánh nạp lại: dòng **Trùng** mà file là Đang học / Bảo lưu / Đã xếp lớp, ghi danh trên máy Chờ xếp lớp, lớp từng báo `HMT_NAP_LOP_DONG` (`import_row_result`) nay đã nạp (không Huỷ) → `app.import_enrollment_reattach`: tình trạng, ngày vào lớp như file, dòng xếp lớp, bảo lưu (như mig 813), dòng đối chiếu trỏ lớp; giờ còn lại, đơn đầu kỳ giữ nguyên.
- Chỉ khi `app.import_enrollment_reattach_block` trả rỗng: chỉ staging; Chờ xếp lớp, chưa xếp lớp; người sửa cuối là người nạp (không ai sửa tay); sổ giờ chỉ dòng đầu kỳ, không điểm danh; không bảo lưu, dừng, chuyển lớp, hoàn phí, số dư khách; cơ sở ghi danh trùng cơ sở lớp. Thiếu: «Cần xem: … chưa gắn lại (lý do)». Ghi danh Chờ xếp lớp của lớp chưa từng báo lớp đóng: không đụng. Chạy lại không đổi thêm.

## Dòng xếp lớp đã đóng cho Dừng, Hoàn thành của lớp còn chạy (Code A, 23/12/2026, migration 997)
Chat giao 00:10 23/12, chọn a và x lúc 00:36. Kiểm thử: `997_xep_lop_da_dong_lop_con_chay.test.sql`.
- `app.import_one_enrollment_one`: lớp còn chạy (không Đã đóng, không Huỷ), ghi danh Dừng ra lớp ngày dừng (lý do DUNG), Hoàn thành ra lớp ngày dừng của file (KET_THUC). Cần đủ `ngay_vao_lop` và `ngay_dung`; không lấy ngày khai giảng hay ngày kết thúc dự kiến của lớp. Thiếu thì không tạo dòng, cảnh báo [XEP_LOP_THIEU_NGAY]. Ngày ra trước ngày vào: `HMT_NAP_NGAY_SAI`. Sổ giờ, đơn đầu kỳ, phiếu dừng như cũ.
- `app.build_session_roster`: dòng xếp lớp đã đóng của ghi danh nạp (có mã cũ) ở Dừng, Hoàn thành không vào danh sách buổi, kể cả buổi Nháp nằm giữa ngày vào và ngày ra (lịch tự chốt), vì điểm danh cũ đã nạp riêng.
- Không đổi: sĩ số lớp đếm dòng đang mở (dòng đã đóng vào nhóm «Đã rời»); báo cáo kinh doanh đếm theo lịch sử ngày vào, ngày ra như mig 966.

## Ghi danh Hoàn thành mà file còn giờ (ghi hiện trạng, 27/12/2026, Chat chọn (1) 15:39)
Đọc thân `app.import_one_enrollment_one` bản mig 997 (các vá 1069, 1097, 1100, 1109 không đổi nhánh này). Không đổi code.
- **Lớp Đã đóng** (lớp riêng «Kết thúc», «Đã kết thúc», «Đã đóng», mig 966): Hoàn thành nạp như Dừng.
  - Sổ giờ 0: `add_opening_hours(…, 0)` khi ghi danh Dừng hoặc lớp Đã đóng.
  - Không đơn đầu kỳ.
  - Dòng đối chiếu `app.legacy_enrollment_check` giữ số giờ, tiền của file.
  - Còn giờ thì cảnh báo «Cần xem: ghi danh Hoàn thành của lớp đã kết thúc còn giờ ở file; hệ thống ghi giờ còn lại 0.». Còn tiền thì «Cần xem: … còn học phí dư ở file; không tạo đơn đầu kỳ, không tự xử tiền.».
  - Dòng nạp vào danh sách cơ sở cần kiểm.
- **Chỗ hở, lớp CÒN CHẠY** (không Đã đóng, không Huỷ): Hoàn thành mà file còn giờ KHÔNG nạp như Dừng.
  - Sổ giờ = giờ còn lại của file.
  - Có đơn đầu kỳ (`create_opening_order` khi giờ còn lại > 0, ghi danh không Dừng, lớp không Đã đóng).
  - Không có cảnh báo «Cần xem».
  - Chỉ đóng dòng xếp lớp theo ngày dừng của file (mig 997).
  - Muốn áp luật Dừng cho cả nhánh này thì cần migration riêng (mức CAO: nạp, giờ, tiền), Chat cấp số.
- **Đếm trên gói 12T-2** (27/12, đếm `04_GHIDANH` của tệp chính và DOT-2, không tính DE-RIENG):
  - Hoàn thành còn giờ: 26 dòng (CS1 6, CS2 9, CS4 11, CS5 0). Cả 26 ở lớp «Kết thúc», tức nhánh lớp Đã đóng, nên sổ giờ 0, khớp Ra soát.
  - Ở lớp còn chạy: **0 dòng**, nên chỗ hở chưa có dòng thật.

## Nạp lớp riêng đã kết thúc (Code A, 22/12/2026, migration 966)
- Anh yêu cầu đối từng dòng: lớp RIÊNG «Kết thúc», «Đã kết thúc», «Đã đóng» nay nạp (trước đó `HMT_NAP_LOP_DONG`). `app.import_one_class` đặt thẳng Đã đóng (sự kiện Đóng có lý do), không sinh buổi, không cần `lich_hoc`, `so_buoi` được 0 nhưng `so_buoi_da_hoc` phải lớn hơn 0; cột `ngay_ket_thuc` (không bắt buộc) vào ngày kết thúc dự kiến; cảnh báo `[LOP_KET_THUC]`. Lớp chung đã đóng / kết thúc và mọi lớp Huỷ vẫn không nạp.
- `app.import_one_enrollment_one`: lớp Đã đóng chỉ nhận Dừng, Hoàn thành (`HMT_NAP_LOP_DA_DONG`). Sổ giờ 0, không đơn đầu kỳ; số giờ, tiền của file ở dòng đối chiếu; còn giờ hoặc tiền thì «Cần xem». Dòng xếp lớp đã đóng: Dừng ra lớp ngày dừng (DUNG); Hoàn thành ra lớp ngày dừng hoặc ngày kết thúc lớp (KET_THUC). Thiếu ngày thì không tạo dòng xếp lớp, không lấy ngày chốt: `[DUNG_THIEU_NGAY]` hoặc `[HOAN_THANH_THIEU_NGAY]`. Ngày ra trước ngày vào: `HMT_NAP_NGAY_SAI`.
- `app.import_enrollment_reattach` (961) đặt lại môn của ghi danh theo lớp được gắn.
- Mig 971: `app.import_enrollment_reattach_block` chặn gắn lại vào lớp Đã đóng («Cần xem … lớp đã kết thúc»), vì lớp riêng đã kết thúc từng báo `HMT_NAP_LOP_DONG` nên lọt điều kiện nhánh gắn lại của mig 961.
- Bộ gom (`Gom.gs`): lớp riêng đã kết thúc tính vào `so_lop`, lịch để trống, `so_buoi` trống thì 0. Đối soát từng dòng (`tung-dong.ts`): lịch của lớp riêng đã kết thúc so như ô trống.
- **Mig 1069 (24/12, Chat chốt 08:26):** số buổi, giờ chưa rõ ở file cũ không thành số 0 giả.
  - Lớp đã kết thúc mà `so_buoi_da_hoc` trống hoặc `so_buoi_chua_ro` = «Có»: nạp được, cờ `app.class.legacy_sessions_unknown` bật, `legacy_sessions_done` giữ 0, tổng số buổi đúng file (có thể 0; ràng buộc `total_sessions > 0` nới riêng cho lớp có cờ), cảnh báo `[SO_BUOI_CHUA_RO]`. Ghi rõ «0» mà không đánh dấu thì vẫn `HMT_NAP_SO_SAI`. Hồ sơ lớp (`app.get_class_record`) trả cờ; ô «Tổng số buổi» hiện «Chưa rõ số buổi đã học».
  - Ghi danh có `gio_chua_ro` = «Có»: dòng đối chiếu `app.legacy_enrollment_check.hours_unknown` bật (cột giờ giữ số).
  - `app.compute_refund` báo `HMT_GIO_CHUA_RO` «Giờ chưa rõ…» khi cờ bật: xem trước tiền hoàn, tạo phiếu Hoàn học phí và thực hiện cùng bị khoá. Điều chỉnh giờ (dòng `DIEU_CHINH` ở sổ giờ, trigger `hour_ledger_dieu_chinh_tat_gio_chua_ro`) tắt cờ, hoàn phí mở lại. Ghi danh Dừng vốn không Điều chỉnh giờ, không Hoàn phí được (mig 690, 1043).
  - Kiểm thử: `supabase/tests/database/1069_nap_gio_so_buoi_chua_ro.test.sql`.
- **Mig 1097 (24/12, Q-191 cách a 17:33, Q-192 17:43, Chat 17:45):** ghi danh Chờ xếp lớp và ghi danh âm giờ.
  - Chờ xếp lớp để trống CẢ BA cột `gio_du_kien`, `gio_da_hoc`, `gio_con_lai`: nạp 0 giờ, bật `hours_unknown`, cảnh báo `[GIO_CHUA_RO]`. Trống một hai cột, hoặc tình trạng khác: vẫn `HMT_NAP_THIEU_COT`.
  - Giờ còn lại ÂM (Q-192, bỏ lỗi `HMT_NAP_GIO_AM`): sổ giờ 0, bật `hours_unknown` («Cần kiểm giờ»), cảnh báo `[GIO_AM]`; số của file lưu ở `app.legacy_enrollment_check.file_hours_left` (null khi file trống). Luật R-V2-32 (còn lại = dự kiến − đã học) kiểm trên số của file. Cột chỉ đọc được qua RLS của bảng (Điểm danh · Duyệt theo cơ sở): giáo viên, phụ huynh, học sinh không đọc.
  - Còn học phí dư mà giờ còn lại 0 (Chờ xếp lớp, hoặc giờ âm): đơn đầu kỳ 0 giờ giữ tiền, bật `hours_unknown`, cảnh báo `[TIEN_CHO_GIO]`. Tình trạng khác vẫn `HMT_NAP_TIEN_KHONG_GIO`. Tiền không gộp vào thu thừa.
  - Dòng đơn: số lượng 0 chỉ cho dòng đầu kỳ (`sales_order_line_quantity_check`).
  - Hoàn học phí (`compute_refund`), Dừng học và Chuyển phí (`compute_stop_balance`) báo `HMT_GIO_CHUA_RO` «Cần kiểm giờ…» khi cờ bật; chia cho số giờ dòng đơn dùng `nullif`.
  - Điều chỉnh giờ KHÔNG tự tắt cờ nữa (bỏ trigger của mig 1069): cộng tạm 1–2 buổi khi chưa kiểm xong không mở khoá tiền.
  - `app.mark_enrollment_hours_checked(ghi danh, ghi chú)` «Đã kiểm giờ»: quyền như Điều chỉnh giờ (Ghi danh · Duyệt hoặc Kế toán · Duyệt ở cơ sở); ghi chú bắt buộc (`HMT_CAN_GHI_CHU`); chỉ ghi danh đang có cờ (`HMT_GIO_KHONG_CAN_KIEM`). Chốt giờ đầu kỳ = `DAU_KY` + mọi `DIEU_CHINH` tới lúc bấm, lưu `opening_hours_checked`, `hours_checked_at`, `hours_checked_by`, `hours_checked_note`; có đơn đầu kỳ thì số giờ của dòng = số chốt (đơn giá = tiền ÷ giờ); số chốt ≤ 0 mà có đơn đầu kỳ: `HMT_GIO_DAU_KY_CHUA_HOP_LE` (sửa tiền hoặc giờ trước). Tắt cờ. Trả `{opening_hours_checked, order_line_quantity}`.
  - Dừng học, Chuyển phí của ghi danh có đơn đầu kỳ: giờ đã mua = số giờ dòng đơn đầu kỳ (+ `CAP_MUA` nếu có), cùng cơ số với Hoàn học phí; ghi danh thường không đổi.
  - Kiểm thử: `supabase/tests/database/1097_nap_cho_xep_lop_gio_trong.test.sql`.
- **Mig 1100 (24/12, Chat 17:45 ý 1, cấp số 21:00):** ghi danh Chờ xếp lớp KHÔNG lớp (có ở file doanh thu, chưa xếp lớp).
  - `tinh_trang_moi` ghi rõ «Chờ xếp lớp» thì được để trống `ma_lop_cu`. Tình trạng khác, hoặc tình trạng trống, mà trống lớp: vẫn `HMT_NAP_THIEU_COT`.
  - Bắt buộc `ma_ghi_danh_cu` (khoá chống trùng khi nạp lại) và `mon` (môn của ghi danh; không có trong danh mục: `HMT_NAP_MON_SAI`).
  - Cơ sở theo học sinh; không xếp lớp; `thoi_luong_buoi` không bắt buộc; dòng đối chiếu để trống lớp, mã lớp cũ, thời lượng buổi. Giờ, tiền theo mig 1097. Cảnh báo `[CHO_XEP_LOP_KHONG_LOP]`.
  - Kiểm thử: `supabase/tests/database/1100_nap_cho_xep_lop_khong_lop.test.sql`.
- **Mig 1103 (25/12, Chat 11:52, chốt 12:09):** học sinh thiếu năm sinh, phụ huynh thiếu tên (em Chờ xếp lớp ở file doanh thu).
  - Cột tệp `co_nap` (Học sinh, Phụ huynh; nhiều cờ cách bằng dấu phẩy, không phân biệt hoa thường), đọc bằng `app.import_has_flag(dòng, cờ)`. Không có cờ thì luật cũ giữ nguyên (R-V2-29: thiếu năm sinh `HMT_NGAY_SINH_SAI`; thiếu tên `HMT_THIEU_HO_TEN`).
  - Học sinh cờ `thieu_nam_sinh`, `ngay_sinh` trống: năm sinh trống thật, `student.birth_year_missing = true`, khối của cột `khoi` lưu ở `student.grade`, cảnh báo `[THIEU_NAM_SINH]`. Ràng buộc `student_birth_year_required`: có năm sinh HOẶC có cờ, nên tạo tay, Phiếu Test, cơ hội → học sinh vẫn bắt buộc năm sinh. Trùng R-CRM-27 khi cả hai trống năm sinh: một em.
  - Khối file chỉ hiện ở hồ sơ học sinh (`get_student_record`) và danh sách Học sinh (`list_students`), chữ «Lớp N (theo file)»; hàm khác để trống khối. Nhập năm sinh: trigger `student_clear_missing_birth_year` tắt cờ, bỏ khối file.
  - Phụ huynh cờ `thieu_ten_ph`, `ho_ten` trống: tên = `app.missing_parent_name()` («Chưa có tên phụ huynh»), cảnh báo `[THIEU_TEN_PH]`.
  - Lọc: danh sách Học sinh điều kiện «Năm sinh: Thiếu năm sinh» (`missing_birth_year`); danh sách Phụ huynh điều kiện «Tên: Thiếu tên phụ huynh» (`missing_name`).
  - Kiểm thử: `supabase/tests/database/1103_nap_hs_thieu_nam_sinh_ph_thieu_ten.test.sql`.
- **Mig 1105 (25/12, Chat 13:02):** em thiếu năm sinh không vỡ ở đơn, khớp hồ sơ, lọc khối, sửa hồ sơ.
  - Trình đơn (`app.assert_order_students_complete`, R-TIEN-35): vẫn chặn. Dòng gắn hồ sơ học sinh (đơn tái tục, em đã nối hồ sơ) báo «Dòng N: học sinh … thiếu năm sinh, bổ sung ở hồ sơ học sinh <mã>». Dòng chưa có hồ sơ vẫn bảo sửa ở danh sách em của cơ hội. Màn Đơn hàng có liên kết tới hồ sơ.
  - Khớp hồ sơ R-CRM-27 (`app.find_student_match`, `app.find_or_create_student`, `app.import_one_student`): cùng phụ huynh, tên chuẩn hoá, hồ sơ `birth_year_missing` thì khớp và ghi năm sinh vào (trigger tắt cờ). Hồ sơ đúng năm sinh được ưu tiên. Từ hai hồ sơ như vậy trở lên thì `HMT_HOC_SINH_NHIEU_HO_SO`, không đoán (`app.count_missing_year_students`). Khi nạp, hồ sơ mang mã cũ khác vẫn lỗi `HMT_NAP_HS_TRUNG_MA_CU_KHAC` (mig 946).
  - Lọc Khối, đếm nhóm Khối (`list_students`, `student_group_counts`): em trống năm sinh theo khối tệp, cùng khối đang hiện.
  - Sửa hồ sơ (`app.update_student`): em đang có cờ lưu được các trường khác khi năm sinh vẫn trống (cờ đọc từ hồ sơ cũ, giữ nguyên); em đã có năm sinh vẫn bắt buộc.
  - Kiểm thử: `supabase/tests/database/1105_hs_thieu_nam_sinh_don_khop_loc_sua.test.sql`.
- **Mig 1107 (25/12, Chat 13:19):** khoá chạy song song. Lượt nạp ghi (`p_commit = true`) qua `app.import_records` hoặc `app.import_training_records` (cả đường nạp theo lô) gọi `app.import_lock(loại, dòng, p_commit)`: giữ `pg_advisory_xact_lock` theo loại + mỗi mã `co_so` của các dòng (chữ hoa, thứ tự tăng dần) tới hết giao dịch. Lượt thứ hai cùng loại, cùng cơ sở chờ lượt đầu xong rồi mới kiểm mã cũ, nên ra TRUNG thay vì tạo trùng. Xem trước không khoá. Chờ khoá tính vào giới hạn thời gian câu lệnh: có thể báo hết giờ, gọi lại là TRUNG. Kiểm thử: `supabase/tests/database/1107_khoa_nap_song_song.test.sql`.

## Lớp Toán hai buổi thành lớp Đại số + Hình học trong nhóm lớp (Code A, 22/12/2026, migration 959)
Q-130 anh OK, Chat giao 16:08 22/12; mã trung gian theo thư Chat 16:06 (migrate.md). Luật R-LOP-14, R-GD-14. Kiểm thử: `959_nap_dai_hinh_nhom_lop.test.sql`.
- Mã trung gian: `ma_lop_cu` = mã Excel + «-Đ» / «-H» (8A1-Đ, 8A1-H), duy nhất nên không đụng khoá `legacy_ref` của lớp. Lớp không tách giữ mã cũ. Ô tìm lớp so `search_text` (mã + mã cũ) kiểu «chứa», nên gõ mã Excel gốc (8A1) ra cả hai lớp.
- Tab Lớp, cột `ten_nhom` (không bắt buộc; = mã Excel gốc): `app.import_class_group` tìm hoặc tạo nhóm lớp (cơ sở + khối + tên), `app.create_class` gắn lớp và kiểm R-LOP-14 (`HMT_LOP_NHOM_SAI`, `HMT_LOP_NHOM_TRUNG_MON`). Có `ten_nhom` mà môn không phải Đại số / Hình học: `HMT_NAP_NHOM_SAI`.
- Tab Ghi danh, cột `ma_lop_cu_2` (không bắt buộc): `ma_lop_cu` là lớp Đại, `ma_lop_cu_2` là lớp Hình (em Mix: hai lớp khác nhóm). `app.import_one_enrollment` rẽ nhánh sang `app.import_one_enrollment_pair`: hai ghi danh, `legacy_ref` = mã ghi danh cũ + `#DAI` / `#HINH`, mỗi ghi danh một quỹ giờ, một dòng sổ giờ đầu kỳ, một đơn đầu kỳ, một dòng đối chiếu (cùng `nguon_dong`). Sai lớp (không phải một Đại, một Hình): `HMT_NAP_DAI_HINH_SAI`, cả dòng không ghi.
- Chia số: theo thời lượng buổi của hai lớp (`app.import_class_session_hours`, trung bình khung giờ đang dùng; thiếu khung thì chia đều). Phần Hình = tổng × tỉ lệ, cắt bớt (giờ 0,01, tiền đồng); phần Đại = tổng trừ phần Hình (phần lẻ dồn Đại, tổng đúng bằng file). Chia giờ đã học và giờ còn lại; giờ dự kiến Hình = đã học + còn lại của Hình (R-V2-32 đúng ở từng nửa). Nửa nào hết giờ thì học phí dồn nửa kia. `thoi_luong_buoi` mỗi nửa theo khung giờ của lớp đó.
- Trống `ma_lop_cu_2` (em chỉ học một nửa): một ghi danh, giữ trọn số như cũ (`app.import_one_enrollment_one`, bản mig 947 đổi tên).
- Nạp lại: Trùng khi cả hai nửa đã có; có một nửa thì nạp nốt nửa kia.
- Lưu ý cho tab khác: dòng tra ghi danh theo mã ghi danh cũ (Số dư, sửa ngày vào lớp mig 939, cập nhật số dư mig 932) phải dùng mã có `#DAI` / `#HINH`.

## Lớp nạp đánh số buổi nối tiếp (Code C, 08/12/2026, migration 817)
Anh chốt 08/12 (câu 2), Chat chốt cách làm 17:20. Kiểm thử: `817_nap_lop_danh_so_buoi_noi_tiep.test.sql`.
- Cột mới `app.class.legacy_sessions_done`: số buổi đã học ở hệ thống cũ (lớp tạo mới: 0). Chỉ nạp dữ liệu ghi, màn Lớp không sửa.
- Tab Lớp thêm hai cột không bắt buộc: `so_buoi_da_hoc` (trống: 0, đánh số từ 1) và `tong_so_buoi` (nếu có thì phải bằng `so_buoi_da_hoc + so_buoi`; sai: `HMT_NAP_SO_SAI`). `so_buoi` vẫn là số buổi còn lại.
- `total_sessions` của lớp nạp = tổng khoá (đã học + còn lại). `generate_class_sessions` chỉ sinh `total_sessions − legacy_sessions_done − buổi đã có`; `renumber_class_sessions` đánh số buổi chính từ `legacy_sessions_done + 1`.
- Cổng Giáo viên: `teacher_class_progress` và `teacher_my_classes` cộng `legacy_sessions_done` vào số buổi đã học.
- Chưa đổi: `preview_class_end_date` (màn tạo lớp, không dùng cho lớp nạp vì lớp nạp đã duyệt, không sửa tổng số buổi được).

## Nạp cả bộ: lần nạp và đối soát tab DOI_SOAT (Code C, 08/12/2026, migration 816; KHO 3.6a, 3.6b)
Phần DB. Màn «Nạp cả bộ» (3.6c) chờ khung Design; luồng nạp từng loại không đổi. Kiểm thử: `816_nap_ca_bo_lan_nap_doi_soat.test.sql`.
- **Thứ tự tab cố định** (`app.import_run_order`): Người dùng → Lớp → Phụ huynh → Học sinh → Ghi danh → Số dư → Cơ hội → Phiếu test. Buổi học, Điểm danh chỉ đối chiếu, không nạp trong cả bộ.
- **Lần nạp** `app.import_run`: tên file, số dòng mỗi tab (`totals`), tiến độ mỗi tab (`progress`: đã xong, Hợp lệ, Trùng, Lỗi, Hoãn), kết quả đối soát. Chỉ Admin xem (RLS `ADMIN·XEM`). `import_log.run_id` gắn từng lô vào lần nạp.
- `app.import_run_open(tên file, số dòng mỗi tab)`: mở lần nạp. Cùng người nạp, cùng file, cùng số dòng mà còn lần Đang chạy thì trả lần đó (**tiếp tục lần dở**).
- `app.import_run_batch(lần nạp, loại, vị trí dòng đầu, các dòng)`: nạp thật một lô; trình duyệt cắt lô theo `import_max_rows`, mỗi lô một giao dịch. Luật: tab trước phải xong (`HMT_NAP_SAI_THU_TU`); lô bắt đầu đúng ở dòng đã xong và không vượt số dòng (`HMT_NAP_LO_SAI`); lần đã xong không nạp thêm (`HMT_NAP_LAN_NAP_DONG`).
- Người dùng vẫn nạp qua Edge `import-users`; xong mỗi lô gọi `app.import_run_mark` để ghi tiến độ tab Người dùng.
- `app.import_run_finish`: đóng khi mọi tab đã nạp hết (`HMT_NAP_CHUA_XONG`), trả báo cáo chung. `app.import_run_report`: báo cáo chung theo thứ tự tab. `app.import_run_problems`: danh sách dòng Lỗi, Hoãn của lần nạp, phân trang ở máy chủ, để tải danh sách sai. `app.import_runs_open`: các lần nạp dở.
- **Tab DOI_SOAT** (khuôn do hệ thống định nghĩa; script gom 3.7 sinh theo đúng khuôn này; file mẫu `docs/van-hanh/mau/HMT5_FILE_MAU_NAP_DU_LIEU_GIA.xlsx` đã có tab, số giả): mỗi dòng một chỉ số của một cơ sở, cột `co_so` (mã cơ sở, ví dụ CS5), `chi_so`, `gia_tri` (số, dấu chấm hoặc phẩy thập phân), `don_vi`.

| chi_so | don_vi | Số hệ thống so với |
|---|---|---|
| so_phu_huynh | ban_ghi | phụ huynh có mã cũ (tab 01) |
| so_hoc_sinh | ban_ghi | học sinh có mã cũ |
| so_lop | ban_ghi | lớp có mã cũ |
| so_ghi_danh_dang_hoc | ban_ghi | ghi danh có mã cũ đang ở Đang học |
| tong_gio_con_lai | gio | tổng sổ giờ của ghi danh có mã cũ (khớp nếu lệch ≤ 0,01 giờ) |
| tong_cong_no_dong | dong | tổng công nợ đầu kỳ (số dương) |
| tong_thu_thua_dong | dong | tổng tiền thu thừa đầu kỳ |
| so_co_hoi | ban_ghi | cơ hội có mã cũ |
| so_co_hoi_L1 … so_co_hoi_L8 | ban_ghi | cơ hội có mã cũ theo giai đoạn |
| so_phieu_test | ban_ghi | phiếu test có mã cũ |
| so_ghi_danh_dung | ban_ghi | ghi danh có mã cũ ở Dừng (mig 922) |
| so_ghi_danh_bao_luu | ban_ghi | ghi danh có mã cũ ở Bảo lưu (mig 922) |

- `app.import_reconcile(các dòng DOI_SOAT, lần nạp)`: mỗi dòng ra KHOP, LECH (kèm chênh = hệ thống trừ file) hoặc SAI (cơ sở không có, chỉ số không có, đơn vị sai, giá trị không phải số); có lần nạp thì lưu kết quả vào lần nạp. Số hệ thống lấy từ `import_reconciliation_report` (mig 153, 218) và đếm phiếu test có mã cũ. DOI_SOAT_GIO (theo từng em) để sau.

## Cơ hội và Phiếu test theo luật hiện hành (Code C, 08/12/2026, migration 815)
Anh chốt 08/12 (16:40 câu 6; 16:43 câu 5, 7). Kiểm thử: `815_nap_co_hoi_phieu_test_luat_moi.test.sql`; bài 063 sửa kỳ vọng (không còn lead gốc).
- **Cơ hội** (`app.import_one_opportunity`, viết lại từ bản đang chạy trong DB, đã gồm vá 616 và 759):
  - **Không tạo lead gốc**: cơ hội nạp như «tạo trực tiếp» (`lead_id` trống, mig 672), danh sách em chỉ nằm ở cơ hội. Dấu «nạp dữ liệu cũ» là `legacy_ref` cùng một dòng ghi chú «Nạp dữ liệu cũ.» (không ghi mã cũ, vì mã cũ là SĐT). Chưa có cột riêng.
  - Nhóm con L5, L6 (mig 1044): **giữ nhóm con của file** khi mã có trong danh mục và thuộc đúng giai đoạn, cơ hội chưa có phiếu test (`app.opp_keep_substage_without_test`). Mã trống hoặc sai, hoặc đã có phiếu thật, thì hệ thống đặt (`app.import_opp_refresh_substage`): L5 theo phiếu (R-CRM-15); L6A khi có phiếu chờ chấm mà chưa phiếu nào hoàn thành, còn lại L6B. Nhóm con **L8 do hệ thống đặt** theo tiến độ đơn (mig 789, chưa có đơn là L8A), trừ L8D. Chữ cũ không giữ được vào ghi chú «Nhóm con cũ: …». Nạp Phiếu test xong thì tính lại.
  - **Loại nguồn**: `nguon_goc` trống hoặc chữ tự do thì suy từ mục cha của nguồn (`app.import_source_type_of`). Tên nguồn trùng ở nhiều loại thì không suy: trống báo `HMT_NGUON_SAI`, chữ tự do về Marketing như 30/11.
  - **Người phụ trách**: tra theo tên đăng nhập cũ (`legacy_ref`) hoặc tên đăng nhập hiện tại (`username`).
- **Phiếu test** (`app.import_one_student_test`):
  - `opportunity_test_state` đếm «Hoàn thành (dữ liệu cũ)» là Hoàn thành (R-V2-31), dùng cho R-CRM-12, R-CRM-14 khi sang L7, L8.
  - Cột mới không bắt buộc `hinh_thuc_test`, `cap_de` theo danh mục; trống là mục «Không rõ (dữ liệu cũ)» `KHONG_RO` (Ngừng, khoá). Môn trống vẫn là Toán.
  - Cột mới `gv_cham`: ghép giáo viên chấm theo mã nhân viên cũ (`legacy_staff_code`, mig 812), không thấy thì theo tên đăng nhập; không ghép được thì cảnh báo (`app.import_find_staff`).
  - **Mig 1129 (Chat 19:09 28/12, Q-213):** cột mới không bắt buộc `co_so_test` (mã cơ sở nơi test, không phân biệt hoa thường). Trống: cơ sở test là cơ sở của cơ hội như cũ; mã không có thì `HMT_NAP_CO_SO_TEST_SAI`. Chỉ đổi `test_branch_id`; `branch_id`, `created_branch_id` vẫn theo cơ hội. Vá thân đang chạy (pg_get_functiondef). Kiểm thử: `1129_nap_phieu_test_co_so_test.test.sql`.
  - **Mig 1131 (Chat 19:55, 19:58 28/12):** cột mới không bắt buộc `trinh_do` → `suggested_level_code` (LEVEL S/A/B/C, sai: `HMT_NAP_TRINH_DO_SAI`), `phan_loai` → `suggested_framework_code` (FRAMEWORK_LEVEL Cơ bản/Nâng cao, sai: `HMT_NAP_PHAN_LOAI_SAI`), `nhan_xet` → `result_note` (đúng chỗ màn Nhập kết quả ghi; không có nhận xét thì `ghi_chu` vào `result_note` như cũ, có cả hai thì `ghi_chu` thành ghi chú của phiếu `app.note` STUDENT_TEST), `nguoi_phu_trach` → `owner_id` (trống: theo cơ hội; không thấy: `HMT_NGUOI_PHU_TRACH_SAI`). Trống thì bỏ qua. Không có cột đề test. `co_so_test` nhận thêm tên cơ sở (bỏ dấu, hoa thường; danh sách chọn trên Sheet ghi tên). Kiểm thử: `1131_nap_phieu_test_ket_qua_phu_trach.test.sql`.
  - **Người phụ trách (Cơ hội và Phiếu Test, mig 1131):** `app.import_find_owner` tra tài khoản nhân viên theo `legacy_ref`, rồi `username`, rồi email (`login_name`), không phân biệt hoa thường; bậc nào khớp từ hai người trở lên thì lỗi dòng `HMT_NGUOI_PHU_TRACH_TRUNG`; không khớp theo họ tên. **Tab «Hẹn test» của Lead MKT 2027 ghi HỌ TÊN người phụ trách** (Chat 21:04 28/12): bộ nạp không đổi; trước khi nạp, Migrate đổi họ tên thành mã (tên đăng nhập hoặc email) theo bảng tên → tài khoản do anh Trường duyệt.

## Nối «em» cơ hội với hồ sơ học sinh khi nạp Cơ hội sau Học sinh (Code C, 09/12/2026, migration 820)
Chat giao 09/12 01:44 (bản đối chiếu file giả của Code A). Kiểm thử: `820_nap_noi_em_co_hoi_sau_hoc_sinh.test.sql`.
- «Nạp cả bộ» (mig 816) nạp Học sinh trước Cơ hội, nên lượt nạp Học sinh (mig 813) chưa có em nào để nối. Nay `app.import_one_opportunity` tạo xong các em thì gọi `app.import_link_prospect_student` cho mọi học sinh của phụ huynh đó: cùng luật (cùng phụ huynh, tên chuẩn hoá trùng, năm sinh khớp hoặc trống). Nối hai chiều: lượt nạp nào đến sau thì nối. Thứ tự tab của 816 giữ nguyên (Học sinh cần phụ huynh có trước).

## Lịch sử điểm danh cũ gắn học sinh (Code A, 25/12/2026, migration 1102, Q-196)
Chat giao 10:59 25/12. Kiểm thử: `1102_lich_su_diem_danh_cu.test.sql`. Giao diện: tab «Điểm danh cũ» của hồ sơ học sinh, xem migration 1104 ngay dưới.
- Bảng `app.legacy_attendance_history`, chỉ để xem ở hồ sơ học sinh. **Không trừ giờ, không vào tiền, báo cáo (Q-196)**: không hàm giờ, tiền, báo cáo nào đọc bảng này; bài kiểm chứng minh sổ giờ, ghi danh, điểm danh mới, buổi, đơn, phiếu thu không đổi sau khi nạp.
- Hai loại dòng: `BUOI` (lớp riêng, mỗi buổi một dòng: ngày, giờ bắt đầu, môn, loại buổi, giáo viên dạng chữ, tên lớp cũ dạng chữ, ký hiệu gốc, ghi chú) và `THANG` (lớp chung, mỗi em mỗi tháng: tên lớp cũ, năm-tháng, số buổi đi, số buổi nghỉ). Không cần lớp đã nạp.
- Khoá chạy lại: (tên tệp nguồn, dòng nguồn). Hai buổi cùng ngày là hai dòng khác nhau (bảng cũ mig 105 chống trùng theo lớp + ngày nên mất buổi thứ hai). Nạp lại tệp đã sửa thì cập nhật đúng dòng.
- Bảng cũ `legacy_session_record`, `legacy_attendance_record` (mig 105) để nguyên.
- Đọc thẳng bảng chỉ cấp theo cột, không gồm `student_legacy_ref` (mã cũ có thể chứa SĐT phụ huynh, như mig 1012) và `source_file`. Hai dòng cùng dòng nguồn trong một lần nạp thì dòng sau lỗi `HMT_NAP_TRUNG_DONG_TRONG_TEP`.
- Công cụ dọn một cơ sở ở staging xoá bảng này theo cơ sở của học sinh lúc nạp.

| Hàm | Việc | Quyền |
|---|---|---|
| `app.import_legacy_attendance(loại BUOI/THANG, tên tệp, dòng, chạy thử? mặc định có)` | Nạp cả tệp, mỗi dòng một giao dịch con. Cột chung `co_so`, `hoc_sinh_ma_cu`, `nguon_dong` (không có thì `row`), `ten_lop_cu`; BUOI: `ngay`, `ky_hieu` (bắt buộc), `gio_bat_dau` (HH:MM), `mon`, `loai_buoi`, `giao_vien`, `ghi_chu`; THANG: `thang` (yyyy-mm), `so_buoi_di`, `so_buoi_nghi`. Trả `{dry, kind, total, tao, doi, giu, loi, rows[{row, status, error_code, message}]}` | Admin (ADMIN · Tạo); quản trị phạm vi cơ sở chỉ nạp cơ sở mình |
| `app.import_legacy_attendance_one` | Một dòng (nội bộ) | Không gọi trực tiếp |
| `app.student_legacy_attendance(học sinh, số dòng, bỏ qua)` | Lịch sử của một em, mới nhất trước, phân trang ở máy chủ (mặc định, tối đa theo tham số danh sách); kèm đếm theo ký hiệu và tổng đi, nghỉ trên mọi dòng. Không trả mã cũ, tên tệp | STUDENT · Xem phạm vi Toàn hệ thống, hoặc Cơ sở theo cơ sở hiện tại của học sinh. Giáo viên (Được phân công), phụ huynh, học sinh: chặn |

### Tab «Điểm danh cũ» của hồ sơ học sinh (Code F, 25/12/2026, migration 1104)
Chat giao 12:16 25/12, khung SOI2_KH05_diem_danh_cu kèm 4 chỗ sửa. Kiểm thử: `1104_tab_diem_danh_cu.test.sql`. Giao diện `src/pages/khach-hang/LegacyAttendanceTab.tsx`.
- Tab tên ngắn «Điểm danh cũ», tên đủ «Điểm danh trước khi chuyển hệ thống» ở đầu nội dung. Không có dữ liệu cũ vẫn hiện tab kèm câu trống.
- Hai bảng phân trang riêng: Lớp riêng (từng buổi; cột Ngày, Điểm danh, Môn, Giờ bắt đầu, Loại buổi, Giáo viên, Lớp cũ, Ghi chú; cuộn ngang) và Lớp chung (theo tháng). Lọc Tháng áp cả hai bảng; lọc Môn chỉ áp Lớp riêng.
- Tổng tách hai loại, không cộng lẫn: «Lớp riêng: có mặt a, nghỉ b · Lớp chung: đi c, nghỉ d», trên mọi dòng và theo bộ lọc.
- Ký hiệu cũ: tham số `legacy_attendance_present_symbols` (mặc định `X`) hiện «Có mặt»; `legacy_attendance_absent_symbols` (mặc định `P,KP`) hiện «Nghỉ (ký hiệu)»; ký hiệu khác hiện nguyên chữ, không tính vào tổng. Loại buổi (HR…) hiện nguyên như tệp.

| Hàm | Việc | Quyền |
|---|---|---|
| `app.student_legacy_attendance_tab(học sinh, tháng, môn, số dòng và bỏ qua của Lớp riêng, của Lớp chung)` | Trả `{first_month, kinds{private, shared}, months[], subjects[], totals_all, totals_filtered, private{total, rows}, shared{total, rows}}`. Không trả mã cũ, tên tệp | Như `app.student_legacy_attendance` |
| `app.legacy_attendance_state(ký hiệu)` | `CO_MAT`, `NGHI` hoặc rỗng theo hai tham số (không phân biệt hoa thường) | Nội bộ |

### Tab «Điểm danh cũ»: nghỉ không phép tô đỏ (Code E, 25/12/2026, migration 1108)
Chat cấp 13:40 25/12 (Code E đối khung 13:10, điểm 8). Kiểm thử: `1108_diem_danh_cu_nghi_khong_phep.test.sql`.
- Tham số `legacy_attendance_unexcused_symbols` (mặc định `KP`): trong các ký hiệu tính Nghỉ, ký hiệu nào là nghỉ không phép. Cột Điểm danh tô đỏ nghỉ không phép, vàng nghỉ khác, như khung. Không đổi tổng.
- `app.student_legacy_attendance_tab` trả thêm khoá `unexcused` trên từng dòng Lớp riêng (vá thân hàm 1104, không đổi khoá cũ, quyền, phân trang).
- Cùng PR, giao diện theo khung: số kèm «buổi»; nhãn dòng tổng theo lọc chỉ ghi tháng, tên môn đứng cạnh nhóm Lớp riêng; Lớp cũ kiểu mã; ghi chú trống «–»; đang tải, lỗi tải, bố cục ô lọc và dải tiêu đề bảng như khung.

| Hàm | Việc | Quyền |
|---|---|---|
| `app.legacy_attendance_unexcused(ký hiệu)` | `true` khi ký hiệu tính Nghỉ và nằm trong tham số nghỉ không phép | Nội bộ |

## Hàm
| Hàm | Việc | Quyền |
|---|---|---|
| `app.import_records(loại, hàng, nạp thật?, tên file)` | Chạy cả lô, trả `{mode, kind, total, imported, duplicates, errors, rows[{row, label, initial, status, code, message}]}` | Admin (ADMIN · Tạo, đã xác thực hai bước) |
| `app.import_one_parent`, `app.import_one_student` | Một hàng Phụ huynh, Học sinh (nội bộ) | Không gọi trực tiếp |
| `app.import_text`, `import_initial`, `import_phone`, `import_branch` | Làm sạch ô, chữ cái đầu, SĐT (10 số bắt đầu 0, nhận +84), cơ sở (mã có thật) | Nội bộ |

## Phụ huynh (tab `01_PHUHUYNH`)
Cột: `ma_cu`, `ho_ten`, `sdt`, `sdt_2`, `ho_ten_2` (người thân), `dia_chi`, `co_so`. Cột `nguon_tab`, `nguon_dong` bỏ qua.
- Bắt buộc: mã cũ, họ tên, SĐT (10 số), cơ sở là mã có thật (CS1 đến CS5). SĐT thứ hai nếu có cũng 10 số; trùng số chính thì coi như không có.
- **Trùng mã cũ → TRUNG.** **SĐT 1 của dòng** trùng hồ sơ có sẵn (số chính hoặc số thứ hai của hồ sơ đó) hoặc dòng trước trong file → TRUNG, bỏ qua, không tự gộp (gộp làm ở màn Gộp trùng).
- **Mig 946 (22/12):** chỉ **SĐT 2 của dòng** trùng hồ sơ khác thì VẪN tạo phụ huynh, cảnh báo `[SDT_2_TRUNG_HO_SO_KHAC]` kèm mã hồ sơ có sẵn để gộp sau (trước đây coi là trùng, mất phụ huynh SĐT 1, học sinh Hoãn). Kiểm thử: `supabase/tests/database/946_nap_ph_hs_trung_sdt2_noi_ma_cu.test.sql`.
- **Mig 1066 (24/12, Chat 21:03 23/12):** SĐT 1 trùng hồ sơ có sẵn mà hồ sơ đó **chưa có mã cũ** (phụ huynh do lượt nạp Cơ hội tạo) → gắn mã cũ của dòng vào hồ sơ, TRUNG kèm `[NOI_HO_SO]`; không đổi tên, địa chỉ, SĐT 2, email; tên ở file khác thì thêm `[TEN_FILE_KHAC]`. Hồ sơ **đã có mã cũ khác** → TRUNG như trước (Chat chốt; tài liệu diễn tập đề xuất LỖI). Kiểm thử: `supabase/tests/database/1066_nap_phu_huynh_noi_ma_cu.test.sql`.

## Học sinh (tab `02_HOCSINH`)
Cột: `ma_cu`, `ho_ten`, `ngay_sinh` (yyyy-mm-dd), `gioi_tinh` (Nam/Nữ), `sdt_ph`, `truong`, `loai_truong`, `khoi` (1 đến 12), `ghi_chu` (mục tiêu), `co_so`.
- Bắt buộc: mã cũ, họ tên, ngày sinh (có năm sinh), khối 1 đến 12, SĐT phụ huynh, cơ sở có thật. Giới tính Nam/Nữ nếu có.
- `sdt_ph` khớp phụ huynh theo SĐT chính hoặc thứ hai; có cả hai thì ưu tiên hồ sơ có số chính đúng SĐT (mig 946). **Không khớp → LOI**, không tự tạo phụ huynh (nạp Phụ huynh trước).
- **Trùng mã cũ → TRUNG.** Cùng phụ huynh, tên chuẩn hoá và năm sinh với học sinh có sẵn (R-CRM-27, sửa mig 946): hồ sơ đó **chưa có mã cũ** → gắn mã cũ của dòng vào, TRUNG kèm cảnh báo `[NOI_HO_SO]` (ghi danh, doanh số sau tìm ra em); hồ sơ **đã có mã cũ khác** → LỖI `HMT_NAP_HS_TRUNG_MA_CU_KHAC`, không trùng êm.
- Không có cột SĐT học sinh (anh chốt 04/11).

## Kiểm thử
`supabase/tests/database/059_t4a_nap_phu_huynh_hoc_sinh.test.sql` (46 bài): quyền, giới hạn dòng, xem trước không ghi, từng luật đúng và bị chặn, nạp lại không ghi đè, trùng SĐT thứ hai, và bài quét kết quả + nhật ký không chứa họ tên, SĐT, mã cũ.

## Người dùng (tab `00_NGUOIDUNG`, T4b, migration 069)
Tạo tài khoản cần quyền máy chủ nên làm ở **Edge Function `import-users`** (chỉ Admin đã xác thực hai bước, cùng khuôn `admin-users`), gọi các hàm DB bằng token của Admin. Khoá secret chỉ nằm trong secrets của Supabase.

Luồng: (1) `app.import_users_resolve` kiểm từng dòng, không tạo gì (xem trước); (2) nạp thật: tạo người dùng Auth (mật khẩu tạm ngẫu nhiên, đã xác nhận, không gửi thư), `app.import_user_create` (qua `admin_create_account`), gắn quản lý trực tiếp `app.import_user_set_manager` sau khi tạo hết, khoá người nghỉ `app.import_user_lock` sau khi gắn quản lý, `app.import_users_finish` ghi nhật ký. Lỗi ở dòng nào thì gỡ người dùng Auth vừa tạo của dòng đó.

Cột: `username`, `ho_ten`, `ma_nv`, `vai_tro`, `co_so_truy_cap`, `trang_thai`, `email`, `quan_ly`.
- `username` đúng dạng (chữ thường không dấu, số, dấu chấm, gạch), duy nhất; lưu vào `legacy_ref` của tài khoản để các loại nạp sau (Cơ hội, Phiếu test) tra người phụ trách. Trùng trong file là `LOI`; đã có tài khoản cùng tên đăng nhập là `TRUNG`, bỏ qua, không ghi đè.
- `email`: đúng dạng; **trống thì `username@<tên miền>`**, tên miền là tham số Cài đặt `import_user_email_domain` (mặc định là miền giả `tam.invalid`; Admin đặt miền thật ở bản chạy thật, không viết trong repo). Email đã dùng cho người khác là `LOI`.
- `vai_tro`: có trong danh mục, không phải học sinh hay phụ huynh. Mã nhân viên cấp mới theo chuẩn mã (TEACHER thì GV, TA thì TG, còn lại NV); `ma_nv` cũ không lưu (không đúng chuẩn mã).
- `co_so_truy_cap`: một cơ sở thì làm cơ sở chính. **Nhiều cơ sở hoặc ALL: lấy cơ sở đầu làm cơ sở chính (ALL: cơ sở đầu không phải văn phòng), báo cảnh báo (không LOI) và ghi nguyên văn vào `app.import_user_branch_pending`** để áp lại khi làm PR danh sách cơ sở theo người. Mã cơ sở không có thật là `LOI`.
- `quan_ly`: tên đăng nhập có trong file hoặc đã có trong hệ thống, không phải chính mình; gắn vào `manager_id` (luật R-HT-06 kiểm trong `set_manager`).
- `trang_thai`: Đang làm / Nghỉ phép / Đã nghỉ (trống là Đang làm); hai loại sau vẫn nạp, **khoá tài khoản** (lý do "Nạp dữ liệu cũ") và cấm đăng nhập ở Auth.

**Mật khẩu tạm:** ngẫu nhiên, độ dài theo Cài đặt `import_temp_password_length` (không nhỏ hơn độ dài tối thiểu mật khẩu chung), bắt đổi ở lần đăng nhập đầu. **Trả một lần** trong lần nạp thật về trình duyệt Admin để tải file giao người dùng (tên đăng nhập + mật khẩu tạm); không lưu ở máy chủ, không vào `audit_log` hay nhật ký nạp, không gửi email; phản hồi đặt `Cache-Control: no-store`. Nạp lại cùng file không trả mật khẩu lần hai.

**Không in dữ liệu cá nhân:** kết quả trả về trình duyệt, thông báo lỗi, cảnh báo và nhật ký nạp không có họ tên, email, tên đăng nhập; chỉ số dòng và chữ cái đầu của tên. Cột `resolved` (có email, tên đăng nhập) chỉ dùng trong Edge Function và bị bỏ trước khi trả về.

Kiểm thử: `supabase/tests/database/060_t4b_nap_nguoi_dung.test.sql` (quyền, từng luật kiểm dòng, miền email là tham số, tạo tài khoản, quản lý, khoá, nhật ký, quét không lộ dữ liệu cá nhân), Vitest `supabase/functions/_shared/temp-password.test.ts` (mật khẩu tạm). Đã chạy thử Edge Function trên Supabase local: xem trước, nạp (3 tài khoản, 1 lỗi), nạp lại (0 nạp, 3 bỏ qua, không trả mật khẩu).

## Màn Nhập (QT-18, T5)
Đường dẫn `/crm/quan-tri/nhap-du-lieu`, chỉ Admin. Dựng tối giản theo khuôn hộp nhiều bước K4b ⑤ (Design chưa vẽ, anh chốt 05/11 không chờ). Code: `src/pages/nhap-du-lieu/`.
- Loại nạp hiện có (theo thứ tự trên màn): Người dùng (gọi Edge Function `import-users`), **Cơ hội** (T4c, gọi `app.import_records`, báo cáo theo giai đoạn, số dòng thiếu thông tin em, số dòng gắn vào phụ huynh có sẵn), Phụ huynh, Học sinh. Phiếu test thêm khi có file thật (T4d).
- File: **CSV UTF-8** (mỗi tab của file mẫu một file), dòng đầu là tên cột như trong file mẫu; dấu "," hoặc ";". Thiếu cột bắt buộc thì chặn ngay ở bước tải file, nêu tên cột; cột lạ bị bỏ qua và liệt kê. Quá `import_max_rows` dòng thì chặn cả file.
- Bước 1 Tải file; bước 2 Xem trước (cùng hàm với nạp thật, `commit = false`): ô đếm Hợp lệ, Trùng, Lỗi bấm để lọc; bảng 50 dòng mỗi trang, mỗi dòng chỉ có số dòng, chữ cái đầu tên, kết quả, câu giải thích (không họ tên, SĐT, email).
- Nạp thật rồi hộp kết quả: số dòng nạp, trùng, lỗi; nút **Tải dòng lỗi và trùng** (file gốc kèm cột `ket_qua`, `ly_do`, Admin sửa rồi nạp lại; dòng đã nạp báo trùng, bỏ qua). Người dùng: nút **Tải file mật khẩu tạm** (hiện một lần, chưa tải thì chưa đóng được hộp).
- Kiểm thử: Vitest `importFile.test.ts`; Playwright `e2e/nhap-du-lieu.spec.ts` (nạp Phụ huynh thật; Người dùng chỉ kiểm bước tải file vì Edge Function không chạy ở môi trường kiểm thử).
## Cơ hội (tab `05_COHOI`, T4c, migration 072)
Loại nạp `CO_HOI` của `app.import_records`. Mỗi dòng tạo **ba thứ trong một giao dịch**: phụ huynh (nếu SĐT chưa có), lead gốc (C4, nhóm con C4D "Tạo cơ hội thành công") và cơ hội ở giai đoạn thẳng từ file (bỏ qua luật chuyển giai đoạn; chỉ hàm nạp làm vậy). Cơ hội nạp **riêng được**, không cần hồ sơ học sinh: các em chỉ là chữ trong danh sách em của lead và cơ hội (tối đa 5).
- Cột: `ma_cu` (SĐT, khoá một SĐT một cơ hội), `ngay_tao` (yyyy-mm-dd), `ho_ten_ph`, `sdt_ph`, `sdt_2`, `danh_sach_em` (cách nhau dấu chấm phẩy), **`nam_sinh`** (năm sinh từng em, cùng thứ tự, tuỳ chọn; **file mẫu hiện chưa có cột này**), `khoi`, `truong`, `dia_chi`, `nhu_cau`, `nguon_goc`, `nguon`, `medium` (tên hoặc mã cũ trong danh mục nguồn ba tầng, ví dụ "Facebook Ads: Inbox"), `co_so`, **`co_so_goc`** (tuỳ chọn, mig 936: cơ sở gốc trên Sheet, ví dụ ONLINE; ghi vào `legacy_branch_code`. Dòng trùng mã cũ mà cơ hội chưa có cơ sở gốc thì chỉ ghi bổ sung cột này, không đổi gì khác), `nguoi_phu_trach` (tên đăng nhập = `legacy_ref` của tài khoản: nạp Người dùng trước), `nguoi_phu_trach_goc`, `tinh_trang_cu`, `giai_doan` (L1 đến L8), `nhom_con`, `ghi_chu`. Cột `nguon_tab`, `nguon_dong`, `da_la_phu_huynh` bỏ qua.
- Luật: trùng `ma_cu` thì TRUNG, bỏ qua, không ghi đè. SĐT phụ huynh trùng hồ sơ có sẵn (số chính hoặc số thứ hai) thì **gắn vào phụ huynh đó kèm cảnh báo** (có mã hồ sơ), chưa có thì tạo phụ huynh mới và đánh dấu `opportunity_import = true`. **Ngoại lệ R-CRM-03 CHỈ cho lượt nạp (anh chốt 05/11):** từ L5 trở lên thiếu tên và/hoặc năm sinh em đầu thì **vẫn nạp**, đánh dấu `student_info_missing` ("thiếu thông tin em (dữ liệu cũ)") kèm cảnh báo; năm sinh **không suy từ khối** (để trống, giữ nguyên cột `khoi` ở ghi chú); số dạng năm hoặc chữ "tuổi" trong `nhu_cau`, `ghi_chu` không dùng. Cơ hội có dấu **phải bổ sung tên và năm sinh em đầu trước khi sang bước tiếp theo** (`change_opportunity_stage` báo `HMT_THIEU_THONG_TIN_EM`); **đóng cơ hội** (khách không mua, ngừng chăm sóc: nhóm con L7M đến L7S) **luôn được**, kể cả còn dấu (anh chốt 05/11) **hoặc ghi danh** (chặn khi làm Ghi danh); đủ tên và năm sinh thì dấu tự gỡ. Luật R-CRM-03 giữ nguyên cho cơ hội tạo mới. Cơ hội L7, L8 ghi lý do bỏ qua test `NAP_CU` "Nạp dữ liệu cũ" (danh mục 33, trạng thái Ngừng). Người phụ trách là nhân viên (không phải tài khoản phụ huynh, học sinh); **người của cơ sở khác vẫn nạp, giữ nguyên người phụ trách, kèm cảnh báo «Người phụ trách thuộc cơ sở khác (CSx)»** (mig 1049, Q-157; trước đó là lỗi `HMT_NGUOI_PHU_TRACH_SAI`). «Cùng cơ sở» gồm cơ sở chính và thành viên cơ sở (`app.user_in_branch`). Chỉ lượt nạp: gán, tạo thường vẫn chỉ cho người của đúng cơ sở; không thêm thành viên cơ sở, không mở quyền xem. Tài khoản đã khoá vẫn nhận cơ hội cũ, kèm cảnh báo. Nguồn có kênh thì bắt buộc có `medium`.
- **Mig 1081 (24/12, Chat 10:24):** nhiều hồ sơ cùng khớp thì chọn theo thứ tự: số chính = `sdt_ph` → số thứ hai = `sdt_ph` → số chính = `sdt_2` → số thứ hai = `sdt_2`; cùng mức thì Đang dùng trước, cũ hơn trước (như cũ). Trước đây chỉ lấy hồ sơ cũ nhất, nên cơ hội gắn nhầm hồ sơ chỉ có số thứ hai trùng dù đã có hồ sơ số chính đúng (vòng 8 staging). Luật R-V2-04 giữ nguyên (Q-180, anh chốt 10:28 24/12: khớp theo số chính hoặc số thứ hai là cùng phụ huynh, gắn vào, không tạo mới). Gắn mà SĐT PH của dòng chưa có ở hồ sơ (khớp qua `sdt_2`): hồ sơ trống số thứ hai thì điền vào, đã đủ hai số thì cảnh báo `[SDT_PH_CHUA_LUU]`. Vá động trên thân đang chạy (pg_get_functiondef).
- Ngày tạo cũ ở cột `legacy_created_at` của lead và cơ hội; **từ mig 909 (Q-60) `created_at` của bản ghi nạp là ngày gốc** (0 giờ, giờ Việt Nam), còn `imported_at` giữ giờ nạp thật. Hàm nạp đặt `app.import_created_at` để trigger khung chung nhận ngày gốc (chỉ bảng lead, cơ hội). Migration 909 đã đưa bản ghi nạp trước đó về ngày gốc (`app.q60_dua_created_at_ve_ngay_goc`, chạy lại không đổi gì). Phiếu test, phụ huynh, học sinh chưa đổi. Mã cũ vào `legacy_ref`.
- Ghi chú gắn cơ hội: ghi chú gốc, "Tình trạng cũ", "Khối", "Người phụ trách gốc" (mỗi phần một dòng).
- **Báo cáo sau nạp (chỉ số lượng):** kết quả có khoá `summary`: `by_stage` (số cơ hội theo giai đoạn), `missing_student_info` (số dòng đánh dấu thiếu thông tin em), `attached_parent` (số dòng gắn vào phụ huynh có sẵn).
- **Cách nối Phụ huynh, Học sinh nạp sau (anh chốt 05/11; làm ở lượt nạp Phụ huynh, Học sinh):** (1) **Phụ huynh nối theo số điện thoại**: dòng Phụ huynh gặp phụ huynh `opportunity_import = true` cùng SĐT (chính hoặc thứ hai) thì bổ sung ô trống và mã cũ vào hồ sơ đó, không tạo trùng, không ghi đè. (2) **Em nối theo tên và năm sinh nếu có**: dòng Học sinh khớp phụ huynh theo SĐT, rồi tìm em cùng tên (chuẩn hoá) và cùng năm sinh trong các cơ hội của phụ huynh đó; **nếu em của cơ hội thiếu năm sinh thì nối theo tên** trong các cơ hội của phụ huynh đó. (3) **Khớp mơ hồ** (nhiều em có thể khớp) thì **không tự nối**, liệt kê để anh chọn (kết quả báo số dòng mơ hồ, không in họ tên). Em nối xong thì gắn `student_id` vào dòng em của cơ hội.
- Kiểm thử: `supabase/tests/database/063_t4c_nap_co_hoi.test.sql`.

## Chốt chặn tên đăng nhập khi nạp Người dùng (migration 078, anh chốt 06/11: Q-24)

- Bước kiểm `import_users_resolve` coi dòng là **TRUNG** (bỏ qua, báo) khi tên đăng nhập đã có ở cột `username` (không phân biệt hoa thường) hoặc ở `legacy_ref` của một tài khoản nhân sự. Nhờ vậy Admin đầu tiên tạo bằng Bootstrap rồi đặt tên đăng nhập bằng `set_username` không bị nạp thêm tài khoản thứ hai. Ràng buộc duy nhất của `username` (migration 074) vẫn là chốt cuối.
- Quản lý trực tiếp (`quan_ly`) tra theo cả `username` lẫn `legacy_ref`.
- File nạp 108 người: bộ chuyển loại mọi người trạng thái Đã nghỉ (Q-04, Q-26; người Nghỉ phép vẫn nạp) và dòng ADMIN của anh Trường, tên đăng nhập `<tên đăng nhập Admin>` (Q-24, Admin đầu tiên tạo bằng Bootstrap trên bản chạy thật).

## Ghi danh: vá và chặn cả loại (Code B, 15/11/2026, migration 150)
Hàm nạp chung của các loại đào tạo là `app.import_training_records(loại, hàng, nạp thật, tên file)` (loại `LOP`, `GHI_DANH`, `BUOI_HOC`, `DIEM_DANH`). Kiểm thử: `supabase/tests/database/150_nap_ghi_danh_va.test.sql` và `106_...`.
- ~~**Chặn cả loại ngay trong hàm (R-V2-30):**~~ *(bỏ từ migration 811, xem mục «Đánh dấu lỗi rồi nạp tiếp»)* nạp thật `GHI_DANH` còn một dòng lỗi thì không ghi dòng nào; kết quả `mode = CHAN_CA_LOAI`, `imported = 0`; nhật ký nạp ghi lần này với 0 dòng nạp. Trước đây chỉ nút Nạp ở giao diện bị khoá.
- `tinh_trang_moi` trống: **Chờ xếp lớp** kèm cảnh báo. "Đã xếp lớp" (có trong danh mục, mã `DA_XEP_LOP`) được **đổi sang trạng thái cuối** vì ghi danh nạp thẳng trạng thái đang học: **Đang học** nếu có `ngay_vao_lop`, không thì **Chờ xếp lớp**, kèm cảnh báo (Chat chốt H1, 15/11).
- `gio_con_lai` âm: ~~lỗi `HMT_NAP_GIO_AM` (Q-253)~~; từ mig 1097 (Q-192) nạp với 0 giờ, dấu «Cần kiểm giờ», cảnh báo `[GIO_AM]`.
- `gio_con_lai` bằng 0: vẫn sinh dòng "Số dư đầu kỳ" 0 giờ (Q-177). Ràng buộc sổ giờ nới chỉ cho loại `DAU_KY`; mọi loại dòng khác vẫn cấm 0 giờ.
- Cột script không dùng: `sdt_ph`, `ho_ten_hs`, `mon`, `loai_lop`, `hinh_thuc` (Offline/Online, chưa có chỗ lưu), `tinh_trang_cu`, `ngay_chot`, `lich_hoc`.

## Phiếu test (tab `06_PHIEUTEST`, migration 151)
Loại `PHIEU_TEST` của `app.import_training_records`. Nhóm CRM: dòng lỗi không chặn dòng đúng; trùng `ma_cu` thì TRUNG (lưu ở `legacy_ref` của phiếu). Kiểm thử: `151_nap_phieu_test.test.sql`.
- Cột nhận: `ma_cu`, `sdt_ph`, `sdt_2`, `ngay_test` (yyyy-mm-dd), `gio_test` (hh:mm, giờ Việt Nam), `ho_ten_hs`, `khoi`, `mon` (trống là Toán), `diem` (dấu phẩy được), `trang_thai_phieu`, `ly_do_huy`, `ghi_chu`. Cột khác bỏ qua.
- Phiếu gắn vào **cơ hội có mã cũ = SĐT** (số chính, không thấy thì `sdt_2`) và vào **em trong danh sách em của cơ hội** (tên chuẩn hoá khớp `ho_ten_hs`, cột `prospect_student_id` bắt buộc). Không thấy cơ hội: LỖI `HMT_NAP_CO_HOI_CHUA_CO`; không thấy em: `HMT_NAP_EM_CHUA_CO`; chưa có hồ sơ học sinh cùng phụ huynh và tên: `HMT_NAP_HOC_SINH_CHUA_CO`. **Không tự tạo cơ hội từ phiếu** (Chat chốt 15/11, H7): dòng lỗi báo số dòng, các dòng khác vẫn nạp.
- Trạng thái (R-V2-31): Hoàn thành **có điểm** → danh mục mới `COMPLETED_LEGACY` "Hoàn thành (dữ liệu cũ)" (trạng thái Ngừng nên Kanban không thêm cột và người dùng không chọn được; phiếu này không hiện ở Kanban, vẫn hiện ở danh sách và hồ sơ), giữ điểm, không đặt trình độ hay xếp loại; Hoàn thành không điểm → Chờ giáo viên chấm; Huỷ cần `ly_do_huy` có trong danh mục lý do huỷ test (`HMT_NAP_LY_DO_HUY_SAI`); Nháp; trống → Nháp kèm cảnh báo. Điểm ngoài 0 đến 10 và giờ sai dạng bị chặn.
- Hình thức test `OFFLINE` và cấp độ đề `CO_BAN` chỉ là giá trị giữ chỗ vì hai cột bắt buộc, script không có hai thông tin này (chờ anh duyệt hoặc thêm mục "Không rõ", ghi ở VIEC-ANH).
- Ghi thẳng bảng: cố ý bỏ qua luật "giờ test ở tương lai" và không tính lại nhóm con L5.

## Báo cáo đối soát sau nạp (migration 153)
`app.import_reconciliation_report(mã cơ sở)` (Admin; để trống là mọi cơ sở) trả `parents`, `students`, `enrollments_active`, `classes`, `hours_left`, `opportunities_by_stage` (L1 đến L8), `opportunities_total`. Chỉ đếm hồ sơ nạp từ dữ liệu cũ (có `legacy_ref`); không có tên hay số điện thoại. Dùng để so với tab `DOI_SOAT` của script. Tổng công nợ và tiền thu thừa thêm ở PR Số dư tiền. Kiểm thử: `153_bao_cao_doi_soat_sau_nap.test.sql`.

## File mẫu bẩn
`docs/van-hanh/mau/HMT5_FILE_MAU_NAP_DU_LIEU_GIA_BAN.xlsx`: cùng cấu trúc file mẫu, thêm dòng lỗi cố ý (SĐT thiếu số 0, ngày lẫn định dạng, trùng SĐT, cơ sở viết khác, giờ không khớp, giờ âm...). Tab `KET_QUA_DU_KIEN` ghi kết quả hàm phải báo cho từng dòng. Chỉ dữ liệu giả (SĐT 0900 000 xxx). Dùng cho diễn tập T5.

## Cơ hội: cột `nguon_goc` (migration 155, Chat chốt 15/11)
Cột `nguon_goc` của script là chữ tự do ("Page T9", "BGĐ"), không phải tên loại nguồn trong danh mục. Hàm Cơ hội: nếu khớp tên (hoặc mã) loại nguồn thì dùng; "BGĐ" hoặc "Ban Giám Đốc" thành loại Ban Giám Đốc; mọi giá trị khác, kể cả trống, thành loại **Marketing kèm cảnh báo** "Loại nguồn suy mặc định" (không phải lỗi). Chữ gốc ghi vào ghi chú của cơ hội ("Nguồn gốc (chữ gốc): ..."), không thêm cột. Báo cáo Xem trước và Nạp có `summary.source_type_defaulted` (số dòng suy loại nguồn). Cột `nguon` (nguồn) vẫn phải thuộc loại; sai thì LỖI `HMT_NGUON_SAI`. Kiểm thử: `155_nap_co_hoi_nguon_goc.test.sql`. Anh Trường có thể phản đối quyết định này.

## Số dư tiền và Sổ số dư khách hàng (tab `09_SODU`, migration 217, PR Draft)
Bảng mới `app.customer_balance_entry`: sổ của **phụ huynh**, chỉ thêm dòng (R-TIEN-33), giữ `student_id` ở từng dòng (H4, chờ anh). Số **dương** là tiền thu thừa (`DAU_KY_THU_THUA`), số **âm** là công nợ phải thu đầu kỳ (`DAU_KY_CONG_NO`) (R-V2-32); tiền bằng đồng (file đã nhân 1000). RLS: hiện chỉ Admin đọc; màn khách hàng đọc qua hàm ở cụm Thu chi.
- Loại `SO_DU`: cột nhận `hoc_sinh_ma_cu`, `cong_no_phai_thu_dong`, `tien_thu_thua_dong`, `ngay_chot` (trống: tham số `opening_balance_date`). Cột khác bỏ qua (giờ nạp ở Ghi danh; `hoc_phi_con_du_dong` đã nằm trong `tien_thu_thua_dong`).
- ~~Một dòng lỗi chặn cả loại.~~ *(bỏ từ migration 811)* Học sinh chưa nạp: `HMT_NAP_HOC_SINH_CHUA_CO` (từ 811 là Hoãn); tiền âm hoặc có phần lẻ: `HMT_NAP_TIEN_SAI`. Trùng mã học sinh cũ đã có dòng sổ: TRUNG. Cả hai số bằng 0: không ghi dòng (cảnh báo). Cả hai lớn hơn 0: ghi cả hai kèm cảnh báo.
- **Q-227:** ngày 17/11 chỉ nạp giờ; loại này có sẵn trên màn Nhập nhưng chỉ nạp khi anh Trường bảo. Phiếu "Thu nợ đầu kỳ" (R-V2-15) chưa làm: thuộc cụm Thu chi.

Báo cáo đối soát (migration 218) thêm hai khoá `debt_total_vnd` (tổng công nợ, số dương) và `credit_total_vnd` (tổng tiền thu thừa), đơn vị đồng. Kiểm thử: `152_nap_so_du.test.sql`.

## Giới hạn thời gian và số đo trên dữ liệu giả cỡ lớn (PR-3, migration 216)
Đo 16/11/2026 trên DB local (máy đang tải nặng, nên số có thể cao hơn máy bình thường), toàn dữ liệu giả, hoàn tác sau khi đo:
| Việc (1000 dòng) | Thời gian |
|---|---|
| Xem trước Phụ huynh | 3,5 đến 10 giây |
| Nạp thật Phụ huynh | 5 đến 8 giây |
| Nạp lại cùng file (toàn TRUNG) | 1,7 đến 8 giây |
| Xem trước Học sinh | 5 giây (22 giây khi thống kê bảng phụ huynh chưa cập nhật) |
| Nạp thật Học sinh | 10 đến 20 giây |
| Báo cáo đối soát sau nạp | dưới 0,2 giây |
- **Vấn đề:** vai trò `authenticated` của Supabase có `statement_timeout = 8s`; hạn này bấm giờ cho câu lệnh gọi hàm từ bên ngoài, nên một lô 1000 dòng có thể bị cắt giữa chừng bằng lỗi chung. **Đặt `statement_timeout` riêng cho hàm (`alter function … set`) KHÔNG nới được hạn này** (Tester tái hiện; bản đầu của PR này, migration 164, đã sai và đã bỏ).
- **Xử lý (migration 216):** tham số `import_max_rows` mặc định hạ từ 1000 xuống **300 dòng mỗi lần nạp** (khoảng 6 giây ở mức chậm nhất đã đo). File lớn chia nhiều file; nạp lại không ghi đè (dòng đã nạp thành TRUNG). Chỉnh ở Cài đặt (1 đến 5000) nếu staging đo nhanh hơn. Lô 5000 dòng Học sinh chạy quá 10 phút trong một giao dịch dài (thống kê cũ): không dùng lô lớn.
- **Khuyến nghị khi nạp thật:** mỗi lần nạp tối đa 300 dòng; nạp Phụ huynh xong chờ vài phút (hoặc để hệ thống cập nhật thống kê) rồi mới nạp Học sinh. Loại có luật «một dòng lỗi chặn cả loại» (Lớp, Ghi danh, Số dư) cũng bị giới hạn 300 dòng mỗi lần: chia file theo cơ sở.
- **Chưa làm:** nạp nặng bằng Edge Function (không bị hạn 8 giây của vai trò) hoặc cắt lô tự động ở giao diện; cần Chat/anh quyết. Chưa đo trên staging: nhờ Tester chạy khối đo trên staging.

### Số đo nạp Cơ hội (PR đo #1710, 23/12/2026; Chat chọn chỉ chia lô nhỏ)
- Staging vòng nạp 1: lô Cơ hội 50 dòng mất khoảng 9 giây, quá hạn 8 giây của vai trò `authenticated` (CS2, dòng 600). Các tab khác 1 đến 2 giây mỗi lô. Lô 10 chạy ổn.
- CI (dữ liệu giả, 12 lô 50 liền nhau): 433 đến 473 ms mỗi lô, khoảng 9 ms một dòng, đều nhau. Không chậm dần theo số cơ hội đã có.
- Phần nặng nhất mỗi dòng: trigger tính lại `search_text` khi chèn em (`prospect_student_refresh_search`), bỏ đi bớt khoảng 29%; `search_text` của cơ hội khoảng 13%; nhật ký cơ hội khoảng 9%. Mọi câu tra cứu (trùng mã cũ, phụ huynh theo SĐT, người phụ trách) dưới 1 ms nhờ chỉ mục.
- Staging chậm khoảng 20 lần CI (gói Free, CPU chia sẻ, lịch tự chốt chạy cùng lúc). Một dòng Cơ hội nặng khoảng 10 lần dòng tab khác.
- **Cách làm:** nạp Cơ hội bằng lô nhỏ (10 đến 20 dòng; ước 2 đến 4 giây mỗi lô trên staging). Không sửa hàm nạp (Chat chọn 00:36 23/12, không làm phương án bớt trigger).

## Đơn đầu kỳ cho ghi danh nạp (migration 814, anh chốt 08/12 23:49)
- **Cột bắt buộc mới ở tab Ghi danh:** `hoc_phi_con_du_dong` (học phí còn dư của ghi danh, đồng; không còn thì ghi 0). Thiếu giá trị: dòng Lỗi `HMT_NAP_THIEU_COT`; âm: `HMT_NAP_TIEN_AM`; còn tiền mà giờ còn lại bằng 0: `HMT_NAP_TIEN_KHONG_GIO`. Không có đường kế toán nhập tay. Tiền này **không** gộp vào `tien_thu_thua_dong` của tab Số dư.
- **Đơn đầu kỳ** (`app.create_opening_order`, chỉ hàm nạp gọi): mỗi ghi danh còn giờ sinh một đơn `is_opening`, Đã duyệt, mã chung dãy DH của cơ sở, ngày tính giá là ngày chốt số dư của cơ sở. Đơn thu 0 đồng, không có đợt đóng tiền. Một dòng: số giờ = giờ còn lại, `opening_amount` = học phí còn dư; đơn giá, thành tiền của dòng là 0 nên mọi công thức công nợ không thấy nợ. Ghi danh gắn vào dòng này (`order_id`, `order_line_id`). Giờ vẫn chỉ đến từ dòng Số dư đầu kỳ của sổ giờ. Hết giờ và hết tiền thì không sinh đơn.
- **Chặn** (trigger): đơn đầu kỳ Đã duyệt không trình, duyệt, huỷ được (`HMT_DON_DAU_KY_KHOA`); không lập phiếu thu, ghi khoản tiền vào, phân bổ tiền vào đơn đầu kỳ (`HMT_DON_DAU_KY_KHONG_THU`). Màn đơn ẩn nút Huỷ đơn, Thu tiền, Cho học trước, Dùng số dư.
- **Hoàn phí, dừng học:** đơn giá đầu kỳ = học phí còn dư ÷ giờ còn lại. Hoàn toàn bộ = học phí còn dư − giờ học sau ngày chốt × đơn giá đầu kỳ − tiền gốc các lần hoàn trước (ngoại lệ R-TIEN-28); hoàn một phần = giờ hoàn × đơn giá đầu kỳ; số dư khi dừng học = giờ mua còn lại × đơn giá đầu kỳ (`app.compute_refund`, `app.compute_stop_balance`).
- **Hiện ở đâu:** danh sách đơn CRM có lọc nhanh «Loại đơn» (Đơn bán, Đầu kỳ; khoá `is_opening` của `list_orders`, `order_group_counts`, `export_orders`), mã đơn đầu kỳ có nhãn «Đầu kỳ»; chi tiết đơn có trường «Loại đơn» và dòng «Học phí còn dư đầu kỳ». Cổng phụ huynh ẩn đơn đầu kỳ (`ph_hours_orders`, `ph_order`).
- **Kiểm thử:** `supabase/tests/database/814_nap_don_dau_ky.test.sql`.
- **Migration 932 (22/12, Q-104): sửa học phí còn dư của ghi danh ĐÃ NẠP.** `app.update_opening_amounts(dòng, ghi thật?)`, chỉ Quản trị (`ADMIN · Tạo`), gọi qua rpc nên dùng được cả bản chính. Dòng `{ma_ghi_danh_cu, hoc_phi_con_du_dong[, row]}`; mỗi dòng sửa `opening_amount` của dòng đơn đầu kỳ (đúng chỗ nạp mới ghi), không đụng giờ, sổ giờ, công nợ, thu thừa. Chỉ nhận: ghi danh có `legacy_ref`; chưa kết thúc (Dừng, Hoàn phí, Chuyển lớp, Hoàn thành bị từ chối); đơn đầu kỳ Đã duyệt 0 đồng, chưa có phiếu thu, khoản tiền vào; sổ giờ chỉ có dòng `DAU_KY` (đã điểm danh trừ giờ, điều chỉnh thì từ chối `HMT_SO_DU_DAU_KY_KHOA`). Số tiền kiểm như khi nạp (`HMT_NAP_THIEU_COT`, `HMT_NAP_TIEN_SAI`, `HMT_NAP_TIEN_AM`; còn tiền mà không có đơn đầu kỳ: `HMT_NAP_TIEN_KHONG_GIO`). Cùng số thì `GIU`, không ghi gì; đổi thì `DOI` và một sự kiện `SUA` trên dòng thời gian đơn (số cũ → số mới). `p_commit = false` là xem trước. Mỗi dòng một giao dịch con. Kết quả không trả mã cũ. Trigger khoá dòng đơn có cờ giao dịch `hmt.opening_fix` chỉ hàm này bật. Kiểm thử: `supabase/tests/database/932_cap_nhat_so_du_dau_ky.test.sql`.
- **Migration 1099 (24/12, Q-192, Chat 21:00): Kế toán «Sửa tiền đầu kỳ» cho MỘT ghi danh nạp** (nút cạnh Điều chỉnh giờ ở GD-02). Số nhập là **tiền đầu kỳ** (tiền còn lại tại ngày nạp), không phải số hôm nay: Hoàn học phí (`app.compute_refund`) tự trừ giờ học sau nạp × đơn giá đầu kỳ.
  - `app.preview_enrollment_opening_amount(ghi danh, số mới)` chỉ đọc; `app.set_enrollment_opening_amount(ghi danh, số mới, lý do)` ghi. Cả hai dùng `app.opening_amount_plan` (kiểm luật) và `app.opening_amount_numbers` (số cho hộp: giờ đầu kỳ = số giờ dòng đơn, đơn giá = tiền ÷ giờ, giờ đã học = tổng `TRU_BUOI`, tiền còn lại hiện nay = tiền − giờ đã học × đơn giá − tiền gốc hoàn trước; giờ đầu kỳ 0 thì để trống).
  - Quyền: Kế toán · Duyệt ở cơ sở của ghi danh (`HMT_KHONG_CO_QUYEN`). Lý do bắt buộc (`HMT_CAN_GHI_CHU`). Tiền âm: `HMT_NAP_TIEN_AM`.
  - Chặn (`HMT_SO_DU_DAU_KY_KHOA`): không phải ghi danh nạp; ghi danh đã đóng; có phiếu Hoàn (`refund_request` chưa xong) hoặc phiếu nghiệp vụ Hoàn, Chuyển phí đang mở; đã có phiếu hoàn Đã chi (tiền đã trả theo số cũ); đơn không còn ở trạng thái nạp (như R2 mig 932). Số mới làm tiền còn lại hiện nay âm: `HMT_SO_DU_DAU_KY_AM` (câu báo nêu giờ đã học, số âm). **Khác mig 932:** đã học, đã Điều chỉnh giờ, đã «Đã kiểm giờ» vẫn sửa được (Chat 21:49: số nhập là tiền đầu kỳ nên giờ học sau nạp vẫn trừ đúng).
  - Chưa có đơn đầu kỳ (Code A 17:46): tạo bằng `app.create_opening_order` với giờ = `DAU_KY` + `DIEU_CHINH` (nếu dương, không thì 0); đơn 0 giờ thì bật `hours_unknown`. Chưa có dòng kiểm nạp mà giờ 0: `HMT_GIO_DAU_KY_CHUA_HOP_LE`. Số mới 0 thì không tạo.
  - Cùng số thì `GIU`, không ghi. Đổi thì một sự kiện `SUA` trên dòng thời gian đơn (số cũ → số mới, lý do). Không đổi giờ, công nợ, thu thừa. Kiểm thử: `supabase/tests/database/1099_sua_tien_dau_ky_ghi_danh_nap.test.sql`.
  - **Mig 1101 (Chat 22:12, Ra soát 21:53):** chặn thêm khi đang có phiếu Dừng học mở (`enrollment_stop` Nháp, Chờ quản lý, Chờ kế toán; phiếu nghiệp vụ `DUNG_HOC` mở): phiếu đã chụp số dư theo tiền cũ. Vá `app.opening_amount_plan`; câu báo nêu cả Dừng học.
- **Migration 821 (09/12):** `hoc_phi_con_du_dong` có phần lẻ (không phải số đồng nguyên) thì dòng Lỗi `HMT_NAP_TIEN_SAI`, câu như `app.import_money` (chỉ nêu tên cột); trước đây bị làm tròn im lặng. Kiểm thử: `supabase/tests/database/821_nap_ghi_danh_tien_phan_le.test.sql`.
- **Migration 939 (22/12): sửa ngày vào lớp của ghi danh ĐÃ NẠP.** `app.update_enrollment_start_dates(dòng, p_dry mặc định true)`, chỉ Quản trị (`ADMIN · Tạo`; phạm vi cơ sở thì chỉ ghi danh cơ sở mình, `HMT_NAP_NGOAI_CO_SO`), qua rpc. Dòng `{ma_ghi_danh_cu, ngay_vao_lop (yyyy-mm-dd)[, row]}`. Sửa `enrollment.start_date`; mọi dòng xếp lớp đang chép ngày này (`enrollment_class.start_date` bằng ngày cũ) đổi theo, mỗi dòng kiểm theo lớp của nó, một dòng bị chặn thì cả ghi danh không đổi; ghi danh đang trống ngày vào lớp thì dòng xếp lớp mang ngày chốt số dư của cơ sở dòng đó (`opening_balance_date`, hàm nạp mig 928 đặt) coi là đang chép, đổi theo; ghi danh không có dòng xếp lớp (Dừng) chỉ đổi ngày ghi danh; kết quả có `class_rows_changed`; rồi tính lại cờ «Lệch lịch» của từng lớp (mig 781). Từ chối: ghi danh đã có điểm danh (`HMT_NGAY_VAO_LOP_DA_DIEM_DANH`); lớp có buổi Đã chốt / Done / Huỷ có tính phí (buổi này cũng dựng danh sách và trừ giờ, mig 102) giữa ngày cũ và ngày mới (`HMT_NGAY_VAO_LOP_QUA_BUOI_CHOT`, danh sách buổi đã dựng theo ngày cũ); ngày mới sau ngày rời lớp (`HMT_NGAY_VAO_SAU_NGAY_ROI`); mã không có (`HMT_NAP_GHI_DANH_CHUA_CO`). Cùng ngày thì `GIU`. Nhật ký chung ghi trường đổi. Ngày vào lớp (dòng xếp lớp) được dùng ở: danh sách điểm danh lúc chốt buổi và giữ chỗ giờ, cờ Lệch lịch, báo cáo HS đang học / sĩ số / thâm niên / bảng lớp, Hồ sơ 360° (lớp gần nhất), tái tục (ngày hết giờ theo lịch thật lúc đọc; phiếu đã sinh giữ ngày đã chụp). Kiểm thử: `supabase/tests/database/939_sua_ngay_vao_lop_ghi_danh_nap.test.sql`.

## Doanh số lịch sử (migration 934, 22/12, Q-116)
- **Bảng `app.legacy_revenue`**: mỗi dòng file HỌC PHÍ cũ (tab «Lộ trình»: tổng học phí sau ưu đãi, ngày làm lộ trình, loại HS; tab «Tái phí»: số tiền, ngày lên) một dòng: `legacy_ref` (mã dòng cũ, duy nhất), cơ sở, học sinh, `revenue_on`, `amount` (> 0), `sale_kind` `MOI` | `TAI_TUC`, môn, khối chụp lúc nạp. Chỉ cho báo cáo kinh doanh: KHÔNG phải đơn, không sinh ghi danh, giờ, không đụng số dư, công nợ, phiếu thu; không màn bán hàng nào đọc hay sửa. RLS: chỉ Quản trị (`ADMIN · Xem`, theo phạm vi: toàn hệ thống hoặc cơ sở mình) đọc; không ai ghi thẳng. «Dọn dữ liệu một cơ sở»: `XOA`.
- **`app.import_legacy_revenue(dòng, p_dry mặc định true)`**, chỉ Quản trị (`ADMIN · Tạo`), qua rpc. Dòng `{ma_dong_cu, co_so, hoc_sinh_ma_cu, ngay (yyyy-mm-dd), so_tien_dong, loai (MOI|TAI_TUC), mon?, khoi?, row}`. Luật: học sinh khớp `legacy_ref` đã nạp ở đúng cơ sở `co_so` (`HMT_NAP_HOC_SINH_CHUA_CO`; mã có ở cơ sở khác: `HMT_NAP_KHAC_CO_SO`); quản trị phạm vi cơ sở chỉ nạp cơ sở mình (`HMT_NAP_NGOAI_CO_SO`); ngày phải TRƯỚC ngày cắt của cơ sở, tham số `bc_legacy_cutoff` (mặc định 2026-12-22, ghi đè theo cơ sở: CS4 đặt bằng ngày đơn bán hệ thống đầu tiên) (`HMT_NAP_SAU_NGAY_CAT`); số tiền đồng nguyên > 0 (`HMT_NAP_TIEN_SAI`); ngày (`HMT_NAP_NGAY_SAI`); loại (`HMT_NAP_LOAI_SAI`); môn trong danh mục `SUBJECT` (`HMT_NAP_MON_SAI`); khối: cột `khoi` nếu có, không thì khối của học sinh (`HMT_NAP_KHOI_SAI`). Chạy lại cùng `ma_dong_cu`: số giống hệt `GIU`, khác `DOI` (sửa tại chỗ), không thêm dòng; mã đã nạp cho cơ sở khác thì từ chối `HMT_NAP_TRUNG_MA_CO_SO_KHAC`, không sửa. `p_dry = true` chỉ báo, không ghi. Mỗi dòng một giao dịch con. Kết quả `{dry, total, tao, doi, giu, loi, amount, rows}`, không trả mã cũ.
- **Báo cáo**: `app.bckd_orders`, `app.bckd_lines` (xem `bao-cao-view.md`) cộng mỗi dòng lịch sử như một đơn bán Đã duyệt một học sinh ở ngày `revenue_on`. Kiểm thử: `supabase/tests/database/934_doanh_so_lich_su.test.sql`.
- **Migration 942 (22/12, Q-116 (b)): học sinh đang thuộc cơ sở khác.** `app.import_legacy_revenue_one` định nghĩa lại: không có học sinh theo `hoc_sinh_ma_cu` ở cơ sở `co_so` thì tìm ở mọi cơ sở; khớp đúng một em thì nhận, kèm cảnh báo `warnings: [{code: HS_CO_SO_KHAC, message}]`; khớp nhiều em (mã cũ trùng giữa các cơ sở) thì `HMT_NAP_HS_TRUNG_MA_CO_SO_KHAC`. Doanh số vẫn ghi cho cơ sở của dòng, không đổi cơ sở của học sinh; người nạp vẫn phải có phạm vi cơ sở của dòng. Báo cáo (M01, M02, M03, 12 tháng) đã gom theo cơ sở của dòng doanh số nên không đổi; bảng nhân viên và tỉ lệ chốt sau test không cộng dòng lịch sử như cũ. Thay mã lỗi `HMT_NAP_KHAC_CO_SO` của hàm này. Kiểm thử: `supabase/tests/database/942_doanh_so_lich_su_hs_khac_co_so.test.sql`.
- **Migration 1083 (24/12, Chat 10:17): đối doanh số cũ từng dòng.** `app.legacy_revenue_rows(p_branch_code, p_after mặc định null, p_limit mặc định 500)`: chỉ Admin (`ADMIN · Xem`; phạm vi cơ sở thì chỉ cơ sở mình, `HMT_KHONG_CO_QUYEN`); mã cơ sở không có thì `HMT_KHONG_TIM_THAY`. Chỉ đọc. Trả `{rows: [{ma_dong_cu, ngay, mon, khoi, loai (Mới / Tái tục), so_tien}], last, more, total}` theo thứ tự mã dòng cũ, trang keyset tối đa 500 dòng. Giá trị thật (không băm) để đối với file HỌC PHÍ. Kiểm thử: `supabase/tests/database/1083_doanh_so_lich_su_tung_dong.test.sql`.
- **Migration 1110 (25/12, Chat 15:41): doanh số cũ từng dòng có lọc, để đối sau nạp.** `app.legacy_revenue_list(p_branch_code, p_month, p_student, p_kind, p_offset, p_limit)`: chỉ Quản trị (`ADMIN · Xem`; phạm vi cơ sở thì chỉ cơ sở mình, `HMT_KHONG_CO_QUYEN`). Lọc theo tháng (ngày bất kỳ trong tháng), em (mã HS, mã cũ hoặc một phần tên), loại (`MOI` / `TAI_TUC`, sai mã thì `HMT_THAM_SO_SAI`). Phân trang theo `list_page_size_default` và `list_page_size_max`. Chỉ đọc. Trả `{total, tong_tien, rows: [{ma_dong_cu, ngay, hoc_sinh_ma, hoc_sinh_ten, mon, khoi, loai, so_tien}]}`, sắp theo ngày rồi mã dòng cũ. Hàm 1083 giữ nguyên. Kiểm thử: `supabase/tests/database/1110_doanh_so_cu_tung_dong_loc.test.sql`.

## Nút đối soát ở bước «Kết quả» của «Nạp cả bộ» QT-18 (thẻ C-1512-NUT-DOI-SOAT, 15/12/2026)
Chỉ giao diện, không migration (dùng `app.import_export_check` mig 870, `app.log_export` mig 11). Màn QT-18 chỉ Admin vào được; máy chủ vẫn kiểm `ADMIN·XEM` (xuất) và `ADMIN·XUAT` (nhật ký).
- **Tải JSON đối soát:** tải `report.reconcile` (kết quả `app.import_reconcile` của lượt nạp vừa rồi: khớp, lệch, sai từng chỉ số). Chỉ số liệu, không dữ liệu cá nhân.
- **Xuất kiểm tra đối soát:** muối ngẫu nhiên 32 ký tự hex (`crypto.getRandomValues`) mỗi lần bấm; với từng cơ sở trong cột `co_so` của file gọi `import_export_check` loại `COHOI`, `PHIEUTEST` (lấy hết các trang theo `next_after`) và `TONG_KIEM`; tải một file JSON. **Muối hiện MỘT lần trên màn** để người kiểm dùng khi đối chiếu; không lưu, không nằm trong file tải, không vào nhật ký. Ẩn bằng nút «Đã ghi lại, ẩn muối» hoặc khi đóng hộp.
- **Nhật ký:** mỗi lần xuất ghi `app.export_log` (ai, lúc nào, phân hệ `ADMIN`, `{loai: XUAT_KIEM_TRA_DOI_SOAT, co_so: […]}`, số dòng); không có muối.
- Kiểm thử: `src/pages/nhap-du-lieu/exportCheck.test.ts` (muối ngẫu nhiên, phân trang, muối không lọt vào kết quả và nhật ký).

## Đối soát từng dòng bằng mã băm (mig 935, việc 16.7)

`app.legacy_row_fingerprints(p_kind, p_branch_code, p_salt, p_after, p_limit)`: chỉ Admin (`ADMIN·XEM`), phạm vi Cơ sở mình thì chỉ cơ sở mình; chỉ chạy khi `app.deployment_env` ghi STAGING hoặc tham số `legacy_fingerprint_enabled` bật (mặc định tắt, để dùng trên bản chính khi nạp thật); muối ≥ 16 ký tự. Mỗi bản ghi nạp (có `legacy_ref`) của cơ sở một dòng `{ref: băm mã cũ, h: {trường: [mã băm chấp nhận]}}`, trang theo `ref` ≤ 500 dòng (`next_after`, `con_nua`). **Không trả giá trị gốc, không trả mã cũ.**

- Mã băm = sha256(`muối|tên trường|giá trị chuẩn hoá`). Chuẩn hoá `app.legacy_canon`: chữ cho danh mục, mã (bỏ dấu, chữ thường, gộp khoảng trắng), họ tên GIỮ DẤU (NFC, chữ thường, gộp khoảng trắng: sai dấu ra LỆCH), lịch học (`thứ HH:MM-HH:MM` thứ ISO, sắp thứ tự, nối «;»), SĐT (0xxxxxxxxx), ngày (yyyy-mm-dd), số (dấu chấm, bỏ số 0 thừa, 6 chữ số lẻ), năm (4 chữ số).
- Một trường nhiều mã băm chấp nhận: SĐT chính và thứ hai; mục danh mục theo tên, mã, mã cũ; người phụ trách theo tên đăng nhập hoặc mã cũ; cơ sở theo mã hoặc tên. Trống ở hệ thống: mảng rỗng.
- `hoc_sinh`: ho_ten, nam_sinh, khoi, sdt_ph, ten_ph, co_so. `lop`: mon, khoi, loai (nhom/rieng), phan_loai, si_so_toi_da, trang_thai (mo/dong), so_buoi_da_hoc, ngay_khai_giang, lich_hoc (từ khung giờ đang dùng; ô file sai dạng thì CHƯA SO ĐƯỢC). `ghi_danh`: ma_hs_cu, ma_lop_cu (lớp đang xếp, không có thì mã lớp ở dòng đối chiếu lúc nạp), trang_thai, gio_con_lai (dòng sổ giờ Đầu kỳ), ngay_vao_lop, so_du (đơn đầu kỳ). `co_hoi`: ngay_tao, co_so, nguon_goc, nguon, medium, giai_doan, nhom_con, nguoi_phu_trach, sdt_ph, ten_hs, nam_sinh (các em nối «;»), ngay_chot.
- Không so: đơn giá ghi danh (file nạp không có cột; CSV ghi ở cột `truong_khong_so`). **`doanh_so` (mig 941):** mỗi dòng `app.legacy_revenue` (mig 934) của cơ sở, `ref` = băm `legacy_ref` (cột `ma_dong_cu`); trường `so_tien` (số), `ngay` (ngày doanh số), `loai` (nhận mã MOI/TAI_TUC và chữ Mới/Tái tục). Script đọc tệp doanh số bằng `--doanh-so <xlsx|csv>` (cột như `app.import_legacy_revenue`); không truyền thì bỏ qua loại này trừ khi chọn rõ trong `--loai`. Lệch có chủ đích sẽ hiện LỆCH: ghi danh Dừng ghi 0 giờ; ghi danh của lớp đóng thành Chờ xếp lớp; nhóm con bị bỏ khi nạp.
- Lấy dữ liệu: nút «Xuất kiểm tra đối soát» ở QT-18 tải thêm phần `TUNG_DONG` (năm loại, mọi trang; `doanh_so` từ mig 941); môi trường chưa bật thì ghi `TUNG_DONG_LOI` (mã lỗi), phần mig 870 vẫn chạy.
- So: `HMT_DOI_SOAT_SALT=<muối> node scripts/doi-soat/tung-dong-cli.ts --nap NAP_*.xlsx --db <file xuất>.json --co-so CS5 [--co-hoi <file cơ hội>] [--ra <thư mục>]` → `TUNG_DONG_<cơ sở>.csv` (`ma_cu_bam, loai, ket_qua` KHỚP / LỆCH / CHƯA SO ĐƯỢC / THIẾU TRÊN STAGING / THỪA TRÊN STAGING, `truong_lech`, `truong_chua_so`, `truong_khong_so` chỉ tên trường; màn hình in số dòng theo từng trường). Tên phụ huynh của học sinh ghép từ tab 01_PHUHUYNH theo SĐT.
- Kiểm thử: pgTAP `935_doi_soat_tung_dong_ma_bam` và Vitest `scripts/doi-soat/tung-dong.test.ts` dùng CÙNG bộ ví dụ chuẩn hoá và mã băm.

### Bổ sung theo LUAT-DOI 1.6 (mig 985, Chat OK 22/12 22:26)
- `hoc_sinh` thêm: ngay_sinh (đủ ngày), gioi_tinh (mã NAM/NU hoặc chữ Nam/Nữ), truong, ghi_chu (cột goal; thấy nhóm «Năm sinh ước theo khối»).
- `ghi_danh`: **một dòng mỗi mã ghi danh cũ**; cặp Đại/Hình (mig 959, legacy_ref «…#DAI», «…#HINH») gộp về mã gốc, giờ và tiền **cộng hai nửa** phải bằng file. Thêm: ma_lop_cu_2 (lớp nửa Hình; ma_lop_cu là lớp nửa Đại), trang_thai_2 và ngay_vao_lop_2 (tình trạng, ngày vào lớp của nửa Hình, so với cùng ô file: hai nửa khác nhau thì LỆCH; trang_thai, ngay_vao_lop lấy nửa Đại), gio_du_kien, gio_da_hoc, gio_da_hoc_cu (số đã nạp ở `app.legacy_enrollment_check`), bao_luu_tu, bao_luu_den (`app.enrollment_hold` mới nhất; không có bảo lưu thật thì bao_luu_tu lấy `app.enrollment.legacy_hold_from` của mig 990, đọc qua `to_jsonb` nên chạy được cả khi chưa có cột), gio_con_lai_dung (ghi danh Dừng: giờ còn lại ở dòng đối chiếu `remaining_hours`; giờ trên sổ vẫn so ở gio_con_lai, sổ 0 thì ra LỆCH), ngay_dung (ngày dừng, hoặc ngày ra lớp của lớp đã đóng), ly_do_dung (Dừng thiếu lý do so với «Lý do khác»), mon (cặp Đại/Hình không so môn). **Không có chỗ «bỏ qua» tính KHỚP (Chat 23:05):** ô file trống mà DB cũng trống là khớp; ô file trống mà DB có giá trị hệ thống tự điền (bao_luu_tu, ngay_dung, ngay_vao_lop, ngay_khai_giang, ngay_chot, môn của cặp) ghi CHƯA SO ĐƯỢC; ô trống script thay bằng giá trị hàm nạp tự ghi (gio_da_hoc_cu 0, ly_do_dung KHAC, trang_thai CHO_XEP_LOP, so_buoi_da_hoc 0, phan_loai CB, lịch lớp riêng đã đóng, công nợ/thu thừa 0): khác DB thì LỆCH, giống DB thì CHƯA SO ĐƯỢC. Cột `truong_chua_so` ghi tên trường.
- Loại mới `phu_huynh` (tab 01_PHUHUYNH): ho_ten, sdt, sdt_2 (trùng SĐT 1 thì so như trống), ho_ten_2, dia_chi, email, co_so.
- Loại mới `so_du` (tab 09_SODU), khoá = mã HS cũ: cong_no (số dương như file), thu_thua, ngay_chot (trống thì không so). Dòng công nợ và thu thừa đều 0 thì hàm nạp không ghi gì: script bỏ qua.
- `app.legacy_rows_without_ref(p_branch_code)`: số bản ghi KHÔNG có mã cũ theo bảng (phu_huynh, hoc_sinh, lop, ghi_danh, co_hoi, so_du, doanh_so), cùng luật quyền, phạm vi, môi trường. Phần xuất ghi `KHONG_MA_CU`; script in và coi khác 0 là chưa sạch (chiều ngược: bản ghi trên staging không thuộc file nạp nào).
- Cách làm cho người rà (mỗi người tự xuất, tự chạy; muối hiện một lần, file tải về máy mình, không đưa lên artifact hay thư): QT-18 «Xuất kiểm tra đối soát» → `HMT_DOI_SOAT_SALT=<muối> node scripts/doi-soat/tung-dong-cli.ts --nap NAP_CSx.xlsx --db <file xuất>.json --co-so CSx --ra DU-LIEU-MIGRATE/DOI-TUNG-DONG-<vòng>` (thêm `--doanh-so <tệp>` khi đối doanh số).
- Kiểm thử: pgTAP `985_doi_tung_dong_bo_sung`, Vitest `scripts/doi-soat/tung-dong.test.ts` (khối «Mig 985»).

### Cơ hội: em đã nối hồ sơ học sinh (mig 1028, Migrate 10:54 23/12)
- Nạp học sinh sau cơ hội thì em trong danh sách em được nối với hồ sơ (`app.import_link_prospect_student`), ô tạm họ tên, năm sinh bị xoá. Vòng 5 vì thế ra `ten_hs` LỆCH 215 dòng dù dữ liệu đúng.
- `app.legacy_fp_co_hoi` nay đọc qua hồ sơ: `ten_hs` lấy họ tên ở hồ sơ khi em đã nối.
- `nam_sinh` nhận hai chuỗi: chuỗi ô tạm (cũ) và chuỗi đọc qua hồ sơ. Luật nối chỉ nối khi năm sinh trống hoặc trùng, nên file gốc khớp một trong hai.
- Vẫn chỉ trả mã băm có muối. Quyền, môi trường như mig 935. Script không đổi.
- Kiểm thử: pgTAP `1028_doi_co_hoi_ten_hs_da_noi`.

## Lần nạp gần nhất theo loại (migration 979, QT-L5, 22/12)
- `app.list_import_last()`: lần nạp gần nhất của mỗi loại từ `app.import_log` (cả nạp từng loại lẫn nạp cả bộ; nạp cả bộ ghi một dòng mỗi lô nên cộng mọi lô cùng `run_id` và loại thành một lần): thời điểm, số dòng tổng, đã nạp, trùng, lỗi, tên người nạp. Không trả tên tệp (tên tệp có thể chứa tên học sinh).
- Chỉ người có quyền nạp dữ liệu (ADMIN TAO) gọi được; người khác lỗi `HMT_KHONG_CO_QUYEN`. Chỉ đọc, dùng chỉ mục `import_log_kind_idx`.
- Màn Nhập dữ liệu thêm cột «Lần nạp gần nhất»: ngày giờ, «đã nạp/tổng dòng · người nạp», hoặc «Chưa nạp»; đang tải hiện «Đang tải…», lỗi hiện «Không tải được».
- Kiểm thử: `supabase/tests/database/979_nhap_du_lieu_lan_nap_gan_nhat.test.sql`.

## Nạp học sinh không lưu khối (migration 952, Q-124)
- `app.import_one_student` (bản mig 946): cột `khoi` không bắt buộc và không lưu (khối tính từ năm sinh, mig 950). Có ghi thì vẫn kiểm số 1..12 (`HMT_KHOI_SAI`); khác khối tính từ năm sinh thì cảnh báo dòng, vẫn nạp. Năm sinh vẫn bắt buộc.
- `app.legacy_fp_hoc_sinh` (bản mig 935): trường `khoi` của mã băm đối soát lấy khối tính từ năm sinh; lệch nghĩa là khối trong file khác khối tính.
- `app.import_legacy_revenue_one` (bản mig 942): dòng doanh số lịch sử không có cột `khoi` thì chụp khối tính từ năm sinh của em (trước đọc cột `student.grade`, nay không còn ghi). Có cột `khoi` thì vẫn lấy theo file.
- **Migration 1120 (26/12, Chat 18:51): cột `nguon` tuỳ chọn («Nguồn HS» của sổ HSM).** `app.legacy_revenue` thêm `source_code`. `app.import_legacy_revenue_one` (bản mig 952 thêm đoạn mig 1120) khớp `nguon` với danh mục Nguồn (`SOURCE`) theo mã, tên hoặc tên cũ (`legacy_ref`), không phân biệt hoa thường, dấu, khoảng trắng thừa. Không khớp hoặc khớp nhiều mục: nguồn trống, dòng vẫn nạp, cảnh báo `warnings: [{code: NGUON_KHONG_KHOP, message}]`; không tự tạo danh mục. Chạy lại: so cả nguồn (khác thì `DOI`); tệp không có cột `nguon` thì giữ nguồn đã nạp. Dữ liệu đã nạp có nguồn trống tới khi nạp lại tệp có cột `nguon`. Kiểm thử: `supabase/tests/database/1120_doanh_so_cu_nguon_hs.test.sql`.
- Màn Nhập: mẫu Học sinh bỏ `khoi` khỏi cột bắt buộc.
- Kiểm thử: `supabase/tests/database/952_nap_khong_ghi_khoi.test.sql`.

## Mig 990: Bảo lưu có ngày bắt đầu, không có hạn (22/12/2026, vòng nạp 2)
- Cột `app.enrollment.legacy_hold_from` (date): «bảo lưu từ ngày» theo dữ liệu cũ (cột `bao_luu_tu`), chỉ ghi khi file không có `bao_luu_den`. Không tạo bảo lưu giả, không đoán hạn; không có Tiếp tục học, Gia hạn, tự hết hạn cho tới khi lập phiếu bảo lưu.
- `app.import_enrollment_hold` (chép bản 968): thiếu hạn thì ghi cột trên và vẫn cảnh báo lập phiếu tay; có hạn thì tạo bảo lưu thật như cũ và xoá cột trên.
- Màn Ghi danh, Học sinh của lớp, hộp Tạo phiếu đọc cột thẳng từ bảng (RLS `enrollment_read`), một lần gọi mỗi màn: «Bảo lưu từ dd/mm/yyyy · chưa có hạn». Có bảo lưu thật thì dùng ngày của bảo lưu thật.
- Công cụ đối từng dòng (#1694) so `bao_luu_tu` với `legacy_hold_from` khi không có bảo lưu thật.
- Kiểm thử: `990_nap_bao_luu_tu_ngay`.
- **Phương án b (Chat 23:31, nới 00:23 23/12 vì dữ liệu thật không có ngày bắt đầu):** ghi danh Bảo lưu theo dữ liệu cũ (`app.enrollment_is_legacy_hold`: đang Bảo lưu, nạp từ dữ liệu cũ (có `legacy_ref`), chưa có bản ghi bảo lưu nào) được lập phiếu Bảo lưu mới. `enrollment_hold_check_dates`, `apply_enrollment_hold_dates` chép bản 968, chỉ thêm cho trường hợp này: không áp giới hạn lùi ngày; ngày bắt đầu không sau hôm nay; số tháng tối đa tính từ hôm nay; học lại về Đang học; lập xong bỏ `legacy_hold_from`. Mọi ghi danh Bảo lưu khác vẫn bị chặn như 968. Hộp Tạo phiếu điền sẵn ngày bắt đầu cũ nếu có, không thì người lập tự nhập. Màn ghi «Bảo lưu (dữ liệu cũ) · chưa có ngày bắt đầu và ngày học lại. Lập phiếu bảo lưu để bổ sung.»

## Nạp Lớp: ghép giáo viên chỉ theo mã nhân viên cũ (migration 1022, 23/12/2026)

- `app.import_one_class` ghép giáo viên theo `legacy_staff_code` (mã nhân viên cũ, cột `ma_nv` khi nạp Người dùng) bằng cột `ma_gv` của file Lớp.
  - Đúng một tài khoản mang mã: gắn.
  - Không ai mang mã: để trống, cảnh báo «Chưa ghép được giáo viên».
  - Từ hai tài khoản trở lên: không gắn, cảnh báo «Có nhiều tài khoản cùng mã giáo viên cũ».
- Bỏ nhánh đoán theo mã nhân sự mới (`'GV' || ma_gv`): mã GV mới cấp tuần tự có thể trùng số với mã cũ của người khác.
- Thứ tự nạp: Người dùng (có `ma_nv`) trước, Lớp sau. Lớp đã nạp (trùng `ma_lop_cu`) bị bỏ qua, nên nạp lại không gắn thêm giáo viên.
- Kiểm thử: `1022_nap_lop_ghep_gv_chi_theo_ma_cu.test.sql`.

## Ghi danh Hoàn thành, Dừng: «Lớp đã học» (migration 1029, 23/12/2026)
- Lỗi: ghi danh Hoàn thành hoặc Dừng nạp từ dữ liệu cũ thiếu ngày vào lớp hoặc ngày dừng thì không có dòng xếp lớp (mig 966, 997 không đoán ngày), nên danh sách Ghi danh, hồ sơ ghi danh, tab Học tập của hồ sơ học sinh hiện «chưa có lớp».
- Sửa (Chat chọn (a) 11:27): hàm phụ `app.enrollment_past_class(id)` trả lớp đã học của ghi danh Hoàn thành, Dừng không còn dòng xếp lớp đang mở. Ưu tiên dòng xếp lớp đã đóng gần nhất; không có thì lấy lớp ghi ở dòng đối chiếu nạp cũ (`app.legacy_enrollment_check.class_id`). `app.enrollment_list` và `app.enrollment_record` trả thêm `past_class`. Giao diện hiện «Lớp đã học: …» chữ mờ; hồ sơ ghi danh thêm «(dữ liệu cũ, không có ngày)».
- Không thêm cột, không vá hàm nạp: dòng đối chiếu đã giữ lớp của mọi ghi danh nạp, nên ghi danh đã nạp cũng hiện.
- Không đổi: không tạo dòng xếp lớp, không ghi ngày. Lọc lớp, Group By Lớp vẫn theo lớp đang xếp (nhóm «Chưa có lớp»). Sĩ số, nhóm «Đã rời» của lớp, danh sách buổi, điểm danh, báo cáo không đổi.
- Quyền: hàm phụ không cấp cho người dùng, chỉ gọi trong hai hàm đọc đã kiểm phạm vi.
- Kiểm thử: `1029_ghi_danh_lop_da_hoc.test.sql`.

## Hồ sơ ghi danh nạp: «đã học trước đó N giờ» (migration 1071, 24/12/2026)
- Lỗi (Soi UX Đào tạo 163): ghi danh nạp từ file cũ chỉ nạp giờ còn lại (luật 08/12), nên hồ sơ hiện «Giờ cấp 26, Đã học 0» dù em đã học trước khi nạp.
- Sửa: `app.enrollment_record` trả thêm `legacy_studied_hours` = giờ «Đã học» ghi trong file cũ (`app.legacy_enrollment_check.studied_hours`); không phải ghi danh nạp hoặc file ghi 0 giờ thì null. Hồ sơ ghi danh (GD-02) hiện chú thích «Nạp từ hệ cũ: đã học trước đó N giờ» dưới Quỹ giờ.
- Không đổi: quỹ giờ, Đã học, Còn lại; không thêm cột, không vá hàm nạp.
- Quyền: chỉ lộ một con số của ghi danh mà người xem đã được `app.enrollment_record` kiểm phạm vi.
- Kiểm thử: `1071_ghi_danh_da_hoc_truoc_khi_nap.test.sql`.

## Nạp Lớp: CSKH phụ trách (migration 1036, 23/12/2026)
- Tab Lớp nhận cột `ma_cskh`: mã nhân viên cũ (`legacy_staff_code`) hoặc tên đăng nhập (không phân biệt hoa thường) của CSKH phụ trách; gắn `app.class.cskh_id`.
- Luật: đúng một tài khoản nhân viên khớp thì gắn. Không ai khớp: để trống, cảnh báo «Chưa ghép được CSKH phụ trách». Từ hai tài khoản trở lên (kể cả mã cũ người này trùng tên đăng nhập người khác): không gắn, cảnh báo «Có nhiều tài khoản cùng mã CSKH». Cột trống: không gắn, không cảnh báo. Không đoán.
- Hàm phụ `app.import_staff_matches(chữ)` (không cấp cho người dùng); vá `app.import_one_class` trên thân đang chạy (sau 1022).
- Kiểm thử: `1036_nap_lop_cskh_phu_trach.test.sql`.

## Nạp Lớp: giáo viên theo từng thứ (migration 1038, 23/12/2026)
- Tab Lớp nhận cột không bắt buộc `gv_theo_thu`, dạng `T3=2012; T6=2017; CN=2005` (T2..T7, CN; mã giáo viên cũ). Dùng cho lớp riêng mà mỗi thứ một giáo viên.
- Luật: khung giờ của thứ có trong cột lấy giáo viên của thứ đó; thứ không ghi dùng `ma_gv` như cũ. Cột trống: như trước.
- Ghép mã như 1022: chỉ theo `legacy_staff_code`, đúng một tài khoản mới gắn. Không ai hoặc nhiều người: khung đó để trống giáo viên, cảnh báo nêu thứ; không lấy `ma_gv` thay.
- Chặn cả dòng (`HMT_NAP_GV_THEO_THU_SAI`): sai dạng, một thứ ghi hai lần, thứ không có trong lịch học, lớp có hai khung cùng một thứ.
- Lớp đã kết thúc hoặc lớp riêng chưa có lịch: bỏ qua cột, cảnh báo. Lớp đã có (trùng mã cũ) không đổi. Luật trùng giờ người dạy R-LOP-08 giữ nguyên.
- Hàm phụ `app.import_slot_teachers(khung, chữ, giáo viên mặc định)` (không cấp cho người dùng); vá `app.import_one_class` trên thân đang chạy (sau 1036).
- Kiểm thử: `1038_nap_lop_gv_theo_thu.test.sql`.

## Nạp Lớp: giáo viên phụ trách khi lớp chưa có lịch (migration 1080, 24/12/2026)

- Lỗi: giáo viên chỉ lưu ở khung giờ; lớp riêng nạp không lịch (mig 927) mất `ma_gv` của file (đối web vòng 8: 16 lớp).
- Cột mới `app.class.planned_teacher_id`. Bộ nạp ghi khi lớp riêng không lịch mà `ma_gv` ghép được (luật 1022: đúng một tài khoản).
  Lớp có lịch, lớp đã kết thúc: không ghi.
- `app.list_classes`, `app.get_class_record` trả `planned_teacher_name` chỉ khi lớp chưa có khung giờ đang dùng. Màn danh sách Lớp,
  thẻ Kanban, hồ sơ lớp hiện «<tên> (chưa có lịch)» ở ô Giáo viên.
- Không đổi: quyền giáo viên, cổng Giáo viên, lọc «Chưa có giáo viên», sắp theo Giáo viên vẫn theo khung giờ. Thêm khung giờ sau không tự điền.
- Kiểm thử: `1080_lop_gv_phu_trach_chua_co_lich.test.sql`.

## Nạp Cơ hội: giữ nhóm con L5, L6 của file (migration 1044, 23/12/2026)
- Quyết định: Q-149 đọc lại (Chat 23/12): nhóm con đúng nghĩa của Excel («Huỷ test» giữ L5M, «Đã test chưa có kết quả» giữ L6A). Thay câu 5 của mig 815 cho L5, L6.
- `app.import_one_opportunity`: L5, L6 giữ mã `nhom_con` của file khi có trong danh mục và thuộc đúng giai đoạn. Mã sai: như cũ (hệ thống tính, chữ vào ghi chú, không chặn). Mã trống: hệ thống tính. L8 không đổi (theo tiến độ đơn, trừ L8D).
- `app.import_opp_refresh_substage` (chỉ hàm nạp gọi): cơ hội L5, L6 chưa có phiếu test nào mà đang có nhóm con thì giữ (`app.opp_keep_substage_without_test`, không cấp cho người dùng). Nạp phiếu thật sau thì tính như cũ.
- Không đổi thao tác thật: tạo, nộp, chấm, huỷ phiếu, đổi giai đoạn, gộp trùng (`app.refresh_opportunity_l5_substage`) vẫn theo luật 08/12. Không hồi tố dữ liệu đã nạp.
- Vá trên thân đang chạy (giữ vá ngày VN của mig 1006). Kiểm thử: `1044_nap_giu_nhom_con_goi.test.sql`, sửa hai bài của `815_nap_co_hoi_phieu_test_luat_moi.test.sql`.

## Ghi danh đã nghỉ: hiện ngày vào lớp của file (migration 1087, 24/12/2026)

- Ngày vào của file (`ngay_vao_lop`) luôn lưu ở `app.enrollment.start_date`; ghi danh Dừng, Hoàn thành thiếu ngày dừng không có dòng xếp lớp (mig 997).
- `app.enrollment_list` cột `class_start_date`: dòng xếp lớp đang mở; không có thì dòng xếp lớp gần nhất; không có dòng nào mà ghi danh Dừng,
  Hoàn thành thì ngày bắt đầu của ghi danh. Hồ sơ ghi danh: «Lớp đã học: … (dữ liệu cũ, vào lớp dd/mm/yyyy, không có ngày rời)».
- Không tạo dòng xếp lớp, không đoán ngày rời; sĩ số, điểm danh, trừ giờ, báo cáo vẫn đọc dòng xếp lớp.
- Kiểm thử: `1087_ngay_vao_ghi_danh_da_nghi.test.sql`, `enrollLogic.test.ts`.

## Em học hai cơ sở khi nạp (Code A, 25/12/2026, migration 1109, Q-198)
- Ghi danh không có lớp (Dừng ở lớp không nạp, Chờ xếp lớp không lớp): cơ sở ghi danh theo cột mới `co_so` của tab `04_GHIDANH`; trống thì theo cơ sở học sinh như cũ; sai mã `HMT_NAP_CO_SO_SAI`. Có lớp vẫn theo cơ sở lớp (mig 947).
- Điểm danh cũ: không có em ở cơ sở của dòng mà có đúng một hồ sơ cùng mã cũ ở cơ sở khác **và** em có ghi danh ở cơ sở của dòng thì ghép vào hồ sơ đó (dòng vẫn theo cơ sở của dòng). Không có ghi danh ở cơ sở dòng: `HMT_NAP_KHAC_CO_SO` như cũ.
- Kiểm thử: `supabase/tests/database/1109_hoc_hai_co_so.test.sql`.

## Huỷ ghi danh nạp nhầm (migration 1130, 28/12/2026)
Đường lui khi nạp nhầm ghi danh, thay cho Dừng học, Hoàn phí (hai đường đó làm sai số dừng, tiền hoàn). Căn cứ spec 03 «Chỉ Admin xoá bản ghi nhập nhầm, vẫn có nhật ký». Chưa có màn hình.
- `app.legacy_enrollment_void_preview(ids uuid[])`: Quản trị (ADMIN · Huỷ) xem trước, không ghi. Mỗi em: mã, mã cũ, cơ sở, lớp, giờ đầu kỳ, mã và tiền đơn đầu kỳ, `can_void`, `blockers` (mã luật + câu). Cả lô: `can_void_all`.
- `app.legacy_enrollment_void(ids uuid[], lý do)`: Quản trị làm thật. Khoá dòng ghi danh, đơn (`for update`), kiểm lại luật trong cùng giao dịch; một em vướng thì cả lô dừng (`HMT_HUY_NAP_VUONG`, chỉ nêu mã ghi danh và lý do, không tên, SĐT). Thiếu lý do `HMT_THIEU_LY_DO`; rỗng `HMT_HUY_NAP_TRONG`.
- Luật chặn (`app.legacy_enrollment_void_blockers`, nội bộ): không có mã cũ; đã điểm danh; sổ giờ có dòng khác `DAU_KY`; đơn không phải đơn đầu kỳ riêng của em; đơn có phiếu thu, tiền vào, học trước trả sau, lịch đóng tiền, chiết khấu; có ticket, chuyển lớp, bảo lưu, hoàn phí, số dư khách hàng; phiếu dừng không cùng giao dịch nạp với ghi danh; ghi chú người dùng; nhật ký duyệt; cơ hội đã sửa sau lần nạp.
- Xoá (cờ `hmt.hard_delete`, lý do vào `audit_log`): dòng xếp lớp, sổ giờ đầu kỳ, phiếu dừng do nạp sinh, dòng đối chiếu `legacy_enrollment_check`, ghi danh, đơn đầu kỳ (đơn, dòng, sự kiện), thông báo, hẹn ẩn, ghi chú hệ thống trỏ tới ghi danh, đơn. Học sinh, phụ huynh, lớp giữ nguyên. Không sinh dừng học, tiền hoàn, thông báo. Nạp lại cùng mã cũ tạo ghi danh mới.
- Cơ hội L8D (Ra soát 20:08): trigger mig 850 chuyển L8D → L8C khi nạp đơn đầu kỳ cho em của cơ hội. Huỷ mà không em nào của cơ hội còn đơn đầu kỳ (không tính các ghi danh cùng lô) thì trả về L8D, giữ ngày chốt, bỏ ghi chú hệ thống «chuyển L8C» (`app.legacy_enrollment_void_opps`, nhận ra bằng ghi chú cùng thời điểm với dòng đơn đầu kỳ, kể cả dòng của ghi danh đã huỷ trước). Lịch sử giai đoạn chỉ thêm: thêm dòng L8C → L8D, hai dòng cũ giữ. Cơ hội người dùng đã sửa sau lần nạp (không còn L8C, dừng chăm sóc, có lịch sử hay dòng sửa mới) thì chặn `CO_CO_HOI_DA_SUA`, xử lý tay.
- Mã GD, DH đã cấp để trống số (Chat chốt 28/12); ghi ở `app.legacy_enrollment_void_log` (mã, đơn, mã cũ, lý do, người, lúc, bản chụp jsonb). Chỉ Quản trị đọc; chỉ thêm; công cụ dọn staging xoá theo cơ sở (pha 1).
- Kiểm thử: `supabase/tests/database/1130_huy_ghi_danh_nap_nham.test.sql`.
