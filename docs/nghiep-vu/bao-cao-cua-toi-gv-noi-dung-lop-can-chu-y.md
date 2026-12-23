# Báo cáo của tôi (GV2-07): khâu «Nội dung buổi» và thẻ «Lớp cần chú ý» (migration 769)

Bổ sung cho [bao-cao-cua-toi-gv.md](bao-cao-cua-toi-gv.md) (mig 738, 753) và hàm `app.teacher_report_extras` (mig 768). Thẻ B-30-35.

## `app.teacher_report_content_attention(p_month, p_class_id, p_subject_code)`

- Ai gọi: giáo viên, trợ giảng ở màn Báo cáo của tôi. Quyền như các hàm báo cáo mig 738 (Điểm danh · Xem); chỉ buổi Hoàn thành của người gọi (`app.teacher_report_rows`, R-GV-14). Không trả tiền, SĐT, phụ huynh (R-GV-13).
- Lọc: tháng (mặc định tháng hiện tại, giờ Việt Nam), lớp, môn. Đọc, không ghi.

| Khoá | Nghĩa |
| --- | --- |
| `month` | ngày đầu tháng đang xem |
| `content_stage{on_time, late, missing, pending}` | khâu «Nội dung buổi»: Đúng hạn, Trễ hạn, Chưa xong (quá hạn), Chưa tới hạn; cùng cách đếm `app.teacher_report_stage_counts` |
| `content_stage.late_avg_hours` | trung bình số giờ trễ của buổi Trễ hạn ở khâu này, 1 chữ số thập phân; không có buổi trễ thì null |
| `attention.attendance_rate_min`, `homework_rate_min` | hai ngưỡng đang dùng (tham số cơ sở của người gọi), để giao diện in câu giải thích |
| `attention.classes[{class_id, class_code, attendance_rate, homework_rate, reasons[]}]` | lớp cần chú ý, xếp theo mã lớp; `reasons` gồm `CHUYEN_CAN_THAP`, `BTVN_THAP` |

## Luật

- **Giờ xong nội dung** = lần lưu nội dung đầu tiên (`app.session_content.created_at`; `app.save_session_content` tạo dòng ở lần lưu đầu, lần sau chỉ tăng `version`). Không thêm cột.
- **Hạn** = giờ kết thúc buổi + `teacher_session_complete_hours` (canvas: «Trong hạn hoàn tất», như khâu nhận xét, R-GV-06).
- **Áp dụng** như ba khâu của giáo viên ở mig 738: buổi có giờ xong từng việc (Hoàn thành sau mig 722). Buổi Kiểm tra (`app.session_is_exam`, nội dung Tuỳ chọn) chỉ tính khi đã có nội dung.
- **Lớp cần chú ý**: Chuyên cần TB dưới `teacher_class_attention_attendance_min` HOẶC Làm BTVN TB dưới `teacher_class_attention_homework_min`. Tỉ lệ tính y như `app.teacher_report_classes` (mig 738) nên khớp bảng Kết quả theo lớp. Lớp chưa có số liệu (tỉ lệ null) không bị gắn. Ngưỡng đọc theo cơ sở của lớp.

## Tham số (QT-09, nhóm SLA giáo viên)

| Khoá | Mặc định | Ghi chú |
| --- | --- | --- |
| `teacher_class_attention_attendance_min` | 70 (%) | anh Trường chốt 01/12; Admin sửa trên màn Tham số (QT-09), 0–100 |
| `teacher_class_attention_homework_min` | 70 (%) | anh Trường chốt 01/12; Admin sửa trên màn Tham số (QT-09), 0–100 |

Chưa làm: lý do «điểm giảm» trên thẻ lớp (canvas GV2-07_lop_hoc «làm BTVN 78%, điểm giảm») vì luật chưa chốt; Xuất Excel/PDF.

Kiểm thử: `supabase/tests/database/769_gv_bao_cao_noi_dung_lop_can_chu_y.test.sql`.
