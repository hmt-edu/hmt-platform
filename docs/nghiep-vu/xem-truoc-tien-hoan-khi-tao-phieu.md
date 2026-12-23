# Xem trước tiền hoàn khi tạo phiếu Hoàn học phí (migration 1043)

Soi UX CSKH dòng 36. Hộp «Tạo phiếu Hoàn học phí» chỉ ghi «Số tiền do máy chủ tính… lúc thực hiện», nên CSKH không báo được phụ huynh sẽ nhận bao nhiêu. Ghi danh thiếu giá thì phải điền hết rồi bấm Tạo mới biết.

| Hàm | Ai gọi | Việc |
|---|---|---|
| `app.preview_refund_task(p_ticket_id, p_enrollment_id, p_kind, p_hours)` | Ticket · Sửa ở cơ sở của ticket (cùng mức `app.create_ticket_task`); người chỉ là giáo viên bị chặn (R-GV-25) | Chỉ đọc (stable). Chưa có phiếu, nên kiểm theo ticket: ghi danh phải của đúng học sinh và cơ sở của ticket và còn hiệu lực (như trigger kiểm phiếu, mig 663). Tiền do đúng `app.compute_refund` tính (R-TIEN-28, R-TIEN-31), không viết lại công thức. Kết quả cùng dạng nhánh Hoàn học phí của `app.preview_stop_task_money`. Không tính được thì `refund_amount` null, kèm `refund_error` (mã) và `refund_error_message` (câu của hàm tính tiền). |

Giao diện: khối «Số tiền dự kiến» trong hộp tạo phiếu hiện khi đã chọn ghi danh và loại hoàn (hoàn một phần cần số giờ lớn hơn 0). Khối dùng chung bảng với màn phiếu (`StopMoneyTable`). Số là tham khảo; lúc thực hiện hệ thống tính lại. Không thêm bảng, cột hay chỉ mục.

Kiểm thử: `supabase/tests/database/1043_xem_truoc_tien_hoan_khi_tao_phieu.test.sql`.
