# Cờ buổi «Đã xuất báo cáo lớp» (C-30-05, migration 731)

Nguồn: BA Cổng Giáo viên 29/11 mục 7.1, 7.5; anh Trường OK 30/11 01:30. Báo cáo lớp gửi nhóm Zalo (không điểm từng em) xuất một lần cho cả buổi.

- Bảng `app.session_class_report`: một dòng mỗi buổi (`session_id` duy nhất): `last_exported_by`, `last_exported_at`, `export_count`. Không có dòng = chưa xuất.
- Bảng `app.session_class_report_export`: nhật ký, mỗi lần xuất một dòng (`exported_by`, `exported_at`). Chỉ thêm.
- RLS đọc theo `app.session_visible` (giáo viên, trợ giảng của buổi; vận hành theo phạm vi Điểm danh · Xem). Ghi chỉ qua hàm.

| Hàm | Ai gọi | Làm gì | Lỗi chính |
| --- | --- | --- | --- |
| `app.mark_class_report_exported(buổi)` | Giáo viên, trợ giảng của buổi; CSKH, vận hành cùng cơ sở (như `set_review_exported`) | Ghi một dòng nhật ký; ghi đè người, lúc xuất lần cuối, cộng số lần. Trả `{session_id, exported_at, exported_by, exported_by_name, export_count}` | `HMT_KHONG_TIM_THAY`, `HMT_KHONG_CO_QUYEN`, `HMT_BUOI_CHUA_XUAT_DUOC`, `HMT_BUOI_KHONG_CO_HOC_SINH` (mig 884) |

Chỉ nhận buổi Chốt lịch hoặc Hoàn thành và đã tới giờ bắt đầu (giờ Việt Nam); buổi Nháp, Huỷ, chưa diễn ra báo `HMT_BUOI_CHUA_XUAT_DUOC` (Ra soát 02:24, C-30-07). Mốc tính là giờ bắt đầu, chưa chốt: Chat chọn giờ kết thúc thì đổi một dòng trong hàm.

Mig 884 (Chat 10:26 15/12, theo anh chốt 09:47): buổi không còn em nào đang học (lớp chưa ghi danh hoặc mọi em bị loại lúc chốt) báo `HMT_BUOI_KHONG_CO_HOC_SINH` «Buổi không có học sinh nào nên không có báo cáo lớp để xuất.», không ghi cờ «đã xuất» cho báo cáo rỗng.

Cờ Đã xuất từng em (`app.set_review_exported`, R-V2-38) giữ làm theo dõi, không dùng tính hạn. Nhãn «Đã xuất báo cáo lớp», «Chưa xuất báo cáo lớp» (mã `CHUA_GUI_PH`, chữ đổi ở migration 743) (quá `teacher_parent_send_due_hours` sau giờ kết thúc mà buổi chưa có dòng trong `app.session_class_report`) do Code B dựng (thẻ B-30-02).

Kiểm thử: `supabase/tests/database/731_bao_cao_lop_da_xuat.test.sql`.

## Dữ liệu xuất báo cáo lớp và phiếu từng em (C-30-18, migration 748)

Khung GV2-02 (`GV2-02_bao_cao_lop`, `GV2-02_phieu_em`, `GV2-02_phieu_a4_t1`), luật R-GV-22, R-GV-21, R-GV-04, R-GV-12. Giao diện chỉ gọi một hàm đọc; ảnh, PDF tạo trên trình duyệt (R-V2-40), xuất xong gọi `mark_class_report_exported` (báo cáo lớp) hoặc `set_review_exported` (phiếu em).

| Hàm | Ai gọi | Làm gì | Lỗi chính |
| --- | --- | --- | --- |
| `app.session_export_data(buổi)` | Giáo viên, trợ giảng của buổi; CSKH, Quản lý cơ sở, Admin (anh chốt 30/11 12:46), trong phạm vi Điểm danh · Xem | Chỉ đọc. Trả `session` (lớp, môn, buổi, ngày giờ, giáo viên, trợ giảng, nội dung, nhận xét chung, BTVN mới, `next_session` làm hạn nộp), `attendance` (Có mặt x/y), `criteria` (tiêu chí đang bật kèm mô tả 5 mức), `class_review` (TB 3 nhóm, TB chung cả lớp), `prev_homework` (bài giao buổi trước), `report_exported`, `trend_window`, `students[]` (điểm danh, lời nhắn, mức từng tiêu chí, TB nhóm, Điểm TB, `prev_avg` so với N buổi trước, BTVN buổi trước) | `HMT_KHONG_TIM_THAY`, `HMT_KHONG_CO_QUYEN` |
| `app.session_export_students(buổi, buổi trước, N)` | Nội bộ (không cấp cho người dùng) | Phần `students` của hàm trên | |
| `app.assert_session_export_access(buổi)` | Nội bộ | Kiểm quyền xuất chung cho hàm đọc trên và hai hàm ghi cờ `mark_class_report_exported`, `set_review_exported` (định nghĩa lại ở 748, chỉ đổi dòng kiểm quyền): vai khác như Sales bị chặn dù có Điểm danh · Xem | `HMT_KHONG_CO_QUYEN` |

- Số nhận xét lấy từ `app.session_review_facts` (migration 745): ô Đã đánh giá, tiêu chí đang bật, em còn trong danh sách và Có mặt/Đi muộn. TB trong một buổi cộng mọi ô rồi chia; «So với N buổi trước» là trung bình các TB từng buổi, N = tham số riêng `teacher_report_compare_sessions` (mặc định 4 theo khung GV2-02; C-30-22, Chat 14:30), tách khỏi `teacher_trend_review_window` của mũi tên xu hướng ở Chi tiết lớp.
- Em vắng: chỉ trạng thái; điểm, TB, lời nhắn trả null dù đã chấm trước khi đổi (R-GV-04). Em học thử có trong danh sách (`is_trial`), sĩ số gồm em học thử.
- Hạn nộp BTVN mới: chưa có cột hạn riêng; dùng buổi kế tiếp của lớp (không tính buổi Huỷ), vì BTVN chấm ở buổi kế (R-GV-12).
- Phiếu em: R-GV-22 không liệt kê TB nhóm, Điểm TB; hàm vẫn trả số, giao diện mặc định không in (chờ anh chốt, đổi ở giao diện).
- Buổi kiểm tra: hàm trả `type_code`; phần điểm bài kiểm tra chưa có trong hàm này (khung GV2-02 chỉ vẽ buổi thường).

Kiểm thử: `supabase/tests/database/748_du_lieu_xuat_bao_cao_buoi.test.sql`.

## Đặt dấu Đã xuất nhiều em một lần (migration 823)

| Hàm | Ai gọi | Kết quả |
|---|---|---|
| `app.set_reviews_exported(buổi, mảng em, bật/tắt)` | Như `set_review_exported` (`assert_session_export_access`) | Số em đã đặt cờ. Một giao dịch: một em không trong danh sách buổi thì `HMT_EM_KHONG_TRONG_DANH_SACH`, không ghi em nào. Ghi người, lúc xuất (luật BA 11, R-V2-38). |

Màn GV-07X (`useMarkExported`) gọi hàm này một lần thay cho gọi `set_review_exported` lặp từng em. Kiểm thử: `supabase/tests/database/823_dat_da_xuat_nhieu_em.test.sql`.

## Dữ liệu màn «Gửi phụ huynh» (bước 6 buổi dạy, migration 885)

Màn Gửi phụ huynh (artifact PH00, anh Trường duyệt 15/12/2026) tải ba mẫu phiếu của cả buổi trong MỘT lần gọi. Hàm không chép logic: gọi `session_export_data` rồi cộng phần còn thiếu. Cờ «Đã xuất» vẫn ghi bằng `set_reviews_exported` (phiếu em) và `mark_class_report_exported` (báo cáo lớp), cùng cờ màn Nhận xét đang dùng.

| Hàm | Ai gọi | Làm gì | Lỗi chính |
| --- | --- | --- | --- |
| `app.session_parent_reports(buổi)` | Như `session_export_data` (`assert_session_export_access`): giáo viên, trợ giảng của buổi; CSKH, Quản lý cơ sở, Admin trong phạm vi buổi | Chỉ đọc. Nguyên kết quả `session_export_data`, thêm: `session.branch_name`, `session.review_form`; `students[].cells` (mọi ô tiêu chí đang bật đủ 4 trạng thái, ô chưa có dòng là Chưa đánh giá, điểm chỉ ở ô Đã đánh giá; em vắng null, R-GV-04, R-GV-11); `students[].exam_total` (buổi kiểm tra, em có mặt đã chấm; chưa chấm null, R-V2-20); `exam` (buổi thường null; buổi kiểm tra: phạm vi, thang, TB lớp, cao nhất lớp, số em đã chấm, chỉ tính em có mặt đã chấm); `exported_student_ids` (R-V2-38) | `HMT_KHONG_TIM_THAY`, `HMT_KHONG_CO_QUYEN` |

## Xếp loại trên ba phiếu gửi phụ huynh (migration 886)

Anh Trường OK bộ ngưỡng 23:26 15/12/2026. Ngưỡng là tham số (QT-09, nhóm Cổng giáo viên, không ghi đè theo cơ sở); máy chủ trả nhãn, trình duyệt không tính. Điểm bằng đúng ngưỡng nhận nhãn của ngưỡng đó. Chưa có điểm thì không xếp loại.

| Loại | Thang | Tham số (mặc định) | Nhãn |
| --- | --- | --- | --- |
| Điểm kiểm tra | 10 (quy từ thang của buổi) | `grade_exam_gioi_min` 8,0 · `grade_exam_kha_min` 6,5 · `grade_exam_tb_min` 5,0 | Giỏi · Khá · Trung bình · Cần cố gắng |
| TB nhóm tiêu chí | 1–5 | `grade_review_rat_tot_min` 4,5 · `grade_review_tot_min` 4,0 · `grade_review_kha_min` 3,0 | Rất tốt · Tốt · Khá · Cần cố gắng |
| BTVN | 10 (quy từ `homework_max_score`) | `grade_homework_tot_min` 8 · `grade_homework_kha_min` 6,5 · `grade_homework_dat_min` 5 | Tốt · Khá · Đạt · Cần cố gắng |

| Hàm | Ai gọi | Làm gì | Lỗi chính |
| --- | --- | --- | --- |
| `app.grade_label(loại, điểm, cơ sở)` | Hàm đọc phiếu; người đã đăng nhập gọi được (chỉ đọc tham số công khai), khách thì không | Nhãn xếp loại của một điểm theo ba ngưỡng tham số của loại `KIEM_TRA`, `NHOM_TIEU_CHI`, `BTVN`; điểm null thì null | `HMT_LOAI_XEP_LOAI_SAI` |
| `app.session_parent_reports(buổi)` | Như trên (mig 885) | Định nghĩa lại: kết quả bản 885 cộng `students[].exam_label`, `students[].homework_label`, `class_review.groups[].label` | `HMT_KHONG_TIM_THAY`, `HMT_KHONG_CO_QUYEN` |
| `app.session_parent_reports_base(buổi)` | Nội bộ | Bản 885 đổi tên, không cấp cho người dùng | |
