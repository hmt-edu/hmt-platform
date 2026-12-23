# Quyền xem ticket theo R-GV-25 (C-30-10, migration 740)

Luật: R-GV-25 trong `docs/spec/04-luat-nghiep-vu.md` (Chat duyệt 30/11). Tài liệu này chỉ ghi phần cơ sở dữ liệu.

- `app.ticket_event.visibility`: `NOI_BO` (ghi chú nội bộ, mặc định; mọi dòng có trước coi là nội bộ) hoặc `GIAO_VIEN` (trao đổi với giáo viên). Đã lưu không đổi loại (nhật ký chỉ thêm).
- `app.ticket_viewer_is_teacher_only()`: người chỉ giữ vai Giáo viên hoặc Trợ giảng, không giữ vai nhân viên nào khác. Một hàm dùng chung cho RLS và các hàm đọc.
- RLS `ticket_event_read`: người như vậy chỉ đọc thẳng được dòng `GIAO_VIEN`.
- Ô xử lý khiếu nại (`accused_user_id`, `customer_wish`, `root_cause`, `compensation_note`, `satisfaction`) không cấp quyền đọc cột cho `authenticated`; đọc qua `app.ticket_private(ticket)` (security definer): có dòng khi người gọi thấy ticket và không phải người chỉ là giáo viên.
- `app.ticket_rows_redacted()`: dòng `app.ticket` (RLS `ticket_read` áp theo người gọi), các ô trên để null. Dùng cho `app.ticket_filter_rows`, `app.get_ticket`, `app.get_ticket_task`.
- `app.ticket_events_for_viewer(ticket)`: lịch sử cho `app.get_ticket`. Nhân viên thấy mọi dòng; người chỉ là giáo viên thấy mốc tạo, đổi trạng thái (không kèm chữ) và dòng trao đổi. Mỗi dòng có thêm khoá `visibility`.
- `report.ticket_summary`: hai cột người bị khiếu nại, điểm hài lòng đọc qua `app.ticket_private`.
- Phiếu xử lý của ticket (`app.ticket_task`, `app.ticket_task_event`): RLS không cho người chỉ là giáo viên đọc; vì vậy `app.get_ticket_task`, `app.list_ticket_tasks` và danh sách phiếu trong `app.get_ticket` cũng không có phiếu với họ. `app.preview_stop_task_money` chặn riêng.
- `app.ticket_row` (migration 744): người chỉ là giáo viên không thấy họ tên phụ huynh (`sender_name` khi ticket gắn phụ huynh, R-GV-13), mức nâng cấp và lúc nâng cấp khiếu nại.
- `app.add_ticket_note(ticket, nội dung, loại = 'NOI_BO')`: nhân viên theo Ticket · Sửa; người chỉ là giáo viên chỉ ghi được `GIAO_VIEN` trên ticket mình xem được (mình tạo hoặc được giao), khi chưa Đã đóng hoặc Đã huỷ.

Lưu ý khi sửa sau: thêm cột mới vào `app.ticket` thì cấp quyền đọc cột đó cho `authenticated` và thêm vào `app.ticket_rows_redacted`. Hàm `app.ticket_visible` chép đúng điều kiện policy `ticket_read`; sửa một chỗ thì sửa cả hai.

Kiểm thử: `supabase/tests/database/740_quyen_xem_ticket_r_gv_25.test.sql` (bài 156 đọc điểm hài lòng qua `get_ticket`), `744_ticket_gv_an_phu_huynh.test.sql` (kèm ca giữ quyền cột: mọi cột trừ 5 ô đều được cấp).

## Chi tiết ticket ở cổng Giáo viên (C-30-18 GV2-06 c, migration 749)

Khung `GV2-06_chi_tiet_ticket`. Trang `/gv/ho-tro/:ticketId` đọc `app.teacher_ticket_detail` (không security definer, bọc `app.get_ticket` nên mọi lớp che ở trên áp theo người gọi).

| Hàm | Ai gọi | Làm gì | Lỗi chính |
| --- | --- | --- | --- |
| `app.teacher_ticket_detail(ticket)` | Người thấy ticket (RLS `ticket_read`) | `get_ticket` + `viewer{created_by_name, is_creator, can_reply, can_confirm}` để hiện nút | `HMT_KHONG_TIM_THAY` |
| `app.teacher_reply_ticket(ticket, chữ)` | Người tạo hoặc người được giao | «Gửi phản hồi»: một dòng Trao đổi (`GIAO_VIEN`); đang Chờ thông tin thì về Đang xử lý, hạn dời bằng thời gian đã chờ (AS-07). Trả trạng thái sau khi gửi | `HMT_KHONG_CO_QUYEN`, `HMT_THIEU_THONG_TIN`, `HMT_TICKET_TRANG_THAI_SAI` |
| `app.teacher_confirm_ticket(ticket)` | Người tạo | «Xác nhận đã ổn»: Đã xử lý → Đã đóng. Không áp cho khiếu nại (đóng KN cần điểm hài lòng, AS-04) | `HMT_KHONG_CO_QUYEN`, `HMT_TICKET_TRANG_THAI_SAI` |
| `app.teacher_reopen_ticket(ticket, lý do)` | Người tạo | «Chưa ổn, mở lại»: Đã xử lý → Đang xử lý; lý do bắt buộc, ghi thành dòng Trao đổi «Chưa ổn, mở lại: …» (dòng đổi trạng thái không kèm chữ) | `HMT_KHONG_CO_QUYEN`, `HMT_TICKET_TRANG_THAI_SAI`, `HMT_TICKET_THIEU_LY_DO` |
| `app.ticket_move_status`, `app.teacher_ticket_for_action` | Nội bộ | Đổi trạng thái cùng công thức cột với `change_ticket_status`; khoá dòng và kiểm người tạo/được giao | |

Ticket gắn lớp mình do người khác tạo: danh sách vẫn hiện tóm tắt (`teacher_class_tickets`), trang chi tiết báo không mở được (R-GV-25: không xem trao đổi). Đính kèm ảnh chờ R2 (giai đoạn 4).

Kiểm thử: `supabase/tests/database/749_gv_xac_nhan_mo_lai_ticket.test.sql`, e2e `e2e/gv-chi-tiet-ticket.spec.ts`.

## Bảng, Kanban, chip lọc ở cổng Giáo viên (C-30-18 GV2-06 b + a, migration 750)

`app.teacher_class_tickets(giới hạn, vị trí, lớp, chip)` thêm tham số `p_filter`: `DANG_MO` (Mới, Đã giao, Đang xử lý, Chờ thông tin), `CHO_THONG_TIN`, `CHO_XAC_NHAN` (Đã xử lý); null = mọi trạng thái; mã khác `HMT_THIEU_THONG_TIN`. Trả thêm `status_counts` (đếm 7 trạng thái trên cả phạm vi, không theo chip) cho Kanban và số trên chip. Mỗi dòng thêm `nature_code`, `session` (buổi của yêu cầu Sửa sau Hoàn thành) và `can_open` (người tạo, người được giao, Admin mở được chi tiết). Phạm vi dòng giữ như migration 741. Bản ba tham số bỏ (không để hai bản trùng tên). Điện thoại (ảnh Design 30/11 `GV2-06_dt_*`): danh sách thẻ, chip thay Kanban, nút «Tạo yêu cầu» dính đáy.

Kiểm thử: `supabase/tests/database/750_gv_ticket_loc_trang_thai.test.sql`.

## Tạo yêu cầu ở cổng Giáo viên (C-30-23, migration 755)

Khung `GV2-06_tao_yeu_cau` (Chat chốt 14:50: một migration, CAO).

- Cột `app.ticket.session_id` (ô «Buổi», không bắt buộc; khoá ngoại, chỉ mục một phần). Theo luật #917: `grant select (session_id)` cho authenticated và thêm vào cuối `app.ticket_rows_redacted`.
- `app.teacher_create_ticket` nhận `session_id`: buổi phải thuộc lớp đã chọn, không Huỷ; chọn buổi mà chưa chọn lớp báo lỗi; lớp vẫn phải là lớp mình được phân công (R-CS-10). Nhóm con Sửa sau Hoàn thành kiểm như migration 729 và nay hiện trong form.
- `app.ticket_session_json` (migration 750) đọc cột mới trước, ticket cũ thì lấy buổi của yêu cầu Sửa sau Hoàn thành. Từ 755 hàm chạy quyền người gọi (RLS của ticket, buổi, yêu cầu sửa áp như mọi truy vấn) và cấp cho authenticated, vì `app.teacher_ticket_detail` chạy quyền người gọi; không thấy ticket thì trả null. `app.teacher_ticket_detail` trả thêm `session`.
- Bài pgTAP 755 chạy bằng `set local role authenticated` (hàm phụ của bài tạo trước khi đổi vai). Bài 726 đổi theo: form hiện lại nhóm Sửa sau Hoàn thành (18 nhóm con).
- `app.teacher_ticket_options` trả thêm `default_priority`, `edit_target` của nhóm con (form hiện «Mức độ» chỉ đọc).
- `app.teacher_ticket_preview(nhóm con)` → `{team_code, team_name, branch_name, priority_code, resolve_hours, resolve_due_at}` cho khối «Sau khi gửi»; hạn tính như `create_ticket` (AS-07), không ghi gì. Chỉ giáo viên, trợ giảng.
- Ô ảnh đính kèm: chờ R2 (giai đoạn 4).

Kiểm thử: `supabase/tests/database/755_gv_tao_yeu_cau_buoi.test.sql`.
