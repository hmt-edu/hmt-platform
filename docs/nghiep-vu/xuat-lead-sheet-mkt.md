# Xuất lead sang Sheet «HMT · Lead MKT 2027» (migration 920, việc 15.4, Q-92)

Cơ sở không nhập tay vào Sheet (mặc định CS4) có tab «Lead MKT Tmm-yyyy · CS4 (tự động)», mỗi giờ được ghi đè từ hệ thống.

## Đường đi
Apps Script `dongBoCs4()` (`scripts/apps-script/lead-mkt/DongBoCs4.gs`) → Edge Function `sheet-export` (header `x-sheet-export-token`) → `app.export_marketing_leads(mã cơ sở, tháng)`.

## Hàm DB
- `app.export_marketing_leads(p_branch_code text, p_month date) → jsonb`: CHỈ `service_role` gọi được (vai trò đăng nhập nào cũng bị từ chối). Trả `{ branch_code, month 'YYYY-MM', columns[26], rows[[26 ô]] }`.
  - Cơ sở không có trong tham số `sheet_export_branches` (mặc định `CS4`, nhóm Quản trị) → trả `{ error: { code: HMT_SHEET_CO_SO_KHONG_DUOC_XUAT } }`; thiếu tháng → lỗi `HMT_DAU_VAO_SAI`.
  - Dòng = cơ hội mới (không tái tục) tạo trong tháng theo giờ Việt Nam, đang dùng, không mẫu, không nạp từ Sheet; xếp theo lúc tạo.
  - Lọc «không nạp từ Sheet» (`imported_at is null`) nghĩa là lead CS4 đã nạp từ Sheet năm 2026 không lên tab tự động. Đúng ý: tab tự động chạy từ tháng 01/2027 (Chat 18:41 21/12).
  - Thử trên staging (có dữ liệu CS4 thật): đặt `sheet_export_branches = CS5` trước khi đặt secret, không gọi CS4 (Ra soát 18:43 21/12).
  - Mỗi lần gọi ghi một dòng `app.sheet_export_log` (cả lần bị từ chối). Bảng bật RLS, không cấp cho vai trò đăng nhập.
- `app.sheet_lead_row(cơ hội)`, `app.sheet_lead_contacts(cơ hội)`: hàm con, không cấp cho ai.

## 26 cột (thứ tự khuôn «MẪU Lead MKT (chuẩn)»)
Mã lead (= mã cơ hội), Ngày giờ nhận (lúc tạo, giờ VN), Cơ sở, Source (loại nguồn), Channel (nguồn), Medium (kênh), Campaign, Họ tên PH, SĐT PH, Họ tên HS (em đầu), Khối (của học sinh, không có thì của phiếu test), Năm sinh HS, Trường, Phường/xã, Nhu cầu, Người phụ trách, Giai đoạn («mã · tên»), Nhóm con / Lý do («mã · tên»), Liên hệ lần 1–3 (ba lần ghi nhận liên hệ đầu tiên gắn cơ hội, chưa huỷ), Ngày hẹn test (phiếu đầu tiên chưa huỷ), Ngày test (phiếu Hoàn thành đầu tiên), Ngày chốt (đơn đầu tiên đã duyệt; không có thì ngày chốt đơn Sheet nếu L8D), Ghi chú (ghi chú thường mới nhất), Cảnh báo (để trống, Sheet tự tính). Chat chốt 18:21 21/12.

## Cài đặt (anh Trường làm trên trình duyệt)
1. Tạo khoá ngẫu nhiên dài, đặt secret `SHEET_EXPORT_TOKEN` cho Edge Function của môi trường (Supabase › Edge Functions › Secrets). Không gửi khoá qua thư, không ghi vào repo.
2. Trong file Sheet: Tiện ích mở rộng › Apps Script, dán `DongBoCs4.gs` cạnh `LeadMkt.gs` (bỏ bản giữ chỗ `dongBoCs4` trong `LeadMkt.gs`); Cài đặt dự án › Thuộc tính tập lệnh: `SHEET_EXPORT_URL`, `SHEET_EXPORT_TOKEN` (cùng khoá bước 1), tuỳ chọn `SHEET_EXPORT_CO_SO`.
3. Chạy `caiLichDongBoCs4()` một lần để đặt lịch mỗi giờ.

Kiểm thử: `supabase/tests/database/920_xuat_lead_cho_sheet.test.sql`, `supabase/functions/_shared/sheet-export-flow.test.ts`, `scripts/apps-script/lead-mkt/dong-bo-cs4.test.ts`.
