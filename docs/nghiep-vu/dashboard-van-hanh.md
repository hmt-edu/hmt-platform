# Dashboard Vận hành và Chăm sóc lớp: phần DB

Đối chiếu khung với dữ liệu: `HOP-THU/DASHBOARD-VH-DU-LIEU.md` (code-e, 21/12/2026). Chat chốt 13:33 21/12: chia thẻ M1 đến M6; M7 (ticket chăm sóc hằng tháng, R-CRM-30) và M8 (ảnh chụp tháng) hoãn, ô «Chăm sóc tháng» hiện «Chưa có dữ liệu».

## Migration 914 (thẻ 12.7 = M1 + M2): Việc hôm nay

**Tham số (QT-09, nhóm «Vận hành lớp», ghi đè theo cơ sở):** `ops_class_fill_low` (50%), `ops_class_fill_high` (90%), `ops_learning_attention` (70%), `ops_exam_low_score` (6,5 điểm). Mig 914 chỉ dùng `ops_class_fill_low`; ba tham số còn lại cho M3, M4.

| Hàm | Ai | Kết quả |
| --- | --- | --- |
| `ops_today_tasks(cơ sở, việc, số dòng, bỏ qua)` | Báo cáo · Xem | `{as_of, counts {VANG_LIEN_TIEP, SAP_HET_GIO, TICKET_QUA_HAN, LOP_THIEU_SI_SO}, task, total, rows}`; `việc` null thì chỉ số đếm; mã việc sai: `HMT_THAM_SO_SAI` |
| `ops_report_branches(cơ sở)` | Nội bộ | Cơ sở được xem (null = toàn hệ thống); phạm vi như `report_overview` (mig 865) |
| `ops_absent_streak_rows`, `ops_expiring_rows`, `ops_overdue_ticket_rows`, `ops_underfilled_rows` | Nội bộ | Dòng của từng ô |
| `ops_today_task_page` | Nội bộ | Một trang danh sách của một ô |

**Luật từng ô**
- **Vắng liên tiếp:** cùng cách đếm `teacher_absent_streak_students` (mig 831): các buổi đã điểm danh gần nhất (Đã chốt, Done, ngày ≤ hôm nay) em đều vắng; học thử không tính; em phải còn xếp lớp; lớp Đã duyệt. Ngưỡng `absence_streak_sessions` (CSKH). Dòng có thời điểm liên hệ gần nhất (ghi chú có kênh liên hệ).
- **Sắp hết giờ chưa tái tục:** `expiring_enrollment_rows` (luật GD-07, đo theo giờ, công tắc SAP_HET_GIO), chỉ Hết giờ và Sắp hết giờ, không có phiếu tái tục đang mở cho đúng em và lớp.
- **Ticket quá hạn:** công thức Việc của tôi: chưa Đã xử lý, Đã đóng, Đã huỷ và hạn xử lý đã qua.
- **Lớp dưới sĩ số:** lớp Đã duyệt, không kèm riêng (LR), sĩ số tối đa > 0, số em đang xếp < `ops_class_fill_low` % sĩ số tối đa.

Danh sách chỉ trả mã học sinh, mã lớp, mã ticket (không tên, không SĐT). Chưa có giao diện.

**Chỗ chưa chốt (ghi ở PR):** ngưỡng vắng liên tiếp dùng tham số CSKH (`absence_streak_sessions`, mặc định 3), cổng Giáo viên dùng `teacher_attention_absent_streak` (mặc định 2); khung ghi 2. Sắp hết giờ đo theo giờ, khung ghi «4 buổi».
