# Quy trình nạp CS4 hoàn chỉnh (Phase 1, lên STAGING)

Viết theo đúng thứ tự thực tế chạy ngày 14/12/2026 (Agent Migrate). Dùng cho lần nạp THẬT và Phase 2 để không phải dò lại. Bổ sung cho `nap-cs4-kiem-truoc-va-doi-soat.md` (kiểm và đối soát chi tiết) và `apps-script-chuan-bi-nap.md` (công cụ gom).

**Luật chung mọi bước**
- Chỉ STAGING cho đến khi anh Trường tự đưa lên chạy thật. Không xin, không dùng khoá chạy thật.
- Không chép tên, SĐT, CCCD, số tài khoản, id file thật vào thư, repo, log, PR, biên bản. Chỉ ghi SỐ ĐẾM và mã dòng (tab + số dòng).
- Không sửa file nguồn gốc. Không sửa tay DB. Số lạ hoặc lệch: DỪNG và báo Chat.
- Hai điểm dừng bắt buộc: trước DỌN chạy thật và trước NẠP, báo Chat và chờ xác nhận.
- Ký hiệu: **Ai** = người làm; **Bắt đầu khi** = điều kiện; **Xong khi** = cách kiểm; **Hay gặp** = lỗi và xử lý.

## Bước 0. Điều kiện chung
- **Ai:** Chat kiểm, Agent Migrate xác nhận.
- **Bắt đầu khi:** các PR công cụ đã gộp vào `main` và staging đã cập nhật migration tương ứng (công cụ dọn, TRUY_VET, đối soát, Valid=FALSE, `dong_du_lieu`, nhóm SĐT học sinh đa file, tra chéo tên con, CAN_NGUOI_XEM cho giai đoạn trống, thiếu khối, tình trạng phiếu trống: xem tài liệu `khuon-mau-cs4-da-sua-va-con-thieu.md`).
- **Xong khi:** Chat ghi số PR đã gộp vào thư giao việc.
- **Hay gặp:** gom xong mới phát hiện thiếu luật (ngày 14/12: thiếu R3, R6 sau lần gom đầu). Khi công cụ thiếu luật thì DỪNG gom, xin Code A sửa; không sửa tay kết quả.

## Bước 1. Chuẩn bị máy chạy
- **Ai:** Agent Migrate (dùng lượt Chrome của anh Trường: mở file máy chạy, không nhập mật khẩu, không gửi thư, đóng tab khi xong; trả lượt sau khi xong).
- **Bắt đầu khi:** có id file máy chạy và id các file nguồn (anh đưa qua QUYET-DINH-ANH.md; id file nguồn thật chỉ nằm trong tab `CS4_FILE_THAT` của máy chạy, không chép đi nơi khác).
- **Làm:** kiểm hiện trạng bằng công cụ Google Sheets (chỉ đọc): tab `COT_NGUON` có cột `dong_du_lieu` chưa; mã Apps Script là bản nào; dòng CS4 của `CAU_HINH_CO_SO` đang trỏ file giả hay thật; `QUY_DOI` còn dòng của bộ giả không.
- **Xong khi:** biết đủ 4 điều trên, ghi vào thư báo Chat. Chưa ghi ô nào.
- **Hay gặp:** công cụ Sheets không đọc được mã Apps Script, nên chỉ biết gián tiếp (COT_NGUON cũ cho thấy mã cũ). Cứ coi là cần dán lại.

## Bước 2. Dán mã gom từ `main`
- **Ai:** Agent Migrate (Chrome).
- **Bắt đầu khi:** Bước 1 xong; Code A đã dựng bản gộp từ `main` (hoặc tự ghép 5 tệp `scripts/apps-script/chuan-bi-nap/`: DocNguon, Gom, Khuon, LamSach, Menu).
- **Làm:** dán lại CẢ 5 tệp bản mới nhất. Mỗi lần có PR sửa công cụ gom thì dán lại, không vá từng tệp.
- **Xong khi:** số ký tự mã khớp bản dựng (lần 14/12: 88.094 ký tự sau #1342; so với bản dựng trên đĩa).
- **Hay gặp:** dán thiếu tệp thì menu thiếu mục hoặc hàm không tìm thấy. Mã trong máy chạy không được thêm hàm tạm sau khi dùng xong: gỡ và kiểm lại số ký tự.

## Bước 3. Dựng lại `COT_NGUON` và tab cấu hình
- **Ai:** Agent Migrate.
- **Bắt đầu khi:** Bước 2 xong.
- **Làm:** XOÁ tab `COT_NGUON` cũ rồi chạy «Tạo tab cấu hình» (`taoCauHinh`). Tab đã có không bị ghi đè, nên không xoá thì giữ bản cũ.
- **Xong khi:** cột `dong_du_lieu` có số 3 ở nhóm Hẹn test, Thông tin HS và «3. Đang học»; còn dòng `CO_HOI_MKT | valid`.
- **Hay gặp:** `COT_NGUON` cũ không xoá làm dòng ghi chú dưới tiêu đề bị đọc như dữ liệu (SĐT «Điền đủ» thành lỗi). Mã mới thêm nhóm mới (`SDT_HOC_SINH_DANG_HOC`) thì phải xoá và dựng lại, nếu không nhóm không có trong cấu hình.

## Bước 4. Điền `CAU_HINH_CO_SO` và `QUY_DOI`
- **Ai:** Agent Migrate điền; Chat duyệt các bảng quy đổi; anh Trường chốt phần nghiệp vụ Chat không quyết được.
- **Bắt đầu khi:** Bước 3 xong; Chat đã chốt các mục cần quyết (xem «Cần chốt trước» dưới).
- **Làm (dòng CS4 của `CAU_HINH_CO_SO`):** `bật` = Có; `phase` = 1; `tu_ngay` = 2026-01-01; `quan_ly` = tên đăng nhập quản lý cơ sở (người nhận các cơ hội «*»); `ten_goi` = MỌI cách Sheet cũ ghi cơ sở, cách nhau dấu «;» (so khớp nguyên chuỗi sau bỏ dấu, bỏ cách: ví dụ cột Cơ sở ghi «HMT4-HĐ» thì phải có cả «HMT4;HMT4-HĐ»); các ô `file_cac_lop`, `file_hoc_phi` (đọc tab «3. Đang học»), `file_mkt`, `file_hen_test` trỏ file thật bằng công thức tra tab `CS4_FILE_THAT` (không chép id ra ô khác); `file_nguoi_dung` để trống ở Phase 1 nếu file nhân sự không có tab `CONFIG_USER`.
- **Làm (`QUY_DOI`):** mục `NGUON` (mẫu + «Chuyển ngang» + các nguồn Chat chốt), `NHAN_VIEN` (tên cũ → tên đăng nhập; người không khớp hoặc đã nghỉ → «*»), `CO_HOI` (tình trạng cũ → giai đoạn|nhóm con), `TEST` (trạng thái phiếu test). Xoá mọi dòng của bộ giả để khỏi khớp nhầm.
- **Xong khi:** soát lại từng ô đã sửa và ghi vào biên bản mục «Cấu hình» (ô nào, đổi gì, không chép id).
- **Cần chốt trước (bài học 14/12):** (1) người nhận «*»; (2) có lập tài khoản giáo viên không (Phase 1: không, `gv_cham` để trống kèm cảnh báo); (3) bảng `CO_HOI` (tình trạng chưa rõ thì để trống → CAN_NGUOI_XEM, không đoán); (4) bảng `TEST`; (5) nguồn chưa quy đổi; (6) phiếu thiếu tên con xử lý thế nào.
- **Hay gặp:** `ten_goi` thiếu một cách ghi → không dòng nào của cách đó vào cơ sở; mỗi nhóm chỉ đọc MỘT file nên nhãn cùng loại nằm ở hai file phải có hai nhóm (xem tài liệu khuôn mẫu).

## Bước 5. Soát khuôn
- **Ai:** Agent Migrate (Chrome, tab nhóm riêng).
- **Bắt đầu khi:** Bước 4 xong.
- **Làm:** chạy `soatKhuon`.
- **Xong khi:** mọi dòng «THIẾU (bắt buộc)» = 0. «Thiếu tiêu đề (không bắt buộc)» chấp nhận (ví dụ `mon`, `hinh_thuc`, `cap_de` ở Hẹn test; cột `valid` ở tab MKT không có). Ghi số tab có và không có cột Valid vào biên bản.
- **Hay gặp:** tiêu đề đổi giữa các tháng (có tab thêm cột): soát đủ cả 12 tab. THIẾU bắt buộc ≠ 0 thì sửa cấu hình (không sửa file nguồn); nếu là tiêu đề thật khác khuôn thì báo Code A thêm tên tiêu đề vào khuôn.

## Bước 6. Gom và làm sạch
- **Ai:** Agent Migrate.
- **Bắt đầu khi:** Bước 5 đạt.
- **Làm:** chạy `gomVaLamSach`. KHÔNG bấm «Xuất file nạp» (cần quyền Drive, manifest không cho).
- **Xong khi:** đọc `DOI_SOAT`, `DOI_SOAT_PHASE1`, `TRUY_VET`, `CAN_NGUOI_XEM` bằng công cụ Google Sheets, chỉ lấy số đếm; báo Chat: số cơ hội theo giai đoạn và theo người phụ trách, số phiếu theo trạng thái, `BO_QUA` theo lý do, `CAN_NGUOI_XEM` theo mức và loại.
- **Hay gặp:** có dòng CAN_NGUOI_XEM mức Sửa là bình thường (người vận hành rà sau nạp), nhưng mọi lỗi mà hàm nạp sẽ báo phải có dòng CAN tương ứng; lỗi nạp mà không có CAN là lỗ của công cụ (đã gặp 3 lần: giai đoạn trống, thiếu khối, tình trạng phiếu trống), báo Code A.

## Bước 7. Đối soát lớp 1 (gốc ↔ gom)
- **Ai:** Agent Migrate.
- **Bắt đầu khi:** Bước 6 xong.
- **Làm:** với mỗi tab nguồn đã đọc, số dòng `TRUY_VET` của tab = số dòng có dữ liệu của tab đó; đếm độc lập vài tab bằng công cụ Sheets (14/12: 4 tab). Tab ngoài mẫu (Báo cáo, Chi tiết, Ebook, tháng 2025…) phải KHÔNG có dòng.
- **Xong khi:** không có dòng «tổng kiểm lệch» và số đếm độc lập khớp.
- **Hay gặp:** tab 2025 của Hẹn test có thể nhiều hơn cách đếm tay đúng 1 dòng (dòng tiêu đề phụ); không mất dòng thì ghi lại và bỏ qua. Công thức lớp 2: `05_COHOI` = `XUAT_CO_HOI` + `so_co_hoi_dai_dien_la_dong_hen_test` = số SĐT khác nhau (cơ hội chỉ có dòng Hẹn test mới nhất ghi `XUAT_PHIEU_TEST`, nên đếm riêng `XUAT_CO_HOI` thấp hơn là ĐÚNG).

## Bước 8. Dọn dữ liệu cơ sở trên staging (xem trước rồi chạy thật)
- **Ai:** Agent Migrate chạy workflow; Chat duyệt số; anh Trường biết trước.
- **Bắt đầu khi:** Bước 7 đạt; migration phạm vi dọn đã gộp đủ (ngày 14/12 phải thêm `stored_file` vào phạm vi, xem tài liệu khuôn mẫu).
- **Làm:** workflow `.github/workflows/don-du-lieu-co-so.yml`, chỉ dùng secret staging (hàm DB tự chặn nếu không phải staging).
  1. `co_so` = CS4, `che_do` = `xem_truoc`: đếm theo bảng, chạy thử xoá rồi huỷ, in mã xác nhận dạng `DON-CS4-yyyymmdd` (hiệu lực 30 phút). Dán số theo bảng cho Chat.
  2. Chat duyệt số, chỉ khi duyệt mới `che_do` = `chay_that`, `ma_xac_nhan` = mã vừa in.
- **Xong khi:** biên bản JSON của lượt chạy (artifact; chỉ có mã bảng và số). Phạm vi xoá: dữ liệu nghiệp vụ có branch CS4; GIỮ danh mục, tham số, tài khoản (kể cả tài khoản tập của CS4), vai trò, ma trận quyền, cơ sở, phòng, gói, bảng giá, nhật ký, dữ liệu cơ sở khác.
- **Dừng và hỏi Chat khi:** bảng có `branch_id` chưa phân loại; số đụng cơ sở khác; tổng lớn bất thường so với dữ liệu CS4 đang có; xoá thử hỏng ở khoá ngoại.
- **Hay gặp:** (a) xoá thử hỏng ở khoá ngoại (14/12: 2 tệp bài test trong `stored_file` trỏ vào phiếu test): không sửa tay DB, báo Chat để Code viết migration mở rộng phạm vi dọn, rồi chạy xem trước LẠI (số đổi, mã xác nhận mới thì dùng mã mới). (b) Workflow dùng chung nhóm «staging» với Deploy staging: lượt dọn có thể bị huỷ khi đang chờ nếu có deploy mới xếp sau; chờ deploy xong rồi chạy lại.
- **Số tham chiếu 14/12 (xem trước, lần 1):** 2.562 dòng / 44 bảng, bảng chưa phân loại 0.

## Bước 9. Tạo file nạp
- **Ai:** Agent Migrate (Chrome); Chat duyệt trước khi tải .xlsx.
- **Bắt đầu khi:** gom LẦN CUỐI xong với mã `main` mới nhất (sau mọi PR sửa công cụ).
- **Làm:** tạo bảng tính MỚI chỉ chứa các tab nạp (`00_NGUOIDUNG`, `05_COHOI`, `06_PHIEUTEST`, các tab nạp trống theo khuôn, `DOI_SOAT`). Không chép `CONFIG_USER`, `CS4_FILE_THAT`, `QUY_DOI`, `TRUY_VET`, `CAN_NGUOI_XEM` (có tên và id file thật). Tải .xlsx; báo tên tệp, cỡ, nguồn cho Chat trước khi tải.
- **Xong khi:** soát lại không tab nào có id file thật, không cột CCCD, số tài khoản, BHXH.
- **Hay gặp:** `xuatFileNap` không dùng được (cần quyền Drive); đó là lý do phải tạo bảng tính mới.

## Bước 10. Nạp cả bộ
- **Ai:** Agent Migrate nạp bằng tài khoản Admin thử staging; Chat ra lệnh.
- **Bắt đầu khi (đủ cả bốn):** (a) PR sửa công cụ gom gộp; (b) migration phạm vi dọn gộp; (c) DỌN chạy thật xong; (d) lệnh nạp của Chat.
- **Làm:** (1) bật `opp_l8_external_order_enabled` cho CS4 ngay trước nạp (ghi giờ, người); (2) màn «Nhập dữ liệu» › «Nạp cả bộ» (hoặc đường nạp đội đã chạy thử: `A-CHAY-THU-NAP-DO-09-12.md`); (3) tab Người dùng nạp qua Edge Function (cần Admin đã xác thực hai bước; Admin thử đã gỡ 2FA trên staging theo QUYET-DINH-ANH.md).
- **Xong khi:** lần nạp ở trạng thái XONG; đọc `import_run_report`: số dòng hợp lệ, trùng, lỗi, hoãn theo tab.
- **Hay gặp:** nạp dở thì tiếp tục bằng ĐÚNG file đó (cùng tên, cùng số dòng): không trùng, không sót; file khác tên hoặc khác số dòng mở lần nạp mới. Nếu không bật `opp_l8_external_order_enabled`, mọi cơ hội L8D lỗi `HMT_NAP_L8D_TAT`. Lỗi mà công cụ gom đã ghi CAN (khối, tình trạng phiếu, giai đoạn) là đã báo trước; đối chiếu số lỗi với số dòng CAN. Lần đầu tab Người dùng qua Edge Function thật: theo dõi kỹ, báo ngay nếu lỗi.

## Bước 11. Đối soát lớp 2 và 3
- **Ai:** Agent Migrate; mẫu lớp 3 do muối ngẫu nhiên mỗi lần, không lưu.
- **Bắt đầu khi:** Bước 10 xong.
- **Làm:** (lớp 2, gom ↔ staging) số đếm `DOI_SOAT` so với `import_run_report` (`app.import_reconcile`); (lớp 3, staging ↔ gốc) `app.import_export_check` cho `CO_HOI` và `PHIEU_TEST` cùng một muối, rồi `scripts/doi-soat/ba-lop-cli.ts` (xem mục 5 của `nap-cs4-kiem-truoc-va-doi-soat.md`; muối đặt qua biến môi trường).
- **Xong khi:** thoát 0 (đạt); thoát 1 thì xem `BANG_LECH.csv`, ghi mã dòng lệch, không sửa nguồn.
- **Sau đối soát:** TẮT lại `opp_l8_external_order_enabled`, ghi giờ tắt vào biên bản.
- **Hay gặp:** Phase 1 không có học sinh, tiền, giờ: lớp 2 về tiền, giờ «không áp dụng»; lớp 3 mẫu học sinh làm từ phase có học sinh.

## Bước 12. Biên bản
- **Ai:** Agent Migrate; anh Trường chỉ xem biên bản.
- **Làm:** theo mẫu `docs/van-hanh/mau/A-1314-BIEN-BAN.md`: cấu hình đã sửa (ô nào), soát khuôn, số gom theo từng lần, đối soát từng lớp, `BO_QUA` theo lý do, `CAN_NGUOI_XEM` theo loại, quyết định của Chat (ví dụ vì sao L7 đông), giờ bật/tắt tham số, kết luận ĐẠT/LỆCH.
- **Xong khi:** biên bản chỉ có số đếm và mã dòng, không tên, SĐT, id file.

## Số liệu tham chiếu lần chạy 14/12 (CS4 Phase 1, staging; chỉ số đếm)
| Mục | Số |
|---|---|
| Dòng TRUY_VET CS4 / cơ sở khác (ONLINE, trống) | 1.237 / 3.041 |
| Cơ hội gom (= số SĐT khác nhau) | 607 |
| Phiếu test (sau tra chéo tên con) | 213 (trước tra chéo: 316) |
| XUAT_CO_HOI / cơ hội đại diện là dòng Hẹn test | 309 / 298 |
| BO_QUA | 413 (trước 01/01/2026: 244; đã là học sinh: 115; không SĐT hợp lệ: 46; thiếu tên con ở cả hai file: 8) |
| CAN_NGUOI_XEM (lần cuối) | Sửa 77, Lưu ý 365 |
| Người dùng nạp | 3 |
| Xem trước dọn (lần 1) | 2.562 dòng / 44 bảng |

Số trên là minh hoạ cho lần sau so sánh bậc độ lớn, không chép vào code hay kiểm thử.
