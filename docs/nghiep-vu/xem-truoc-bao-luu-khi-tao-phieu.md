# Xem trước giờ giữ và buổi nghỉ khi tạo phiếu Bảo lưu (migration 1055)

Soi UX CSKH dòng 29 (CS-04). Hộp «Tạo phiếu Bảo lưu» đã có ngày bắt đầu, ngày học lại (mig 968) nhưng không cho biết em giữ bao nhiêu giờ và nghỉ những buổi nào, nên CSKH không báo trước được phụ huynh.

| Hàm | Ai gọi | Việc |
|---|---|---|
| `app.preview_enrollment_hold(p_enrollment_id, p_start, p_return)` | Ticket · Sửa ở cơ sở của ghi danh (cùng mức `app.create_ticket_task`); người chỉ là giáo viên bị chặn (R-GV-25) | Chỉ đọc (stable). Khoảng bảo lưu là [ngày bắt đầu, ngày học lại) như Q-135; ngày học lại không sau ngày bắt đầu thì báo `HMT_BAO_LUU_NGAY_SAI`. Giờ giữ = `app.enrollment_hours_balance` (R-GD-09). Buổi nghỉ = buổi của lớp em đang học (xếp lớp chưa kết thúc), trong khoảng và không trước ngày vào lớp; bỏ buổi đã huỷ, đã thay. Trả thêm `schedule_until` (buổi cuối đã có lịch của lớp). |

Giao diện: dưới ô Ngày học lại hiện «Giữ 40 giờ, nghỉ 4 buổi 29/12–19/01» khi đã chọn ghi danh và hai ngày hợp lệ; gia hạn lấy ngày bắt đầu là ngày học lại của bảo lưu đang chạy. Ngày học lại sau buổi cuối đã có lịch thì câu ghi rõ số buổi chỉ tính tới đó. Số là tham khảo; luật chặn thật vẫn ở lúc tạo và thực hiện phiếu. Không thêm bảng, cột hay chỉ mục.

Kiểm thử: `supabase/tests/database/1055_bao_luu_xem_truoc.test.sql`; Vitest `src/pages/phieu/businessTaskForm.test.ts`.
