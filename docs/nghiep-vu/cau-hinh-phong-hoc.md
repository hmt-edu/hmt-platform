# Cấu hình phòng học theo cơ sở và theo phòng (mig 1078, 24/12/2026)

Anh chốt 09:53 24/12 (Q-173, Q-174), Chat giao 09:56. Đây là phần cấu hình. Kiểm, tìm giờ và chặn lưu là mig 1082 (Code D), đọc qua các hàm dưới đây. Giao diện phòng học chưa làm (đang DỪNG chờ Chat).

**Theo cơ sở** (cột mới của `app.branch`, mọi ô để trống được):
- `min_group_size`: sĩ số tối thiểu lớp nhóm. Mỗi cơ sở một mức, không có mức chung (Q-173). Trống thì giao diện ghi «Chưa điền».
- `private_per_room_max`: số lớp riêng tối đa cùng lúc trong một phòng. Trống thì lấy tham số `room_private_max_default` (mặc định 4).
- `weekday_open` / `weekday_close` (Thứ 2 đến Thứ 6), `weekend_open` / `weekend_close` (Thứ 7, Chủ nhật): nhập đủ cả cặp hoặc để trống cả cặp; giờ mở phải trước giờ đóng.

**Theo phòng** (cột mới của `app.room`):
- `usage_code`: `NHOM` (lớp nhóm), `RIENG` (lớp riêng) hoặc `CA_HAI` (mặc định).
- `private_max`: không vượt mức cơ sở; trống thì theo mức cơ sở. Phòng chỉ lớp nhóm thì không nhận lớp riêng.
- `capacity` (số chỗ, cột có sẵn) để trống được (Q-174, Chat chốt 10:53 24/12): `app.save_room` (vá thân mig 225) và màn Cơ sở và phòng nhận ô trống, cột Sức chứa hiện «Chưa điền»; trống thì không tính lấp đầy ghế.

**Hàm:**
- `app.get_branch_room_rules(cơ sở)`: đọc, cần Quản trị · Xem.
- `app.save_branch_room_rules(cơ sở, dữ liệu)`, `app.save_room_usage(phòng, dữ liệu)`: ghi, cần Quản trị · Sửa. Ô trống nghĩa là xoá về «chưa điền». Mọi sửa đều ghi nhật ký.
- `app.branch_private_per_room_max(cơ sở)`, `app.room_private_max(phòng)`: mức có hiệu lực, cho mig 1082. Nếu mức cơ sở hạ xuống dưới mức đã lưu của phòng thì lấy số nhỏ hơn; số đã lưu không bị sửa ngầm.
- Mã lỗi: `HMT_CAU_HINH_SO_SAI`, `HMT_CAU_HINH_GIO_SAI`, `HMT_CAU_HINH_PHONG_SAI`.

**Kiểm thử:** `supabase/tests/database/1078_cau_hinh_phong_hoc.test.sql`.
