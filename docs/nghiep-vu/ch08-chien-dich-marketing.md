# CH-08 Chiến dịch marketing (migration 560, Code F)

Luật R-CRM-11 (anh Trường chốt 19/11/2026): mọi vai trò vào được cổng CRM đều xem và tạo được chiến dịch; không xoá, chỉ Ngừng. Bảng `app.campaign` (migration 24): tên (không trùng, không phân biệt hoa thường), ngày bắt đầu, ngày kết thúc (tuỳ chọn, kết thúc không trước bắt đầu), đang dùng hay ngừng. Chiến dịch gắn vào lead; chiến dịch Ngừng không chọn được cho lead mới.

| Hàm | Ai gọi | Làm gì |
|---|---|---|
| `app.list_campaigns(bộ lọc, số dòng, bỏ qua)` | mọi người dùng cổng CRM | `{total, rows[{id, name, starts_on, ends_on, is_active, lead_count, opportunity_count, enrolled_count, created_by_name, can_toggle}]}` (mig 1051, đếm như BC-02 bản mig 896: `opportunity_count` cơ hội NEW đang dùng của lead gắn, không đếm Renew; `enrolled_count` số lead có cơ hội gốc hoặc Renew ở L8, mỗi lead một lần); lọc `q` (tên), `status` (DANG_DUNG, NGUNG); phân trang máy chủ |
| `app.create_campaign(tên, bắt đầu, kết thúc)` | mọi người dùng cổng CRM | tạo chiến dịch; lỗi HMT_CHIEN_DICH_TEN, HMT_CHIEN_DICH_TRUNG, HMT_CHIEN_DICH_NGAY_SAI |
| `app.set_campaign_active(id, bật)` | Admin hoặc người tạo | Ngừng, Dùng lại |
| `app.update_campaign(id, tên, bắt đầu, kết thúc)` (mig 1051) | Admin hoặc người tạo | sửa tên và ngày chạy; lỗi như tạo, tên trùng tính với chiến dịch khác |

«Người dùng cổng CRM» = vai trò đang dùng có cổng `crm` (Admin, Trưởng cơ sở, Tuyển sinh, CSKH, Kế toán); giáo viên, trợ giảng, học sinh, phụ huynh không. Màn: `/crm/chien-dich` (Tuyển sinh › Chiến dịch, Soi UX 2 khung SOI2_TS08 23/12/2026; đường cũ `/crm/cau-hinh/chien-dich` chuyển hướng). Chờ Chat xác nhận: ai được Ngừng (đang là Admin hoặc người tạo).
