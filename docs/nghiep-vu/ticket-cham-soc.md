# Ticket chăm sóc định kỳ (migration 767, B-30-31; luật R-CRM-30)

Tab «Chăm sóc» của hồ sơ học sinh (canvas 9933 `KH05_cham_soc`). Nguồn dữ liệu Chat chốt 30/11: ticket loại mới.

- Loại ticket **CSK** «Chăm sóc định kỳ»; mã chứng từ `CSK-<cơ sở>-<YYMM>-<STT>` (không dùng «CS» để khỏi lẫn mã cơ sở `CS1`). Nhóm `CSK_01`, nhóm con `CSK_01_01` «Chăm sóc hàng tháng» (đội CSKH, bắt buộc học sinh).
- Cột `app.ticket.care_period` (ngày đầu tháng của kỳ). Mỗi học sinh mỗi kỳ một ticket chưa huỷ (chỉ mục unique `ticket_care_period_idx`), lỗi `HMT_CHAM_SOC_TRUNG_KY`.
- Cơ sở của ticket: cơ sở có lớp chính (lớp của ghi danh còn hiệu lực vào gần nhất), không có thì cơ sở hồ sơ.
- Hạn xử lý: cuối ngày `care_due_day` (tham số, mặc định 15, ghi đè theo cơ sở) của tháng kỳ, giờ Việt Nam.

| Hàm | Ai gọi | Kết quả |
|---|---|---|
| `app.list_student_care_tickets(p_student_id)` | Người xem được học sinh (Toàn hệ thống hoặc cùng cơ sở; **không** cho phạm vi Được phân công: giáo viên, trợ giảng không thấy, R-GV-13) và có Ticket · Xem | `{rows[{id, code, period, period_label, assignee_name, branch_code, due_at, status_code, status_name, overdue, resolved_at, summary, satisfaction}], overdue{period_label, days, assignee_name, branch_code, due_at} \| null}` |
| `app.create_care_ticket(p_student_id, p_period, p_assignee_id)` | Admin; CSKH, Quản lý cơ sở của cơ sở ticket | `{id, code}`; ticket ở trạng thái Đã giao, người phụ trách mặc định là người tạo |
| `app.record_care_result(p_ticket_id, p_summary, p_satisfaction, p_complete)` | Người được giao; Admin; CSKH, Quản lý cơ sở của cơ sở ticket | Ghi tóm tắt (bắt buộc), hài lòng 1..5 (tuỳ chọn); hoàn thành thì đóng ticket, chưa thì Đang xử lý |

`app.ticket_rows_redacted` dựng lại, thêm `care_period` ở cuối (luật #917).

Chưa làm (sau demo): tự sinh ticket mỗi tháng bằng pg_cron; dòng «đầu vào» (ticket nguồn tuyển sinh) ở khung; công tắc AFTERSALE chưa chặn ticket chăm sóc.
