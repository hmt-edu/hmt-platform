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
