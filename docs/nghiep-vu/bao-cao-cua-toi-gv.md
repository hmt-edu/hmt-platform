# GV2-07 «Báo cáo của tôi»: hàm đọc (C-30-08, migration 738)

Nguồn: BA Cổng Giáo viên 29/11 mục 10 (anh Trường OK). Chỉ của mình: buổi Done mà người gọi là giáo viên hoặc trợ giảng (R-GV-14); tổng hợp nhiều giáo viên vẫn ở Looker Studio (R-BC-01). Quyền Điểm danh · Xem. Lọc chung: tháng (theo ngày buổi), lớp, môn.

| Hàm | Trả | Ghi chú |
| --- | --- | --- |
| `app.teacher_report_summary(tháng, lớp, môn)` | `{month, hours{sessions, hours, by_type[]}, on_time{sessions, on_time, late, late_hours, stages{attendance, review, homework, class_report}}, class_report{sessions, exported, exported_on_time, rate}}` | Một lần gọi cho các ô đầu màn. Mỗi khâu `{on_time, late, missing, pending}`. |
| `app.teacher_report_sessions(tháng, lớp, môn, số dòng, bỏ qua)` | `{month, total, rows[]}` mỗi buổi: lớp, môn, loại, vai, giờ, dấu Trễ chung, giờ xong và kết quả từng khâu | Mới nhất trước; số dòng mặc định `list_page_size_default`, tối đa `list_page_size_max`. |
| `app.teacher_report_classes(tháng, lớp, môn, số dòng, bỏ qua)` | `{month, total, rows[]}` mỗi lớp: số buổi, giờ, chuyên cần, BTVN, nhận xét TB 3 nhóm, xuất báo cáo lớp | Chỉ tính buổi của mình trong lớp; xếp theo mã lớp. |

Giờ dạy: mọi loại buổi Done, gồm buổi Kiểm tra (30/11 anh chốt).

Hạn từng khâu (R-GV-06, BA mục 3). Tham số đọc theo cơ sở của buổi lúc gọi; chỉ dấu Đúng/Trễ chung được chụp lúc Done (R-GV-05):

- Điểm danh: `attendance_done_at` ≤ max(giờ bắt đầu, lúc chốt danh sách) + `teacher_attendance_due_minutes`.
- Nhận xét: `review_done_at` ≤ giờ kết thúc + `teacher_session_complete_hours`; chỉ buổi có em có mặt.
- BTVN: `homework_done_at` ≤ hạn hoàn tất; chỉ khi buổi trước có giao (R-GV-10).
- Xuất báo cáo lớp: lần xuất đầu (`app.session_class_report_export`) ≤ giờ kết thúc + `teacher_parent_send_due_hours`; chỉ buổi có em có mặt.

Kết quả khâu: `DUNG_HAN`, `TRE_HAN` (xong sau hạn), `CHUA_XONG` (chưa xong, quá hạn), `CHUA_TOI_HAN`, null (không áp dụng).

Từng lớp: chuyên cần = (Có mặt + Đi muộn) ÷ dòng đã điểm danh còn hiệu lực, không tính học thử. BTVN theo R-GV-12 (tính ở buổi giao bài; Không áp dụng không tính; Nộp sau chưa cập nhật chưa tính; điểm TB chỉ từ Đã chấm, Làm chưa xong). Nhận xét TB theo nhóm Thái độ, Tiếp thu, Vận dụng (ô Đã đánh giá, tiêu chí đang bật). Tỉ lệ trống khi không có mẫu.

Chưa làm (chờ Chat): «Học sinh» (tiến bộ, cần chú ý: cần tham số ngưỡng), tách «Kiểm tra» trong BC-09 (`app.report_teaching_hours`, chốt tháng). Xuất Excel/PDF ở giao diện.

Hiệu năng: 150.000 buổi Done (3.000 lớp), giáo viên 8 buổi trong tháng: mỗi hàm khoảng 10 ms; dùng `class_session_teacher_idx`, `class_session_assistant_idx` (BitmapOr).

Kiểm thử: `supabase/tests/database/738_bao_cao_cua_toi_gv.test.sql`.
