# Hiệu năng danh sách lane E (Kho việc #11, 19/11/2026)

Đo ở máy local sau `db:reset`, `db:seed-users`, `db:seed-lon` (25.000 lead, 20.000 cơ hội, 10.000 học sinh, 15.000 phiếu kiểm tra) và `db:seed-lon-lop-buoi` (6.666 ghi danh, 10.000 buổi). Dữ liệu giả; chạy hàm qua `rpc` với claims của vai trò thật (Sale cơ sở 1, CSKH cơ sở 1), RLS bật. Thời gian là một lần gọi, mặc định 50 dòng một trang.

| Danh sách (hàm) | Điều kiện | Thời gian |
|---|---|---|
| Lead (`list_leads`) | mặc định, 25.000 dòng | 131 ms |
| Lead | tìm theo SĐT | 29 ms |
| Lead | lọc Stage C1 (10.000 dòng) | 90 ms |
| Lead | đếm nhóm Group By Stage (`lead_group_counts`) | 44 ms |
| Cơ hội (`list_opportunities`) | mặc định, 10.000 dòng | 126 ms |
| Phiếu kiểm tra (`list_student_tests`) | mặc định, 10.000 dòng | 196 ms |
| Phiếu kiểm tra | lọc trạng thái Nháp | 21 ms |
| Ghi danh (`enrollment_list`) | mặc định, 6.666 dòng | 52 ms |
| Ghi danh | tìm | 62 ms |
| Buổi (`session_list`) | mặc định, 10.000 dòng | 11 ms |
| Buổi | lọc 7 ngày | 10 ms |

Kết luận: cả năm danh sách đều dưới 200 ms trên dữ liệu lớn (mục tiêu tham chiếu dưới 1 giây). Phân trang ở máy chủ: kích thước trang kẹp theo `list_page_size_default` và `list_page_size_max`; không tải cả bảng. Không thêm chỉ mục mới.

Chưa có kế hoạch thực thi (EXPLAIN) từng câu: Supabase local không cho nạp `auto_explain` với vai `authenticated`. Nếu cần, chạy `EXPLAIN (ANALYZE, BUFFERS)` trực tiếp trên câu lõi của hàm bằng quyền chủ DB.

## Sắp hết giờ: tham số, cờ, phạm vi tính một lần mỗi cơ sở (migration 1001, Soi UX Đào tạo dòng 71, 23/12/2026)
- `app.expiring_enrollment_rows` (lõi của `list_expiring_enrollments` và `expiring_group_counts`): CTE `br` tính `feature_enabled('SAP_HET_GIO')`, `in_my_branches` và ba tham số (`package_default_validity_months`, `upsale_hours_left_threshold`, `upsale_days_left_threshold`) một lần cho mỗi cơ sở. Trước đó mỗi ghi danh gọi lại từng hàm.
- Thân chép bản 865; luật, kết quả, quyền không đổi. Không thêm bảng, chỉ mục.
- Đo trên DB local, 900 ghi danh giả trong giao dịch huỷ: 250 ms còn 18,6 ms. So từng dòng với bản cũ: 0 dòng lệch.
- Kiểm thử: `supabase/tests/database/1001_sap_het_gio_tham_so_theo_co_so.test.sql`. Bài chép bản 865 thành hàm tạm và so từng dòng, có ghi đè ngưỡng theo cơ sở, cơ sở tắt cờ, phạm vi cơ sở.
