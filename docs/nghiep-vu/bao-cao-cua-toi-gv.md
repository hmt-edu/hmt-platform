# GV2-07 «Báo cáo của tôi»: hàm đọc (C-30-08, C-30-09, migration 738, 739)

Nguồn: BA Cổng Giáo viên 29/11 mục 10 (anh Trường OK). Chỉ của mình: buổi Done mà người gọi là giáo viên hoặc trợ giảng (R-GV-14); tổng hợp nhiều giáo viên vẫn ở Looker Studio (R-BC-01). Quyền Điểm danh · Xem. Lọc chung: tháng (theo ngày buổi), lớp, môn.

| Hàm | Trả | Ghi chú |
| --- | --- | --- |
| `app.teacher_report_summary(tháng, lớp, môn)` | `{month, hours{sessions, hours, by_type[]}, on_time{sessions, on_time, late, late_hours, stages{attendance, review, homework, class_report}}, class_report{sessions, exported, exported_on_time, rate}}` | Một lần gọi cho các ô đầu màn. Mỗi khâu `{on_time, late, missing, pending}`. |
| `app.teacher_report_sessions(tháng, lớp, môn, số dòng, bỏ qua)` | `{month, total, rows[]}` mỗi buổi: lớp, môn, loại, vai, giờ, dấu Trễ chung, giờ xong và kết quả từng khâu | Mới nhất trước; số dòng mặc định `list_page_size_default`, tối đa `list_page_size_max`. |
| `app.teacher_report_classes(tháng, lớp, môn, số dòng, bỏ qua)` | `{month, total, rows[]}` mỗi lớp: số buổi, giờ, chuyên cần, BTVN, nhận xét TB 3 nhóm, xuất báo cáo lớp | Chỉ tính buổi của mình trong lớp; xếp theo mã lớp. |

Giờ dạy: mọi loại buổi Done, gồm buổi Kiểm tra (30/11 anh chốt).

Hạn từng khâu (R-GV-06, BA mục 3). Tham số đọc theo cơ sở của buổi **lúc gọi** (Chat OK 30/11 09:05); chỉ dấu Đúng/Trễ chung được chụp lúc Done (R-GV-05). **Đổi tham số hạn thì số liệu từng khâu của buổi cũ trong báo cáo đổi theo**; dấu Đúng/Trễ chung không đổi.

- Điểm danh: `attendance_done_at` ≤ max(giờ bắt đầu, lúc chốt danh sách) + `teacher_attendance_due_minutes`.
- Nhận xét: `review_done_at` ≤ giờ kết thúc + `teacher_session_complete_hours`; chỉ buổi có em có mặt.
- BTVN: `homework_done_at` ≤ hạn hoàn tất; chỉ khi buổi trước có giao (R-GV-10).
- Xuất báo cáo lớp: lần xuất đầu (`app.session_class_report_export`) ≤ giờ kết thúc + `teacher_parent_send_due_hours`; chỉ buổi có em có mặt.

Kết quả khâu: `DUNG_HAN`, `TRE_HAN` (xong sau hạn), `CHUA_XONG` (chưa xong, quá hạn), `CHUA_TOI_HAN`, null (không áp dụng).

Buổi Done trước khi hệ thống ghi giờ xong từng việc (migration 722), hoặc chỉ được ghi giờ khi chạm lại sau Done (giờ điểm danh trống hoặc muộn hơn lúc Done): ba khâu điểm danh, nhận xét, BTVN là null, không đếm. Buổi không có dấu Đúng/Trễ chung đếm riêng ở `unstamped`, không coi là đúng hạn.

Từng lớp: chuyên cần = (Có mặt + Đi muộn) ÷ dòng đã điểm danh còn hiệu lực, không tính học thử. BTVN theo R-GV-12 (tính ở buổi giao bài; Không áp dụng không tính; Nộp sau chưa cập nhật chưa tính; điểm TB chỉ từ Đã chấm, Làm chưa xong). Nhận xét TB theo nhóm Thái độ, Tiếp thu, Vận dụng (ô Đã đánh giá, tiêu chí đang bật). Tỉ lệ trống khi không có mẫu.

## Học sinh và «cần chú ý» (C-30-09, migration 739)

`app.teacher_report_students(tháng, lớp, môn, chỉ em cần chú ý, số dòng, bỏ qua)` → `{month, total, rows[]}` mỗi (em, lớp) có dòng điểm danh trong buổi của mình: số buổi, chuyên cần, BTVN, điểm nhận xét TB tháng này (`review_avg`) và tháng trước (`review_avg_prev`, để hiện tiến bộ), lý do cần chú ý. Em cần chú ý xếp trước, rồi theo tên.

`app.student_attention(em, lớp, tính đến ngày)` (nội bộ, dùng chung với Trang chủ) trả `[{code, text}]`, tính trên buổi Đã chốt hoặc Done của lớp (mọi giáo viên):

| Mã | Khi nào | Tham số (QT-09, nhóm SLA giáo viên, ghi đè theo cơ sở) |
| --- | --- | --- |
| `VANG_LIEN_TIEP` | các buổi đã điểm danh gần nhất đều vắng (có phép hoặc không) | `teacher_attention_absent_streak` 2 |
| `BO_BTVN` | trong các bài gần nhất (bỏ Không áp dụng, Nộp sau chưa cập nhật) có đủ số bài Không làm | `teacher_attention_homework_missed` 2, cửa sổ `teacher_attention_review_window` 4 |
| `NHAN_XET_GIAM` | TB điểm nhận xét buổi gần nhất thấp hơn TB các buổi trước đó | `teacher_attention_review_drop` 1, `teacher_attention_review_window` 4 |

Trong Báo cáo, lý do tính đến cuối tháng (hoặc hôm nay nếu tháng chưa hết).

Không làm ở đây: tách «Kiểm tra» trong BC-09 (Chat giao Code D, chỉ giao diện). Xuất Excel/PDF ở giao diện.

Hiệu năng: 150.000 buổi Done (3.000 lớp), giáo viên 8 buổi trong tháng: mỗi hàm khoảng 10 ms; dùng `class_session_teacher_idx`, `class_session_assistant_idx` (BitmapOr).

Kiểm thử: `supabase/tests/database/738_bao_cao_cua_toi_gv.test.sql`, `739_hoc_sinh_can_chu_y.test.sql`.

## Bổ sung migration 753 (Code B, B-30-15/B-30-17): ô GV2-07 còn thiếu

Chép thân `teacher_report_summary`, `teacher_report_classes` từ 738, chỉ thêm khoá; chữ ký và quyền giữ nguyên.

| Khoá | Nghĩa |
| --- | --- |
| `hours.substitute` | buổi Done tôi dạy chính mà giáo viên khung giờ lớp là người khác (Dạy thay, R-LOP-11, cùng luật với nhãn); đã nằm trong `hours.sessions` |
| `hours.cancelled` | buổi của tôi trong tháng đã Huỷ (có phí hoặc không); không tính giờ |
| `hours.not_done{sessions, first}` | buổi Đã chốt đã hết giờ mà chưa Done; `first` = buổi cũ nhất `{class_code, session_no}` |
| `on_time.max_late` | buổi Done trễ nhiều nhất `{hours, session_id, class_code, session_no}` theo dấu Trễ hạn chụp lúc Done; không có buổi trễ thì null |
| `on_time.overdue_open{sessions, first}` | buổi Đã chốt quá hạn hoàn tất (`teacher_session_complete_hours` theo cơ sở) mà chưa Done |
| `class_report.slips_exported`, `slips_total` | phiếu từng em đã xuất (cờ R-V2-38) trên tổng lượt em có mặt ở các buổi Done |
| `teacher_report_classes.rows[].subject_code`, `substitute` | mã môn (ô lọc Môn), số buổi dạy thay của lớp |

Chưa có (thiếu dữ liệu nguồn): khâu «Nội dung buổi» (không có giờ xong nội dung), trễ TB từng khâu, xu hướng nhận xét lớp, «Tiến bộ nhiều nhất», giờ theo tuần, xuất trễ TB, Xuất Excel/PDF. Kiểm thử: mục «753» trong `738_bao_cao_cua_toi_gv.test.sql`.
