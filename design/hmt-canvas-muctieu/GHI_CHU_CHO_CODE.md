# HMT Mục tiêu tháng (Cấu hình › Mục tiêu tháng)

Canvas: «HMT Mục tiêu tháng», https://claude.ai/artifact/QscdSdFMUdnfRe477SmfCv. Anh Trường OK đăng 21/12/2026 15:06 (Q-66, Q-89).

## Nội dung gói
- `MT01_nhap.dc.html`: tháng đã có mục tiêu, đang nhập và sửa.
- `MT02_chua_nhap.dc.html`: tháng chưa có mục tiêu (màn trống, nút Chép từ tháng trước, Nhập từ đầu).
- `canvas.json`: vị trí khung trên canvas.
- Kịch bản sử dụng: `HOP-THU/KICH-BAN-MT.md` của repo điều phối (tóm tắt ở dưới).

## Luật đã chốt cho đội code
- Trưởng cơ sở nhập mục tiêu từng nhân viên Tuyển sinh và Chăm sóc khách hàng của cơ sở mình × 3 loại: HS mới, DS mới, DS tái tục. Ban giám đốc, Admin chọn cơ sở ở góc trên. Nhân viên không vào màn này.
- Màn mở sẵn tháng kế tiếp. Tổng cơ sở tự cộng ngay khi sửa. Cột «Tháng trước đã đạt» chỉ để tham khảo, không sửa.
- Lưu bằng `app.save_sales_targets` (mig 911); mỗi lần lưu ghi Lịch sử thay đổi (ai, lúc nào, số cũ → số mới).
- Số ≥ 0; ô trống tính 0; tiền theo đồng, dấu chấm ngăn hàng nghìn.
- Tháng đã qua vẫn sửa được, kèm cảnh báo «Tháng đã kết thúc, sửa sẽ đổi % đạt trên báo cáo».
- Rời trang khi còn thay đổi chưa lưu thì hỏi xác nhận (khuôn CHUNG-26).
- Số trong khung là minh hoạ, không chép vào code hay test.
