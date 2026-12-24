---
id: tc11
ten: Sửa tiền đầu kỳ của ghi danh nạp
vai: [ke-toan]
phan_he: thu-chi
ma_man: [GD-02]
uu_tien: P1
cap_nhat: 2026-12-25
ma_luong: tc11
cong: crm
nguoi_viet: Code E
---

# Sửa tiền đầu kỳ của ghi danh nạp

**Làm xong bạn có:** tiền còn lại tại ngày nạp của một ghi danh nạp từ file cũ được sửa đúng, có lý do và dòng thời gian.
**Ai làm:** Kế toán (quyền Kế toán · Duyệt ở cơ sở của ghi danh). **Màn:** Đào tạo → Ghi danh → hồ sơ ghi danh, nút «Sửa tiền đầu kỳ».

## Luật cần nhớ (lời thường)

- Chỉ ghi danh **nạp từ dữ liệu cũ**, còn hiệu lực (Chờ xếp lớp, Đã xếp lớp, Đang học, Bảo lưu). Ghi danh bán trên hệ thống không có nút này.
- Số nhập là **tiền còn lại tại ngày nạp** (theo file Học phí), **không phải** số còn lại hôm nay. Hệ thống tự trừ các buổi em đã học sau ngày nạp.
  - Ví dụ: em Trần Bảo Ngọc học Toán 9, file ghi nhầm 1.200.000 đ, đúng phải là 2.400.000 đ tại ngày nạp. Nhập 2.400.000, dù em đã học thêm 4 giờ sau đó.
- Sửa tiền **không đổi** giờ, công nợ hay tiền thu thừa. Lần sửa ghi vào dòng thời gian của đơn đầu kỳ.
- Đã học, đã Điều chỉnh giờ hay đã «Đã kiểm giờ» vẫn sửa được.

## Các bước

1. Mở hồ sơ ghi danh (Đào tạo → Ghi danh, bấm vào dòng). Bấm «Sửa tiền đầu kỳ».
   [ẢNH: tc11-b1]
2. Ở hộp «Sửa tiền đầu kỳ», nhập «Tiền đầu kỳ mới (đồng)».
   _Bạn thấy:_ bảng xem trước: «Tiền đầu kỳ cũ», «Tiền đầu kỳ mới», «Giờ đầu kỳ», «Đơn giá một giờ», «Giờ đã học sau ngày nạp», «Đã hoàn trước đó» (nếu có), «Tiền còn lại hiện nay».
   Tiền còn lại hiện nay = tiền đầu kỳ mới − giờ đã học sau ngày nạp × đơn giá một giờ − tiền đã hoàn trước đó.
   [ẢNH: tc11-b2]
3. Ghi «Lý do» (bắt buộc), ví dụ «File Học phí CS5 ghi nhầm, đối với biên nhận». Bấm «Lưu tiền đầu kỳ».
   _Bạn thấy:_ thông báo «Đã sửa tiền đầu kỳ: 2.400.000 đ». Nhập đúng số cũ thì «Tiền đầu kỳ không đổi», không ghi gì.

Ghi danh chưa có đơn đầu kỳ (nạp lúc hết giờ hoặc chưa có giờ): hộp báo hệ thống sẽ tạo đơn đầu kỳ (0 đồng, không sinh công nợ). Giờ đầu kỳ đang là 0 thì ghi danh được gắn dấu «Cần kiểm giờ» để cơ sở kiểm giờ (bài DT17).

## Khi nào bị chặn

Câu báo hiện ngay trong hộp:

- «Chỉ sửa tiền đầu kỳ cho ghi danh nạp từ dữ liệu cũ.»
- «Ghi danh đã đóng (dừng, hoàn phí, chuyển lớp, hoàn thành hoặc huỷ): không sửa tiền đầu kỳ.»
- «Ghi danh đang có phiếu Hoàn, Dừng học hoặc Chuyển phí chưa xong: xử lý phiếu trước rồi sửa tiền đầu kỳ.» Phiếu đó đã tính tiền theo số cũ.
- «Ghi danh đã có phiếu hoàn Đã chi (tiền đã trả theo số cũ): không sửa tiền đầu kỳ.»
- «Đơn đầu kỳ đã có phiếu thu hoặc khoản tiền vào: không sửa tiền đầu kỳ.»
- «Ghi danh gắn đơn bán thường, không phải đơn đầu kỳ: không sửa ở đây.»
- «Ghi danh chưa có giờ nên chưa ghi được tiền đầu kỳ: Điều chỉnh giờ (cộng giờ) trước.»
- «Tiền đầu kỳ này nhỏ hơn số đã dùng: em đã học … giờ sau ngày nạp, tiền còn lại hiện nay sẽ âm … đồng.» Kiểm lại: có thể bạn đã nhập số còn lại hôm nay thay vì số tại ngày nạp.
- «Tiền đầu kỳ phải là số đồng từ 0 trở lên.», «Cần ghi lý do sửa tiền đầu kỳ.»

## Sau bước này

- **Ai làm tiếp:** cơ sở kiểm giờ và bấm «Đã kiểm» nếu ghi danh còn dấu «Cần kiểm giờ» (bài DT17). Sau đó Hoàn học phí, Dừng học tính theo số mới.
- **Bạn xem ở đâu:** dòng thời gian của đơn đầu kỳ có dòng sửa (số cũ → số mới, lý do).
