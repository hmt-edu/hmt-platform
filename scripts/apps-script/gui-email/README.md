# Bộ gửi email đặt mật khẩu (Apps Script)

Thẻ A-1512-MAIL-GAS. Supabase gọi web app này để gửi email đặt mật khẩu (hạn mức email của Supabase quá thấp).

## Cài (anh Trường hoặc người được anh giao, trên trình duyệt, đúng tài khoản Google sẽ gửi thư)

1. Đăng nhập bằng địa chỉ email HMT (tên miền của trung tâm), KHÔNG dùng Gmail cá nhân. Tạo dự án Apps Script mới; dán `GuiEmail.gs`; bật «Hiện tệp kê khai appsscript.json» và dán `appsscript.json`.
2. Project Settings → Script Properties:
   - `SECRET`: chuỗi ngẫu nhiên dài ≥ 32 ký tự (khoá bí mật; cùng giá trị này dán vào secret của Edge Function, KHÔNG vào repo).
   - `LINK_EXPIRES_HOURS` (tuỳ chọn, mặc định 24): số giờ ghi trong thư cho hạn liên kết (phải khớp hạn token thật của Supabase).
   - `HMT_NO_REPLY`: đặt `1` CHỈ khi tài khoản gửi là Google Workspace (thư «không trả lời»); Gmail thường thì để trống.
   - `HMT_LINK_PREFIXES`: tiền tố liên kết cho phép, cách nhau dấu phẩy (ví dụ địa chỉ trang đặt mật khẩu của HMT).
3. Deploy → Web app (Execute as: Me, Access: Anyone). Địa chỉ web app dán vào secret của Edge Function.
4. Thử thật: Edge gửi một lô có tên tiếng Việt (ví dụ «Nguyễn Văn Mẫu») tới địa chỉ thử của mình; kết quả phải `ok`, thư đến đúng.
5. Đo hạn mức thật: chạy `Logger.log(MailApp.getRemainingDailyQuota())` một lần.

## Luật

- Thân lời gọi chính thức (Chat chốt 03:20): `{items_raw, expires_hours, ts, nonce, sig}`; `items_raw` là chuỗi JSON của `[{to, name, link, kind}]` (`kind` là `MOI` hoặc `DAT_LAI`); `sig` = hex HMAC-SHA256(`SECRET`, `ts.nonce.items_raw.expires_hours`); `ts` mili giây, lệch >5 phút bị chặn; `nonce` dùng một lần. Sai thì không gửi gì (mã lỗi KEY).
- Cách đơn giản `{secret, items}` chỉ nhận khi Script Property `ALLOW_SIMPLE_SECRET=1` (mặc định TẮT, không chống phát lại). Liên kết phải thuộc tiền tố cho phép.
- Không ghi nội dung lời gọi vào nhật ký (chỉ số người, giờ, kết quả).
- Sửa mã: sửa file trong repo, rồi dán lại vào dự án (repo là nguồn).
