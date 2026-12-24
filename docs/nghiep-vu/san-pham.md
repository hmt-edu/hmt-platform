# Sản phẩm (trước gọi là «gói»): cấu trúc và dòng chứng từ (migration 674, 675)

Anh Trường chốt 26/11: giao diện gọi «Sản phẩm»; mã và tên chỉ để tìm; tên bảng, hàm trong cơ sở dữ liệu giữ `*package*`.

## Luật
- Mã chỉ cần đúng dạng chữ in và gạch nối, không trùng, không đổi; **không còn ép Loại-Môn-Khối**.
- Sản phẩm giờ học bắt buộc có môn, không bắt buộc khối. Dịch vụ, tài liệu không gắn môn, khối.
- Khối: `grade_codes` (danh mục `PRODUCT_GRADE`) và `grade_label`. Mã bắt đầu `Kxx` thuộc khối xx khi ghép lớp; có mã khác (Chuyên sâu, Toán tiếng Anh, SAT) thì không ràng khối. Các khối phải liền nhau.
- Loại lớp, môn, khối của sản phẩm không đổi sau khi tạo.
- Giờ mỗi tháng, sĩ số chuẩn, giờ mỗi buổi, buổi mỗi tuần, ghi chú là thông tin gợi ý, không tự điền vào đơn (R-TIEN-36).
- Dòng báo giá, đơn chụp môn và **khối đã chọn**; máy chủ kiểm khối nằm trong khối của sản phẩm; sản phẩm một khối thì tự điền. Đơn từ báo giá sao nguyên (R-TIEN-14).

## Hàm
| Hàm | Thay đổi |
|---|---|
| `app.save_sales_package` | nhận `grade_codes`, `grade_label`, `hours_per_month`, `standard_class_size`, `hours_per_session`, `sessions_per_week`, `note`; cách cũ `grade_from_code`/`grade_to_code` vẫn dùng được |
| `app.tg_sales_package_rules` | luật ở trên; mã lỗi mới `HMT_KHOI_KHONG_LIEN` |
| `app.product_base_grade` | mới: khối Kxx của một mã khối sản phẩm |
| `app.tg_sales_line_snapshot` | mới: chụp môn, khối; mã lỗi `HMT_KHOI_KHONG_THUOC_SAN_PHAM` |
| `app.save_quotation`, `app.order_write_priced_lines`, `app.order_add_priced_line`, `app.create_order_from_upsale_ticket` | nhận `grade_code` trên từng dòng |
| `app.list_sellable_packages` | trả thêm `grade_codes`, `grade_label`; trả mọi sản phẩm bán, sắp theo mã |

## Còn lại
Sản phẩm dải khối chưa bắt buộc chọn khối (giao diện cũ chưa gửi); bắt buộc khi giao diện mới có ô Khối.

## Báo trùng mã cũ của gói bán (migration 977, QT-L4, 22/12)
- `app.package_legacy_ref_taken(p_legacy_ref, p_exclude_id)`: gói KHÁC đang dùng mã cũ (Sheet) đang gõ, so không phân biệt hoa thường, bỏ khoảng trắng hai đầu; trả tối đa một gói (id, code, name). Chạy theo quyền người gọi: không có quyền xem Gói bán thì không thấy gì.
- Hộp Tạo gói và Sửa gói gọi hàm này khi gõ ô «Mã cũ (Sheet)», thấy trùng thì đổi câu dưới ô thành lời báo. Chỉ báo, không chặn lưu.
- Chỉ mục `sales_package_legacy_ref_idx` trên `lower(btrim(legacy_ref))`.
- Kiểm thử: `supabase/tests/database/977_goi_ban_trung_ma_cu.test.sql`.

## Danh sách Gói bán ở máy chủ: Group By, lọc Khối, sắp mã số tự nhiên (migration 1090)
Soi UX cau-hinh-quan-tri dòng 2 (CH-01); Chat cấp số 14:29 24/12. Kiểm thử: `1090_goi_ban_danh_sach_group_by.test.sql`.
- `app.list_sales_packages(p_filters, p_sort, p_limit, p_offset)` → `{ total, rows }`.
  - Bộ lọc: `q` (mã, tên, mã cũ), `status` (`active` / `inactive`), `type`, `subject`, `no_subject`, `grade`.
  - `grade`: mã khối sản phẩm (PRODUCT_GRADE) nằm trong `grade_codes` của gói.
  - Sắp: đang bán trước, rồi mã theo số tự nhiên (`app.natural_sort_key`: ANH-LC-4 trước ANH-LC-10).
  - `p_sort` bỏ qua: chỉ để khung mở nhóm Group By gọi được.
- `app.sales_package_group_counts(p_filters, p_fields)` → `{ total, groups: [{ k1, l1, k2, l2, count }] }`.
  - Trường: `type` (Loại gói), `subject` (Môn), `status` (Trạng thái); một hoặc hai cấp. Sai thì lỗi `HMT_NHOM_SAI`.
  - Nhãn theo danh mục, nhóm trống là «Chưa có»; thứ tự theo danh mục, Đang bán trước Ngừng.
- Hàm con: `app.sales_package_filtered(p_filters)` (bộ lọc dùng chung), `app.sales_package_group_label`, `app.sales_package_group_order`.
- **Quyền:** mọi hàm `security invoker`, nên đọc bảng theo RLS `sales_package_read` (Cấu hình bán hàng · Xem) như trước. Người không có quyền thấy danh sách rỗng.
- Giao diện: lọc nhanh Khối, Group By Loại gói, Môn, Trạng thái. Nhóm «Chưa có» môn mở bằng `no_subject`.

## Cột Khối theo danh sách khối của gói (migration 1092)
Chat 15:48 24/12: gói khối {6, 8} hiện «Khối 6 đến Khối 8» mà lọc Khối 7 không ra. Kiểm thử: `1092_goi_ban_tra_grade_codes.test.sql`.
- `app.list_sales_packages` (mig 1090) và `app.list_package_prices` (mig 75) trả thêm `grade_codes`. Vá trên thân đang chạy; lọc, sắp, quyền không đổi.
- Giao diện (`packageGradeText`):
  - các khối Kxx liền số: «Khối 6 đến Khối 8»; một khối: «Khối 6»;
  - rời nhau hoặc có khối đặc biệt (NC, Chuyên sâu, SAT): liệt kê «Khối 6, Khối 8, Khối 9NC, Chuyên sâu»;
  - không khối: «—».
  - Dùng ở cột Khối Gói bán, hồ sơ gói, nhóm Khối của Bảng giá.

## Bảng giá: lọc Khối theo danh sách khối của gói (migration 1094)
Chat 17:07 24/12. Kiểm thử: `1094_bang_gia_loc_khoi_grade_codes.test.sql`.
- `app.list_package_prices` và `app.package_ids_for_filter` («Chọn tất cả theo bộ lọc») lọc Khối bằng `grade = any(grade_codes)`, như Gói bán. Gói {6, 8} ra khi lọc Khối 6 hoặc Khối 8.
- Ô chọn Khối ở Bảng giá và hộp Thêm bảng giá mới lấy danh mục khối sản phẩm (PRODUCT_GRADE).
