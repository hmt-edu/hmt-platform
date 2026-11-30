# Nhãn buổi và SLA giáo viên (B-29-01, migration 721–724)

Nguồn: BA Cổng Giáo viên bản 1 (anh Trường OK 29/11/2026), mục 2 (trạng thái và nhãn), mục 3 (SLA), mục 11 (đồng bộ CRM).
Nhãn không phải trạng thái: 5 trạng thái buổi giữ nguyên.

## Tham số mới (QT-09, nhóm `SLA_GIAO_VIEN`, ghi đè theo cơ sở)

| Khoá | Mặc định | Đơn vị | Dùng ở |
| --- | --- | --- | --- |
| `teacher_attendance_due_minutes` | 15 | phút | nhãn «Chưa điểm danh» |
| `teacher_attendance_remind_minutes` | 10 | phút | chuông nhắc (PR sau) |
| `teacher_complete_remind_hours` | 2 | giờ | chuông nhắc (PR sau) |
| `teacher_parent_send_due_hours` | 12 | giờ | nhãn «Chưa gửi PH» |
| `teacher_late_homework_due` | 1 | buổi | nhãn «BTVN treo» (PR sau) |

`teacher_session_complete_hours` (8 giờ) giữ nguyên.

## Hàm

| Hàm | Việc | Ai gọi |
| --- | --- | --- |
| `app.session_progress(buổi)` | số đếm tiến độ: điểm danh, nội dung, nhận xét, BTVN buổi trước, đã xuất, lệch hai cột | nội bộ |
| `app.session_labels(buổi)` | MỘT nơi tính nhãn: `{codes, labels, progress}`; mỗi nhãn `{code, text, tone, count_done?, count_total?, hours?}` | nội bộ |
| `app.stamp_session_tasks(buổi)` | ghi lần đầu giờ xong: `attendance_done_at`, `review_done_at`, `homework_done_at`, `parent_sent_at` | trigger trên điểm danh, nhận xét, điểm kiểm tra, cờ đã xuất, kết quả BTVN |
| trigger `class_session_closed_at` | ghi `closed_at` khi buổi Nháp sang Đã chốt | hệ thống |
| `app.teacher_my_sessions(..., p_labels)` | thêm lọc nhãn, mỗi dòng có `labels`, `progress` | giáo viên, trợ giảng |
| `app.session_list(p_filters.labels)` | thêm lọc nhãn, mỗi dòng có `labels`, `progress` | CRM Buổi học |
| `app.session_group_counts(p_filters.labels)` | cùng bộ lọc nhãn | CRM Buổi học |

## Mã nhãn

| Mã | Chữ | Tone | Khi nào |
| --- | --- | --- | --- |
| `DANG_DIEN_RA` | Đang diễn ra | info | Đã chốt, trong giờ học |
| `CON_THIEU` | Còn thiếu: Điểm danh x/y, Nội dung, Nhận xét x/y, BTVN x/y | warning | Đã chốt, hết giờ, chưa quá hạn, phần giáo viên chưa đủ |
| `QUA_HAN` | Quá hạn | danger | Đã chốt, quá hạn hoàn tất, chưa đóng dấu |
| `DUNG_HAN` / `TRE_HAN` | Đúng hạn / Trễ hạn Xh | success / danger | Done, theo dấu R-GV-05 |
| `THIEU_NHAN_XET` | Thiếu nhận xét | warning | Done hàng loạt còn thiếu (R-GIO-12) |
| `LECH_DIEM_DANH` | Lệch điểm danh | warning | chưa Done, hai cột đều có mà khác (R-DD-06) |
| `DA_GUI_PH` | Đã gửi PH x/y | neutral | Done; hoặc Đã chốt đã xuất ít nhất một em |
| `CHUA_GUI_PH` | Chưa gửi PH | danger | Done, quá `teacher_parent_send_due_hours` mà chưa xuất đủ |
| `CHUA_CHOT_DS` | Chưa chốt danh sách | danger | tới giờ học mà vẫn Nháp |
| `CHUA_DIEM_DANH` | Chưa điểm danh | danger | quá hạn điểm danh (từ giờ bắt đầu, hoặc từ lúc chốt nếu chốt muộn) |
| `DAY_THAY` | Dạy thay | neutral | giáo viên của buổi khác giáo viên của khung giờ |

Buổi Đã chốt chưa tới giờ: không nhãn (ngoài Dạy thay). Kiểm thử: `supabase/tests/database/721_b29_nhan_buoi_sla.test.sql`.
