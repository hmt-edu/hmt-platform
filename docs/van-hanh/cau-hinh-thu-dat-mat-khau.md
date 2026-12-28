# Cấu hình gửi thư «đặt mật khẩu» cho bản chạy thật (cho anh Trường)

Viết 15/12/2026, thẻ C-1512-MAT-KHAU-APPS-SCRIPT bước 3. Dành cho cụm PR #1400 (hàng chờ thư), #1419 (Function gửi thư), #1420 (tạo/đặt lại/nạp nhân viên), #1415 (QT-03).
Khi cụm gộp: nhân viên, giáo viên, trợ giảng mới **không còn mật khẩu tạm**; mỗi người nhận một thư có liên kết đặt mật khẩu riêng. Học sinh, phụ huynh vẫn dùng mật khẩu ban đầu mặc định (#1429).

**Không dán khoá nào vào chat, thư hay repo.** Mỗi khoá dưới đây anh tự sinh, tự dán vào đúng chỗ trên trình duyệt.

## Thứ tự làm (đúng thứ tự, đừng đảo)

1. Deploy bản mới lên chạy thật như thường lệ (migration 880 và Function `send-account-link` lên cùng lúc). Lúc này **công tắc gửi thư còn TẮT** nên chưa có gì thay đổi với người dùng.
2. Làm các mục A → D bên dưới.
3. Mục F (bật công tắc), rồi mục E (thử bằng một nhân viên thử).

## A. Tạo bộ gửi thư bằng Google Apps Script (tài khoản Google của HMT)

Làm trên trình duyệt, đăng nhập bằng **email của HMT** (không dùng Gmail cá nhân, kẻo thư vào spam). Hướng dẫn đầy đủ: `scripts/apps-script/gui-email/README.md`. Tóm tắt:

1. Tạo dự án Apps Script mới, dán nội dung `GuiEmail.gs` và `appsscript.json` trong thư mục trên.
2. Project Settings → **Script Properties**, thêm:
   - `SECRET`: chuỗi ngẫu nhiên từ 32 ký tự trở lên. **Ghi lại, dùng lại ở mục C.**
   - `HMT_LINK_PREFIXES`: địa chỉ trang đặt mật khẩu của HMT, ví dụ `https://<miền chạy thật>/dat-mat-khau`.
   - `LINK_EXPIRES_HOURS`: `1` (khớp mục B).
   - `HMT_NO_REPLY`: `1` chỉ khi tài khoản là Google Workspace; Gmail thường thì bỏ trống.
3. Deploy → Web app: Execute as **Me**, Access **Anyone**. Chép **địa chỉ web app**.

## B. Hạn của liên kết trong Supabase hmt-prod

Tài khoản Supabase `[email chạy thật]` → project `hmt-prod` → Authentication → thời hạn mã email (OTP expiration): để **3600 giây (1 giờ)**. Số này phải khớp `LINK_EXPIRES_HOURS = 1` ở mục A, vì thư ghi hạn theo số đó. Muốn 24 giờ thì đổi cả hai chỗ (86400 và 24) và thêm secret `MAIL_LINK_EXPIRES_HOURS = 24` ở mục C.
Authentication → URL Configuration: miền chạy thật nên nằm trong danh sách địa chỉ chuyển hướng cho phép (suy ra từ cách Function ghép liên kết; nếu đã dùng cho đăng nhập thì thường đã có).

## C. Bốn secret của Function `send-account-link`

Supabase `hmt-prod` → Edge Functions → Secrets. Thêm:

| Tên | Giá trị |
|---|---|
| `APPS_SCRIPT_MAIL_URL` | địa chỉ web app ở mục A |
| `APPS_SCRIPT_MAIL_KEY` | đúng chuỗi `SECRET` ở mục A |
| `APP_BASE_URL` | miền ứng dụng chạy thật, ví dụ `https://<miền chạy thật>` |
| `EMAIL_OUTBOX_TOKEN` | một chuỗi ngẫu nhiên khác, từ 32 ký tự (dùng lại ở mục D) |

Workflow deploy hiện chỉ ghi các secret cũ (khoá máy chủ, Turnstile…) và không xoá secret khác (suy ra từ `deploy-staging.yml`), nên bốn secret này đặt tay một lần là còn.

## D. Cho lịch của hệ thống biết `EMAIL_OUTBOX_TOKEN`

Supabase hmt-prod → SQL Editor, chạy **một lần** (thay bằng đúng chuỗi `EMAIL_OUTBOX_TOKEN` ở mục C):

```sql
select app.email_outbox_set_token('<dán EMAIL_OUTBOX_TOKEN vào đây>');
```

Xong thì xoá nội dung ô SQL, đừng lưu thành truy vấn mẫu.

## F. Bật công tắc

Đăng nhập Admin → QT-09 Cài đặt tham số → «Địa chỉ Function gửi thư cấp tài khoản» (`email_outbox_url`): đổi `TAT` thành `https://<mã dự án hmt-prod>.supabase.co/functions/v1/send-account-link` (phải kết thúc đúng `/functions/v1/send-account-link`). Muốn tắt lại: gõ `TAT`.

## E. Thử với một nhân viên thử

Dùng email của chính anh hoặc email nội bộ HMT:
1. QT-03 → Tạo người dùng (nhân viên thử). Màn báo «đã xếp thư».
2. Chờ tối đa 10 phút (lịch chạy 10 phút một lần). Thư «đặt mật khẩu» đến hộp thư.
3. Bấm liên kết → đặt mật khẩu → đăng nhập được.
4. Mở nhật ký chạy của Apps Script: chỉ có số người và giờ, **không có mật khẩu hay liên kết**.

## Nếu có sự cố

- Thư không đến sau 10–20 phút: QT-03 mở người đó → bấm **Gửi lại**. Quá số lần thử (mặc định 5) thì dừng ở «Lỗi» chờ Admin bấm Gửi lại.
- Gõ `TAT` ở `email_outbox_url`: ngừng gửi; tạo nhân viên khi công tắc tắt sẽ không xếp thư (màn báo rõ).
- Hết hạn mức gửi thư trong ngày của Apps Script: Function báo riêng và chờ sang ngày sau; số thư mỗi lượt chỉnh ở `email_outbox_batch` (mặc định 20).

## Đã kiểm gì, chưa kiểm gì

- Đã đọc mã: tên secret (từ `send-account-link`), tên tham số và hàm `app.email_outbox_set_token` (migration 880), thuộc tính Apps Script (README bộ gửi thư).
- **Chưa kiểm trên staging hay bản thật**: gửi thư thật, miền chuyển hướng ở mục B, và việc deploy chạy thật có đưa Function lên chung với migration hay không (suy ra từ `dua-len-chay-that.md`).
