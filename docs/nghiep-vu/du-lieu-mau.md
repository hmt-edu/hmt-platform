# Dữ liệu mẫu staging (đợt 1, migration 648)

Chỉ môi trường thử nghiệm. Nút «Dữ liệu mẫu của tôi» ở menu tài khoản (mọi cổng) mở trang tạo, xem, xoá bộ.

## Khoá
- Bảng `app.deployment_env` (không ai ghi qua giao diện): dòng `STAGING` do seed riêng của staging đặt. **Không có dòng = coi là chạy thật = từ chối** (`HMT_DEMO_TAT`).
- Tham số `demo_data_enabled` (mặc định tắt), `demo_data_max_per_user` (3), `demo_data_max_per_branch` (10).
- **Việc còn lại cho anh Trường/Chat:** đặt dòng STAGING và bật công tắc trên `hmt-staging` (chạy một lần bằng quy trình duyệt trên GitHub), tuyệt đối không ở `hmt-prod`.

## Hàm
| Hàm | Ai gọi | Việc |
|---|---|---|
| `app.demo_data_available()` | đăng nhập | nút có hiện không (staging và công tắc bật) |
| `app.create_demo_data_set()` | đăng nhập | tạo bộ cho cơ sở trong token; kiểm khoá và hạn mức. Đợt 1 chưa đổ chuỗi dữ liệu |
| `app.delete_demo_data_set(id)` | chủ bộ hoặc Admin | đổi trạng thái `DA_XOA`; từ migration 833 còn gỡ người dạy, trợ giảng khỏi buổi và khung giờ mẫu của bộ (`app.demo_detach_set_staff`) nên buổi mẫu hết khỏi Lịch dạy, Trang chủ giáo viên (không xoá cứng, không đổi trạng thái buổi) |
| `app.list_demo_data_sets(limit, offset)` | đăng nhập | bộ của mình; Admin thấy mọi bộ |

Lỗi: `HMT_DEMO_TAT`, `HMT_DEMO_QUA_HAN_MUC_NGUOI`, `HMT_DEMO_QUA_HAN_MUC_CO_SO`, `HMT_DEMO_KHONG_DU_QUYEN`, `HMT_DEMO_KHONG_THAY_BO`, `HMT_DEMO_DA_XOA`.

## Cờ `is_demo`
Thêm trên lead, opportunity, sales_order, student, class, class_session, ticket (chỉ mục từng phần `where is_demo`) để bộ lọc báo cáo «Ẩn dữ liệu mẫu» (đợt 2) rẻ.

## Đợt 2 (đã làm: 655, 656, 657)
Chuỗi dữ liệu cố định, dừng ở trạng thái chờ duyệt; SĐT dải 0999 000 001–999, email `@example.invalid`, loại khỏi mọi gửi tin thật.

### Đợt 2, mảnh lead và cơ hội (migration 655)
- `app.demo_tag(bộ, loại, id)`: đặt `is_demo` và ghi `demo_data_item`; chỉ gọi từ hàm mẫu.
- `app.demo_make_leads(bộ, cơ sở)`: 10 lead [MẪU] (giai đoạn C1 đến C4, nguồn lấy từ danh mục đang dùng) và 4 cơ hội [MẪU] (L1, L1, L2A, L4A) của cơ sở người tạo bộ; SĐT 0999 000 001-999 từ bộ đếm `DEMO_PHONE` (không tái dùng; hết dải báo `HMT_DEMO_HET_SO_DIEN_THOAI`). Chèn trực tiếp, không cần quyền tạo lead; mã cấp bằng `issue_crm_code`.
- `app.create_demo_data_set` thêm một dòng gọi `demo_make_leads`.

### Đợt 2, mảnh báo giá, đơn hàng, phiếu thu (migration 656, CAO: đụng `app.assert_can` và tiền)
- `app.demo_make_sales(bộ, cơ sở)`: từ các cơ hội mẫu, gọi **hàm thật** `save_quotation`, `send_quotation`, `create_order_from_quotation`, `order_approve_core`, `create_receipt` để mã, giá, luật giống bản thật. Bộ đủ 4 cơ hội cho: **6 báo giá** (5 Đã gửi, 1 Nháp), **4 đơn** (2 đã duyệt, 2 Nháp), **2 phiếu thu Nháp** (một đủ, một thiếu một phần). Phiếu thu không duyệt nên không sinh khoản tiền vào và không vào đối chiếu thật. Gói bán, điều khoản, hình thức thanh toán lấy từ cấu hình đang dùng (không viết cứng mã).
- Hồ sơ học sinh do duyệt đơn mẫu tạo ra được gắn vào bộ (loại `STUDENT`). `app.demo_tag` thêm hai loại `QUOTATION`, `RECEIPT`; thêm cờ `is_demo` cho báo giá và phiếu thu.
- `app.demo_data_is_allowed()`: khoá dữ liệu mẫu dạng đúng/sai; `assert_demo_data_allowed` dùng lại hàm này.
- **Bốn ràng buộc an toàn** (Chat chốt 24/11): (1) cờ giao dịch `hmt.demo_sales` chỉ do `demo_make_sales` đặt và xoá ngay sau khi xong (kể cả khi lỗi); (2) `app.assert_can` chỉ bỏ qua kiểm quyền khi cờ bật **và** `demo_data_is_allowed()` đúng (STAGING + công tắc bật), mọi trường hợp khác giữ nguyên; (3) pgTAP 656 kiểm: thiếu STAGING hoặc công tắc tắt thì cờ bật vẫn bị chặn, người không quyền gọi thẳng hàm vẫn bị chặn, Kế toán/Giáo viên/Trợ giảng tạo được bộ, hết giao dịch cờ không còn; (4) cơ hội nâng lên L8 bằng cập nhật trực tiếp, chỉ cơ hội `is_demo` của bộ.

### Đợt 2, mảnh phụ huynh, học sinh, lớp, ghi danh, ticket (migration 657, CAO: dùng lại nhánh bỏ qua kiểm quyền của 656)
- `app.demo_make_education(bộ, cơ sở)` đặt cờ giao dịch `hmt.demo_sales` (cùng nhánh bỏ qua kiểm quyền của `assert_can` ở 656, không thêm nhánh mới), gọi các hàm con theo thứ tự, xoá cờ kể cả khi lỗi. Kế toán, Giáo viên, Trợ giảng cũng tạo được bộ.
- `demo_make_parents`: 4 phụ huynh [MẪU] (SĐT dải 0999 000 xxx). `demo_make_students`: 6 học sinh (hai cặp anh chị em), khối cao nhất dưới «Khối bắt đầu tách Đại/Hình».
- `demo_make_classes`: 2 lớp qua `create_class` (Toán, Tiếng Anh; khai giảng sau hôm nay một tuần). Lớp Toán đi hết Đã trình, Đã xác nhận, Đã duyệt bằng `transition_class` **thật** nên buổi sinh đúng R-LOP-03 (8 buổi, đều `is_demo`); lớp Tiếng Anh dừng ở Đã trình. Chưa tạo lớp online/OMO.
- `demo_make_enrollments`: 3 em ghi danh vào lớp Toán, xếp lớp bằng `assign_enrollment_class` thật; giờ mẫu (20 giờ) ở sổ giờ có cờ `is_demo` (CAP_MUA). Không đơn, không phiếu thu, không trừ giờ thật.
- `demo_make_tickets`: 3 ticket (Đề nghị, Khiếu nại, Đề nghị gắn lớp) và 1 phiếu «Cập nhật hồ sơ» đã trình (Chờ duyệt, không tự duyệt). Ticket chèn trực tiếp vì `create_ticket` chặn Giáo viên, Trợ giảng tạo Đề nghị. **Aftersale tắt ở cơ sở thì bỏ qua phần ticket** (không lỗi, không tự bật công tắc) và ghi câu «Đã bỏ qua phần ticket vì Aftersale đang tắt ở cơ sở này.» vào cột `demo_data_set.notice`; `list_demo_data_sets` trả thêm cột `notice`.
- `app.demo_tag` thêm PARENT, ENROLLMENT, HOUR_LEDGER; thêm cờ `is_demo` cho parent, enrollment, hour_ledger. Học sinh do duyệt đơn (656) cũng nằm trong bộ, nên mảnh học sinh chỉ kiểm chủ bộ, không kiểm «chưa đổ STUDENT».


### Đợt 2, mảnh buổi học (migration 660; số 658 đã bị #679 dùng, 659 giữ cho #680)
- `app.demo_make_sessions(bộ, cơ sở)`: điểm danh, nội dung, bài tập, nhận xét, buổi Hoàn thành gửi phụ huynh cho lớp Toán mẫu (không trừ giờ thật).
- Trigger `class_session_inherit_demo` (E-23-34): buổi sinh muộn của lớp mẫu (duyệt lớp sau, phân lớp, bù, bổ trợ) tự mang `is_demo` và ghi `demo_data_item` vào đúng bộ, nên xoá bộ ẩn được cả các buổi này.

### Sổ giờ của ghi danh mẫu (migration 661, E-23-36, CAO: sổ giờ)
- Lỗi: buổi mẫu tự Hoàn thành (cron) làm `deduct_session_hours` chèn dòng `TRU_BUOI` với `is_demo = false`, không vào `demo_data_item`: lọt báo cáo giờ và xoá bộ không gỡ được.
- Sửa: trigger `hour_ledger_inherit_demo` (trước khi chèn): ghi danh là ghi danh mẫu thì dòng sổ giờ mang `is_demo` và vào `demo_data_item` đúng bộ. Không đổi luật trừ giờ. Ghi danh thật không bị đụng.
- Dọn một lần trong migration: dòng sổ giờ đã lọt của ghi danh mẫu được gắn cờ và ghi vào bộ (tắt trigger chỉ-thêm của sổ giờ trong migration này, chỉ đổi cột `is_demo`).

### Đợt 2, phần P1 chờ xử lý (migration 666, E-23-39 phần 2, E-23-43, CAO: dữ liệu đào tạo và tiền, chỉ staging)
- `app.demo_make_p1(bộ, cơ sở)` đổ thêm vào mỗi bộ, mỗi mục một khối riêng (mục nào lỗi thì bỏ qua, ghi `demo_data_set.notice`, các mục khác vẫn làm): `demo_make_student_test` (phiếu kiểm tra đầu vào Nháp cho cơ hội L8, hàm thật `create_student_test`), `demo_submit_receipt` (gửi phiếu thu thiếu một phần, hàm thật `submit_receipt`; bị bỏ qua nếu quản lý trực tiếp của người bấm thiếu quyền Duyệt phiếu thu), `demo_make_waiting_enrollments` (2 ghi danh Chờ xếp lớp, không lớp), `demo_make_hold_and_refund` (bảo lưu Chờ duyệt bằng `create_enrollment_hold` + `submit_enrollment_hold`; hoàn phí Chờ quản lý chèn trực tiếp, số liệu minh hoạ vì `compute_refund` đòi tiền đã phân bổ từ phiếu thu được Kế toán duyệt), `demo_make_pending_review` (1 nhận xét buổi Hoàn thành chưa gửi phụ huynh).
- Thêm cờ `is_demo` cho `student_test`, `enrollment_hold`, `refund_request`; `app.demo_tag` thêm STUDENT_TEST, ENROLLMENT_HOLD, REFUND_REQUEST.
- Hạn mức mặc định nâng từ 3 lên 6 bộ mỗi người, từ 10 lên 30 bộ mỗi cơ sở (tham số `demo_data_max_per_user`, `demo_data_max_per_branch`, vẫn đổi được ở màn Cài đặt).
- Chưa làm: yêu cầu Dừng học chờ duyệt (cần ticket Dừng học và ghi danh có đơn).

### Buổi dạy hôm nay cho giáo viên (migration 668, E-23-44, CAO: dữ liệu đào tạo, chỉ staging)
- Trước 668 lớp mẫu không có giáo viên: Lịch dạy (GV-02) trống với tài khoản giáo viên tập. `app.demo_make_teaching_today(bộ, cơ sở)` chọn giáo viên đang dùng của cơ sở (người bấm nếu là giáo viên, không thì giáo viên đầu theo tên đăng nhập), gán cho các buổi chưa dạy của lớp Toán mẫu và dời buổi kế tiếp (Nháp) về hôm nay. Không có giáo viên thì bỏ qua và ghi ghi chú của bộ.
- `app.demo_make_p1` thêm một khối gọi hàm này (thân còn lại giữ như 666). Chỉ bộ tạo SAU 668 có buổi hôm nay; bộ cũ cần xoá và tạo lại.
- Nhận xét chờ gửi (CS-16) đã có từ 666: 1 dòng chờ gửi mỗi bộ.

## Dữ liệu cổng Giáo viên trên staging (E-27-16, `supabase/seed-staging-gv.sql`)
Không phải migration, không phải «bộ dữ liệu mẫu»: chỉ `deploy-staging.yml` chạy (file tự kiểm dòng `STAGING` trong `app.deployment_env`), bản chạy thật không có.
- Giáo viên tập `gvtap1.cs5`: 2 lớp CS5 (Toán có trợ giảng `tg.cs5`, Tiếng Anh), mỗi lớp 4 em giả, buổi mỗi ngày từ hôm qua, 30 buổi.
- Buổi hôm qua Hoàn thành (điểm danh, nhận xét, nội dung bằng hàm nghiệp vụ, có trừ giờ giả); hôm nay Chốt lịch, chưa điểm danh; ngày sau Nháp.
- Mỗi lần deploy: còn buổi từ ngày mai trở đi thì bỏ qua; hết thì tạo bộ mới. «Hôm qua đã Hoàn thành» chỉ đúng ngày tạo; các ngày sau, buổi chưa dạy nằm ở «Cần làm».
- Không xoá được bằng màn «Dữ liệu mẫu của tôi». Cần `SEED_PRACTICE_PASSWORD` (có tài khoản tập); thiếu thì bỏ qua.
- Chạy local: `npm run db:seed-staging-gv` (sau `db:seed-users` có `SEED_PRACTICE=1` và dòng `STAGING`).

## Dữ liệu demo các màn mới trên staging (B-30-09, B-30-13, `supabase/seed-staging-demo-gv.sql`)
Như mục trên: không phải migration, chỉ `deploy-staging.yml` chạy (bước sau `seed-staging-gv.sql`, lỗi chỉ cảnh báo), file tự kiểm dòng `STAGING`; bản chạy thật không có. Mỗi cơ sở một bộ theo bảng `cfg` đầu file (thêm cơ sở = thêm một dòng):

Bộ CS4 chuyển sang CS2 (14/12) rồi **bỏ hẳn từ 23/12/2026**: CS1, CS2, CS4, CS5 trên staging dành cho tập nạp dữ liệu thật, bộ giả chỉ còn ở CS9; `seed-staging.sql` cũng thôi nạp CS1. Lý do cũ: CS4 Hà Đông dành cho thử nạp dữ liệu thật, không để dữ liệu giả mọc lại sau mỗi lượt deploy; dữ liệu giả cũ đã có ở CS4 không bị file này xoá (dọn bằng workflow dọn cơ sở).

| Cơ sở | Giáo viên | Dạy thay | Trợ giảng | Quản lý (CRM) | CSKH | Lớp A |
| --- | --- | --- | --- | --- | --- | --- |
| ~~CS2 Đỗ Quang~~ (14/12 đến 23/12/2026; bỏ, xem dưới) | `gvtap1.cs2` | `gvtap3.cs2` | không | `ql.cs2` | `cskh1.cs2` | Toán K09 NC, 30 buổi; hôm nay «Buổi 20/30» |
| CS5 Mỹ Đình | `gvtap2.cs5` | `gvtap3.cs5` | `tg.cs5` | `truongcs.cs5` | `cskh.cs5` | Toán K08 CB, 40 buổi; 22 buổi đã qua |

- Lớp A (16:00–17:30 hằng ngày, 6 em giả): mọi buổi đã qua trừ 2 buổi gần nhất Hoàn thành đủ bước bằng hàm nghiệp vụ (điểm danh có vắng, đi muộn; 9 tiêu chí; nội dung, BTVN; chấm BTVN buổi trước có Không làm, Làm chưa xong, một bài Nộp sau để nhãn «BTVN treo»); buổi thứ 10 là buổi Kiểm tra có điểm; các buổi Hoàn thành trừ 2 buổi sau cùng đã xuất báo cáo lớp; buổi 7, 15 Trễ hạn, còn lại Đúng hạn. Hai buổi gần nhất để dở: «Quá hạn», «Lệch điểm danh», «Chưa điểm danh». Một em vắng hai buổi liên tiếp, một em điểm nhận xét giảm. Số buổi đã qua đếm lùi bỏ ngày nghỉ lễ.
- Lớp B (Tiếng Anh K07, 6 khung mỗi ngày 08:00–20:50, 7 ngày từ ngày tạo, 3 em): lúc demo thường có buổi «Đang diễn ra» (trừ 12:50–13:30, 15:00–16:00 là giờ lớp A, 20:50 trở đi); khung 13:30 hôm nay và 08:00 ngày mai do giáo viên dạy thay của bộ dạy.
- 7 ticket giáo viên (lớp A) đủ 7 trạng thái; ticket «An toàn, sức khoẻ» mức Khẩn ở Đang xử lý.
- Ngoại lệ không đi bằng hàm (chú thích trong file): đặt buổi thứ 10 là Kiểm tra (buổi quá khứ không có hàm), và dời các mốc giờ (lúc chốt, dấu Đúng/Trễ hạn, giờ xong từng việc, lúc xuất báo cáo lớp) về quanh buổi vì hàm thật ghi giờ lúc nạp.
- MỘT bộ mỗi cơ sở (`legacy_ref` `SEED-DEMO-yyMMdd-CS2-A/B`, yyMMdd = ngày tạo bộ): cơ sở đã có bộ (bất kỳ ngày nào) hoặc thiếu tài khoản thì bỏ qua cơ sở đó, nên deploy lặp không chồng thêm lớp trùng giờ giáo viên (RS-30-40); bộ không đổi ngày theo lượt deploy, làm mới bộ cần việc riêng; một cơ sở lỗi không kéo cơ sở khác (có lỗi thì bước deploy cảnh báo). Bộ cũ giữ nguyên (không xoá cứng).

## 12 kịch bản dữ liệu giả cho gv.cs9 (thẻ C-1412-SEED, `supabase/seed-staging-gv-kich-ban.sql`, 14/12/2026)
Để Ra soát và anh Trường soi từng màn cổng Giáo viên theo artifact. Không phải migration; chạy sau `seed-staging-demo-gv.sql` ở `deploy-staging.yml` (lỗi chỉ cảnh báo) và ở máy bằng `npm run db:seed-gv-kich-ban` (sau `db:reset`, `db:seed-users`); file tự bỏ qua khi DB mang khoá môi trường khác STAGING. Chỉ CS9 (cơ sở thử nghiệm, 16.3), giáo viên `gv.cs9`; tên, SĐT giả (dải 0995 5xxxxx); mã phụ huynh, học sinh, ghi danh `PHKB9…`, `HSKB9…`, `GDKB9…` (bộ cũ ở CS5 giữ `PHKBA1…`). Không đặt trong `seed.sql` vì `seed.sql` chạy trước khi có tài khoản giả.
- Hai lớp hành vi: **tạo bộ** một lần (lớp `SEED-KB-CS9-A/B/C`; đã có thì bỏ qua), và **làm mới đồng hồ** mỗi lần chạy: dời giờ các buổi của lớp A về quanh hiện tại (đọc `teacher_attendance_remind_minutes`, `teacher_attendance_due_minutes`) vì «Đến giờ lên lớp», «Sắp hết hạn» chỉ kéo dài vài phút; muốn soi S03, S03a thì chạy lại file rồi vào màn ngay. Làm mới cũng xoá tích điểm danh các buổi 1, 2, 4. Việc dời giờ tắt tạm chốt chặn trùng giờ giáo viên (bật lại ngay), vì ba buổi cách nhau vài phút của một giáo viên chồng giờ nhau.
- Lớp A (3 em, 4 buổi): buổi 1 = S03 (Đến giờ, chưa điểm danh); buổi 2 = S03a (Sắp hết hạn); buổi 3 = S04 (đang diễn ra, điểm danh đủ); buổi 4 = S03c (chưa đến giờ, sau khoảng hai giờ, Đã chốt) với một em phụ huynh báo xin nghỉ ốm (vận hành ghi «Vắng có phép», lý do «Xin nghỉ học», ghi chú «Phụ huynh báo em ốm…»).
- Lớp B (3 em, 7 buổi đã qua, từ đầu tháng hoặc 7 ngày trước): buổi 1, 2, 3, 5 Hoàn thành đủ (9 tiêu chí, nội dung chọn Giao BTVN); buổi 3 chấm BTVN của buổi 2 với một em «Đã làm» có điểm, một em «Không làm» (không phải điểm 0, R-GV-12), một em «Làm chưa xong» (S09); buổi 4 là Kiểm tra chấm đủ (GV-07X, đủ điều kiện thì tự Hoàn thành); buổi 6 mới điểm danh 2/3 em (S05 chặn); buổi 7 (hôm qua) nhận xét đủ 3/3 em, chưa ghi nội dung (S07, GV-07X Xuất mở được); các buổi Hoàn thành cùng tháng cho GV16 có giờ dạy.
- Tình trạng lớp THẬT cho chip lọc GV10b (Chat chốt 14/12: mô hình không có «Tạm nghỉ», luật thắng artifact): lớp C «Đã kết thúc» (Đã đóng), lớp D «Chưa khai giảng» (Đã duyệt, khai giảng sau hai tuần), lớp A cũng Chưa khai giảng, lớp B Đang học. Một yêu cầu hỗ trợ «Đã xử lý» của gv.cs9 có lời trả lời của CSKH (loại GIAO_VIEN, GV14c).
- GV-15: một phiếu test đầu vào «[KỊCH BẢN] Test đầu vào GV-15» ở «Chờ giáo viên chấm», giao gv.cs9 (sale.cs9 tạo lead giả, cơ hội L5, phiếu, bắt đầu và nộp) để có lối vào từ Trang chủ.
- Giáo viên chưa phân lớp (GV10b): cuối lượt chạy in số giáo viên CS9 chưa có khung giờ, buổi nào; muốn có tài khoản riêng thì cần thêm vào `scripts/seed-users.ts` (chưa làm).
- Rubric 9 tiêu chí: bộ CHUNG (mig 810) đã đang dùng, mọi buổi mở nhận xét sau 08/12 có 9 tiêu chí; các buổi gv.cs5 cũ ở `seed-staging.sql` còn 5 vì giữ tiêu chí đã chụp lúc mở.

## Dữ liệu mẫu cho cổng Giáo viên (migration 834, 13/12/2026)

`app.demo_make_teacher_portal(bộ, cơ sở)` (nội bộ, gọi từ `app.create_demo_data_set`, lỗi ở mảnh này chỉ ghi vào `notice` của bộ) dùng lại ba buổi chưa dạy của lớp mẫu (đã có cờ mẫu và `demo_data_item`, nên «Xoá bộ» gỡ được, xem mig 833) và thêm thông báo cho người tạo bộ:

- Chỉ chạy khi người tạo bộ là Giáo viên hoặc Trợ giảng (bộ của vai khác giữ nguyên như mig 660, 668).
- (a) **Đang trong giờ điểm danh** (S03 «Đến giờ»): buổi hôm nay, bắt đầu trước lúc tạo bộ nửa mốc `teacher_attendance_remind_minutes`, Đã chốt, chưa điểm danh em nào.
- (b) **Gần hạn hoàn tất** (S03a «Sắp quá hạn»): đã kết thúc từ nửa `teacher_session_complete_hours` (tối thiểu 1 giờ), Đã chốt, đã điểm danh, chưa nội dung, nhận xét, BTVN.
- (c) **Buổi kiểm tra chờ chấm** (S08): hai ngày trước, loại Kiểm tra, Đã chốt, 3 em mẫu có mặt, có cấu hình kiểm tra (điểm tối đa theo `exam_default_max_score`), chưa chấm.
- (d) **Thông báo** [MẪU] cho người tạo bộ (GV19): 4 thông báo (2 Nhắc hoàn tất buổi, 2 Được nhắc tên), một cái đã đọc. Thông báo không có cờ mẫu nên «Xoá bộ» không gỡ chúng (chỉ tiêu đề [MẪU]).

Không viết cứng phút, giờ: mọi mốc đọc từ tham số cài đặt theo cơ sở. Số buổi được đánh lại theo thứ tự ngày giờ. Bản chạy thật không có dòng STAGING nên mọi hàm bị chặn (`HMT_DEMO_TAT`). Kiểm thử: `supabase/tests/database/834_du_lieu_mau_cong_giao_vien.test.sql`.
## Dọn dữ liệu một cơ sở trên staging (mig 852, 853; Chat duyệt 14/12/2026)
Dùng trước khi nạp dữ liệu thật của một cơ sở (ví dụ CS4) lên staging: xoá dữ liệu nghiệp vụ của cơ sở đó, giữ danh mục, tham số, tài khoản, vai trò, ma trận quyền, cơ sở, gói, bảng giá, `audit_log` và dữ liệu cơ sở khác. **Xoá cứng có chủ đích, chỉ staging.**
- Phân loại bảng: `app.purge_scope` (XOA/GIU, pha 0 cho ghi chú và thông báo). Bảng mới có cột `branch_id` mà chưa phân loại được liệt kê ở bước xem trước (`unclassified`): PR thêm bảng nghiệp vụ mới cần thêm dòng XOA hoặc GIU vào `purge_scope` bằng migration. Từ mig 877 `app.stored_file` (tệp bài test, bài nộp, đính kèm) là XOA theo `branch_id`: xem trước đếm cả bảng này và chạy thật xoá tệp của cơ sở đang dọn (sổ tệp thôi; tệp thật trên kho lưu trữ không xoá từ DB, staging chỉ có tệp giả).
- Khoá môi trường: `app.deployment_env` phải có dòng STAGING; không có dòng = bản chính = `HMT_DON_DU_LIEU_CHI_STAGING`. Hàm KHÔNG cấp cho giao diện/API (chỉ chuỗi kết nối DB staging trong workflow).
- Hàm: `app.purge_branch_preview(mã cơ sở, người yêu cầu)` đếm từng bảng, chạy thử xoá trong giao dịch con rồi huỷ (bắt lỗi khoá ngoại), trả `confirm_code`; `app.purge_branch_run(mã cơ sở, mã xác nhận, người yêu cầu)` xoá thật một giao dịch, cần mã `DON-<mã cơ sở>-<yyyymmdd>` và lần xem trước đạt trong 30 phút. Biên bản: `app.purge_log` (chỉ thêm).
- Workflow chạy tay: `.github/workflows/don-du-lieu-co-so.yml` (`gh workflow run don-du-lieu-co-so.yml -f co_so=CS4 -f che_do=xem_truoc`, rồi `-f che_do=chay_that -f ma_xac_nhan=...`); biên bản JSON là artifact của lượt chạy.
- **Mig 962 (22/12/2026, Q-141): nhiều cơ sở một lượt.** `app.purge_branches_preview(danh sách mã, người yêu cầu)` và `app.purge_branches_run(danh sách mã, mã xác nhận, người yêu cầu)`: danh sách «CS1,CS2,CS4,CS5» (bỏ khoảng trắng, bỏ trùng, sắp theo mã), một giao dịch, mã `DON-CS1-CS2-CS4-CS5-<yyyymmdd>`. Dòng trỏ chéo giữa các cơ sở trong danh sách xoá cùng; dòng của cơ sở ngoài danh sách trỏ vào thì vẫn chặn (`blocker`). Lần xem trước phải là của đúng danh sách đó. Cơ sở trong `app.purge_protected_branch` (CS9) bị từ chối: `HMT_DON_DU_LIEU_CO_SO_CAM`. Workflow nay luôn gọi hai hàm này (một cơ sở = danh sách một mã). Biên bản ghi `branch_ids`; `branch_id` chỉ ghi khi danh sách có một cơ sở. Hàm một cơ sở cũ giữ chữ ký, gọi bản danh sách (`app.purge_pred_set`, `purge_counts_set`, `purge_delete_all_set`, `purge_blocker_set`).
- **Mig 1085 (24/12/2026, Chat 10:22): giữ hồ sơ em học ở cơ sở khác.** Học sinh thuộc danh sách đang dọn mà còn ghi danh ở cơ sở NGOÀI danh sách thì giữ hồ sơ học sinh đó và phụ huynh của em (`student.parent_id`, và `enrollment.parent_id` của ghi danh ngoài danh sách). Mọi dòng khác của cơ sở (ghi danh, đơn, lớp, cơ hội, ghi chú) vẫn xoá; dòng của cơ sở ngoài danh sách không đụng. Xem trước và biên bản chạy thật có thêm `kept_students`, `kept_parents` để đối trước khi chạy. Hàm mới: `app.purge_kept_student_sql`, `app.purge_kept_parent_sql`, `app.purge_kept_counts` (nội bộ). Học sinh ngoài danh sách trỏ thẳng tới phụ huynh trong danh sách (không qua ghi danh) thì vẫn chặn như cũ.
- **Mig 1113 (25/12/2026, Chat 17:29): dọn cả thông báo chuông không có entity_type.** Thông báo mig 1106 tạo cho ticket, hoàn phí, dừng học, bảo lưu, chuyển lớp, yêu cầu buổi, phiếu nghiệp vụ chỉ ghi `ref_kind` + `entity_id`. Nay dọn đi theo bản ghi đó: bản ghi thuộc cơ sở đang dọn thì xoá thông báo, cơ sở khác thì giữ; `ref_kind` lạ không xoá theo nhánh này. Thông báo có `entity_type` và thông báo gắn ghi chú giữ luật cũ. Hàm mới: `app.purge_notification_ref_pred` (nội bộ, gọi từ `app.purge_pred_set`).

## Dữ liệu mẫu cho giáo viên khi đã có buổi trùng giờ (migration 835, 14/12/2026)
- Lỗi Ra soát 00:49: mig 668 gán người dạy cho mọi buổi Nháp từ hôm nay; từ mig 808 giáo viên đã có buổi cùng giờ thì cả câu trượt, mảnh bị nuốt lỗi, buổi mẫu không có giáo viên (lỗi phụ thuộc ngày tạo).
- `app.demo_place_slot` đặt ngày, giờ và người dạy (giáo viên hoặc trợ giảng theo vai người tạo) cùng một câu lệnh, sau khi kiểm `app.person_session_clash`. Trùng giờ thì thử dời lùi hoặc tiến một độ dài buổi trong cùng ngày; không dời được thì bỏ buổi đó.
- `app.demo_make_teaching_today` (668) chỉ gán giáo viên cho buổi không trùng giờ.
- Thông báo [MẪU] chỉ tạo cho buổi đã đặt xong; nhắc tên ở lớp, học sinh chỉ khi người nhận đang dạy ít nhất một buổi của lớp.
- Ghi chú của bộ (`notice`) ghi mã lỗi: `HMT_TRUNG_GIO_NGUOI_DAY` khi bỏ buổi vì trùng giờ; mã của lỗi bị nuốt ở mảnh buổi dạy hôm nay và mảnh cổng Giáo viên.

## Buổi «đến giờ điểm danh» sát nửa đêm (migration 998, 23/12)
- `app.demo_attendance_window(bây giờ, mốc nhắc, độ dài)`: khung giờ hôm nay của buổi mẫu (a), bắt đầu cách đây nửa mốc nhắc, dài một buổi, gọn trong ngày. Nội bộ, immutable.
- Luật: giờ bắt đầu lùi sang hôm qua (tạo bộ từ 00:00 tới nửa mốc nhắc sau nửa đêm) thì khung là 00:00 tới 00:00 + độ dài buổi. Trước đây khung bị cắt thành cả ngày 00:00–23:59, luôn trùng buổi khác của người dạy, nên buổi (a) bị bỏ (giáo viên chỉ nhận 2 buổi Đã chốt). Sát cuối ngày vẫn cắt ở 23:59.
- `app.demo_make_teacher_portal`: bản mig 835, chỉ thay phép tính khung bằng hàm trên.
- Kiểm thử: `supabase/tests/database/998_du_lieu_mau_buoi_sat_nua_dem.test.sql` (giờ cố định 00:03, 12:00, 23:50).
