# Hoàn phí: hàm tính tiền (migration 212)

Code D, 16/11/2026. Luật: R-TIEN-28, R-TIEN-31. Chỉ là lõi **tính**; bản ghi yêu cầu hoàn phí, duyệt, phiếu chi (PC), sổ số dư khách hàng làm sau khi ticket (#18) gộp. Đề xuất đầy đủ: `docs/de-xuat/chuyen-lop-hoan-phi.md`.

## Hàm nội bộ (không cấp cho giao diện)

| Hàm                                              | Việc                                                         | Luật                 |
| ------------------------------------------------ | ------------------------------------------------------------ | -------------------- |
| `compute_refund(ghi danh, loại, giờ hoàn)`       | Tính tiền hoàn, trả jsonb; không ghi gì                      | R-TIEN-28, R-TIEN-31 |

- `TOAN_BO`: hoàn = (tiền đã đóng của dòng − giờ đã học × **giá gốc** − tiền gốc các lần hoàn đã duyệt hoặc đã chi, migration 450) − phí xử lý trên số còn lại. Giờ tặng không hoàn.
- `MOT_PHAN`: hoàn = giờ hoàn × **giá sau chiết khấu** (thành tiền dòng ÷ giờ mua) − phí xử lý trên số đó; giờ hoàn không quá giờ còn lại trừ giờ tặng đã cấp (migration 450).
- Phí = tham số `refund_processing_fee_percent` (ghi đè theo cơ sở được), làm tròn đồng. Nơi gọi chụp lại kết quả vào bản ghi, không tính lại sau.
- Lỗi: `HMT_HOAN_PHI_KHONG_CO_DON` (ghi danh nạp cũ không có giá), `HMT_HOAN_PHI_LOAI_SAI`, `HMT_HOAN_PHI_GIO_SAI`, `HMT_HOAN_PHI_KHONG_CON_TIEN`.

## Chỗ tự chọn (chờ Chat xác nhận)

- Phí của hoàn một phần tính trên `giờ hoàn × giá sau chiết khấu` (R-TIEN-31 không nói rõ số nền).
- «Giờ đã học» = tổng giờ trừ theo buổi Hoàn thành của ghi danh (giờ tặng đã dùng nằm trong đó).

## Hoàn phí, dừng học bắt buộc qua ticket (migration 459, R-V2-24A)

`create_refund_request` và `create_enrollment_stop` gọi `assert_refund_ticket`: mã ticket Đề nghị đang mở, nhóm con đúng loại (`business_type` HOAN_PHI hoặc DUNG_HOC), cùng học sinh và cơ sở. Lỗi `HMT_CAN_TICKET`, `HMT_TICKET_KHONG_TON_TAI`, `HMT_TICKET_SAI_LOAI`, `HMT_TICKET_SAI_NHOM`, `HMT_TICKET_SAI_HOC_SINH`, `HMT_TICKET_SAI_CO_SO`. Kế toán tạo thẳng không ticket chỉ khi bật cờ `refund_direct_without_ticket_enabled` (mặc định tắt).

## Sửa T3, T4 của Soát (migration 451)

- `cancel_order`: đơn còn ghi danh hiệu lực (kể cả «cho học trước» chưa thu tiền) không huỷ được, lỗi `HMT_DON_CO_GHI_DANH` (R-TIEN-38, R-GD-12).
- `sync_enrollment_hours`: bỏ qua ghi danh đã `DUNG` hoặc `HOAN_PHI`, nên thu thêm hay đảo tiền không cấp lại hay điều chỉnh giờ ghi danh đã đóng (R-GD-16, R-TIEN-26).
