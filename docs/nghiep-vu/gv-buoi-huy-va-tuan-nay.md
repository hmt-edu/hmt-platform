# Cổng Giáo viên: cột «Huỷ» của Kanban Lịch dạy và khối «Tuần này» (migration 760)

Nguồn: thẻ B-30-22 (Chat 30/11/2026 19:35), canvas GV2 v10 khung `GV2-03_kanban` (cột Huỷ thu gọn, bấm mũi tên để mở) và `GV2-04_day_du` (khối «Tuần này»). Code E dựng giao diện.
Luật: R-GV-08 (chỉ buổi của chính mình: giáo viên hoặc trợ giảng), R-GV-13 (không tiền, SĐT, phụ huynh), R-GV-14 (giờ dạy do máy chủ tính bằng `app.session_hours`), dấu Đúng/Trễ hạn chụp lúc Hoàn thành (`class_session.completion_late`, migration 135; cùng luật `app.teacher_report_summary`).

| Hàm | Ai gọi | Làm gì | Lỗi |
|---|---|---|---|
| `app.teacher_my_sessions(..., p_include_cancelled boolean default false)` | Người có Điểm danh · Xem; chỉ buổi của mình | Thêm tham số cuối. Bật thì chế độ `NGAY` trả thêm buổi Huỷ có phí, Huỷ không phí (cột «Huỷ»). Buổi Huỷ: `deadline_at`, `pending_reason` null. Mọi dòng thêm `status_name`. Chế độ `CAN_LAM` không đổi. Không bật thì như cũ. | `HMT_KHONG_CO_QUYEN`, `HMT_THAM_SO_SAI` |
| `app.teacher_week_summary(ngày default hôm nay)` | Người có Điểm danh · Xem; chỉ buổi của mình | Tuần thứ Hai đến Chủ nhật (giờ Việt Nam) chứa ngày đó: `{week_start, week_end, sessions{done, total}, hours{done, total}, on_time{this_week, last_week}}`; mỗi `on_time` là `{done, on_time, late, unstamped, rate}`. | `HMT_KHONG_CO_QUYEN` |

Luật đếm «Tuần này»:
- `sessions.total`: buổi Nháp, Chốt lịch, Hoàn thành trong tuần (không tính Huỷ, buổi bị thay); `sessions.done`: buổi Hoàn thành. Khung: «1/15 Buổi đã dạy».
- `hours`: tổng `app.session_hours` của buổi Hoàn thành / của mọi buổi trên. Khung: «1,5/22,5 Giờ dạy (giờ)».
- `on_time`: buổi Hoàn thành trong tuần (và tuần trước); `on_time` = dấu Đúng hạn, `late` = Trễ hạn, `unstamped` = buổi cũ chưa có dấu (không coi là đúng hạn); `rate` = on_time / done × 100, một chữ số thập phân, null khi chưa có buổi Hoàn thành (giao diện hiện «—» và câu «Chưa có buổi Hoàn thành tuần này. Tuần trước: x/y buổi đúng hạn (z%).»).

Hiệu năng: lọc theo `class_session_teacher_idx`, `class_session_assistant_idx` (người dạy, ngày). Bài pgTAP `760` chèn 50.000 buổi giả của người khác và in EXPLAIN (ANALYZE) trong log CI; bài kiểm có ca bắt buộc kế hoạch dùng chỉ mục người dạy.

Kiểm thử: `supabase/tests/database/760_gv_buoi_huy_va_tuan_nay.test.sql`.

## Migration 788 (04/12/2026, D-1204-02): thêm 4 trường cho bảng Lịch dạy

`app.teacher_my_sessions` trả thêm mỗi dòng: `teacher_name` (tên hiển thị giáo viên dạy chính), `branch_id`, `branch_name` (cơ sở của buổi), `delivery_mode_code`, `delivery_mode_name` (hình thức học của lớp, danh mục CLASS_DELIVERY). Loại lớp đã có sẵn `class_type_code`, `class_type_name`. Chỉ thêm trường đọc: không đổi chữ ký, phạm vi (R-GV-08), quyền, phân trang. Kiểm thử: `supabase/tests/database/788_gv_lich_day_them_4_cot.test.sql`.
