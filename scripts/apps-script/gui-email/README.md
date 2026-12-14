# Bộ gửi email đặt mật khẩu (Apps Script)

Thẻ A-1512-MAIL-GAS. Supabase gọi web app này để gửi email đặt mật khẩu (hạn mức email của Supabase quá thấp).

## Cài (anh Trường hoặc người được anh giao, trên trình duyệt, đúng tài khoản Google sẽ gửi thư)

1. Đăng nhập bằng địa chỉ email HMT (tên miền của trung tâm), KHÔNG dùng Gmail cá nhân. Tạo dự án Apps Script mới; dán `GuiEmail.gs`; bật «Hiện tệp kê khai appsscript.json» và dán `appsscript.json`.
2. Project Settings → Script Properties:
   - `HMT_MAIL_KEY`: chuỗi ngẫu nhiên dài ≥ 32 ký tự (khoá ký HMAC; cùng giá trị này dán vào secret của Edge Function, KHÔNG vào repo).
   - `HMT_NO_REPLY`: đặt `1` CHỈ khi tài khoản gửi là Google Workspace (thư «không trả lời»); Gmail thường thì để trống.
   - `HMT_LINK_PREFIXES`: tiền tố liên kết cho phép, cách nhau dấu phẩy (ví dụ địa chỉ trang đặt mật khẩu của HMT).
3. Deploy → Web app (Execute as: Me, Access: Anyone). Địa chỉ web app dán vào secret của Edge Function.
4. Thử thật chữ ký có dấu: Edge ký một `items_raw` có tên tiếng Việt (ví dụ «Nguyễn Văn Mẫu»), gửi tới địa chỉ thử của mình; kết quả phải `ok`, không `SIG`.
5. Đo hạn mức thật: chạy `Logger.log(MailApp.getRemainingDailyQuota())` một lần.

## Luật

- Mỗi lời gọi phải ký HMAC-SHA256 kèm thời gian (lệch quá 5 phút bị chặn) và nonce dùng một lần (phát lại bị chặn 10 phút). Thân: `{items_raw, expires_hours, ts, nonce, sig}`, `sig` = HMAC(khoá, ts.nonce.items_raw.expires_hours) dạng hex, `ts` là mili giây từ 1970, `items_raw` là chuỗi JSON của danh sách `{email, name, link}`.
- Không ký đúng thì không gửi gì (mã lỗi SIG). Liên kết phải thuộc tiền tố cho phép.
- Không ghi nội dung lời gọi vào nhật ký (chỉ số người, giờ, kết quả).
- Sửa mã: sửa file trong repo, rồi dán lại vào dự án (repo là nguồn).
