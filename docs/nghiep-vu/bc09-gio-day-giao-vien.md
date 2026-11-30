# BC-09 Giờ dạy giáo viên, phần đọc (migration 555, Code F)

`app.report_teaching_hours(tháng, cơ sở, số dòng, bỏ qua)` → `{month, total, totals{hours, teachers, assistants, by_type}, rows[{user_id, code, name, role, branch_code, hours, by_type{CHINH, CUNG_CO, HOC_BU, BO_TRO}}]}`.
Quyền Báo cáo · Xem (Kế toán, Admin toàn hệ thống; Trưởng cơ sở chỉ cơ sở mình). Phân trang ở máy chủ, xếp theo mã người dùng.
Luật R-GV-14: buổi Done, mọi loại buổi (gồm Học bổ trợ, R-BUOI-05), theo thời lượng buổi, tính cho người dạy thật (giáo viên và trợ giảng); huỷ (kể cả có tính phí) không tính; tháng theo ngày buổi diễn ra.

## Buổi Kiểm tra (30/11 anh chốt: tính giờ dạy như buổi thường)

Gồm ba mã loại buổi `KIEM_TRA`, `KT_GIUA_KY`, `KT_CUOI_KY` (migration 103, 305). Hiện trạng đọc từ mã trên main ngày 30/11, chưa chạy thử trên dữ liệu:

| Chỗ | Tổng giờ | Tách theo loại |
| --- | --- | --- |
| `app.teacher_my_hours` (migration 138), màn Giờ dạy của giáo viên | có tính | có: liệt kê mọi loại buổi có trong tháng |
| `app.report_teaching_hours` (555), màn BC-09 | có tính | **thiếu**: `by_type` chỉ có `CHINH`, `CUNG_CO`, `HOC_BU`, `BO_TRO` |
| `app.close_teaching_hours_month`, `app.teaching_hours_view` (619) | tháng đã chốt giữ tổng chụp lúc chốt, có tính | **thiếu** như trên, cả trong ảnh chụp |

Hệ quả: tháng có buổi Kiểm tra thì cột tổng của BC-09 lớn hơn tổng bốn cột loại buổi. Việc còn lại (chưa làm): thêm phần tách «Kiểm tra» vào hai hàm báo cáo và màn BC-09, thêm bài pgTAP có buổi Kiểm tra (bài 555, 619 chưa có).
**Chưa làm: «Chốt tháng»** (chốt cả hệ thống một lần, khoá, không mở lại, không chốt tháng chưa kết thúc; anh Trường chốt 18/11). Cần bảng chốt và hàm riêng; làm ở PR sau khi Chat giao thẻ.
Hiệu năng: dùng `class_session_date_idx`; 150.000 buổi, 15.000 buổi trong tháng: 100 ms.
