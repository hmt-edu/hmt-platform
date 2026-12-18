# Group By nhiều cấp, nhiều trường (mig 890)

Anh Trường chốt Q-13 (16:33 17/12/2026). Áp cho ba màn: Lead, Cơ hội, Phiếu Test. PR này chỉ làm cơ sở dữ liệu; bảng chọn (việc 6.2) và danh sách lồng (việc 6.3) làm ở hai PR sau.

## Luật
- Số cấp tối đa: tham số `list_group_by_max_levels` (mặc định 3, từ 1 đến 5, không ghi đè theo cơ sở). Vượt trần: lỗi `HMT_GROUP_BY_QUA_NHIEU_CAP`.
- Cấm nhóm theo `parent_name`, `parent_phone`, `student_name`: lỗi `HMT_GROUP_BY_TRUONG_CAM`.
- Không chọn trường, chọn trường lạ hoặc chọn trùng: lỗi `HMT_NHOM_SAI`.
- Quyền xem và phạm vi cơ sở giữ nguyên từng hàm (phần lọc không đổi).

## Hàm
| Hàm | Ghi chú |
|---|---|
| `app.opportunity_group_counts(p_filters, p_fields, p_date_levels)` | 14 trường nhóm thẳng + 2 trường ngày |
| `app.lead_group_counts(p_filters, p_fields, p_date_levels)` | cùng bộ trường với cơ hội |
| `app.student_test_group_counts(p_filters, p_fields)` | giữ bộ trường cũ; chỉ đổi số cấp |

Trường nhóm của Cơ hội và Lead: stage, substage, source_type, source, channel, study_mode, campaign, owner, supporter, branch, record_status, school, student_birth_year, need; trường ngày created_at, next_appointment_at.

Trường ngày nhận mức gom qua `p_date_levels`, ví dụ `{"created_at": "tuan"}`: `ngay` (YYYY-MM-DD), `tuan` (ngày thứ Hai đầu tuần), `thang` (YYYY-MM; thiếu thì thang). Giờ theo Asia/Ho_Chi_Minh. Phiếu Test có sẵn test_day, test_week, created_day.

## Kết quả
- `total`, `groups` giữ như cũ (mỗi dòng lá có k1, l1, k2, l2, count) và thêm `keys`, `labels` theo thứ tự trường truyền vào.
- `tree`: nhóm lồng đúng thứ tự trường; mỗi nút có `key`, `label`, `count` (cộng ở máy chủ), `children`. Chỗ rỗng gom vào nút «Chưa có» (key rỗng), xếp đầu.

Hàm trợ giúp nội bộ (không cấp cho giao diện): `assert_group_by_fields`, `group_key_values`, `group_date_key`, `group_date_label`, `group_label`, `group_tree_build`, `group_counts_result`.

## Bộ lọc dòng của nhóm (mig 891, việc 6.3a)
Danh sách lồng mở dòng của một nhóm lá bằng bộ lọc của cả đường nhóm. Sáu hàm `list_leads`, `list_opportunities`, `export_leads`, `export_opportunities`, `lead_board`, `opportunity_board` nhận thêm các khoá lọc (cùng một bộ lọc cho danh sách, xuất, bảng Kanban):

| Khoá | Ý nghĩa |
|---|---|
| `supporter_id` | người hỗ trợ (uuid) |
| `record_status` | mảng trạng thái bản ghi; vẫn bị chặn bởi luật ẩn bản đã gộp, thùng rác như cũ |
| `school`, `student_birth_year` | trường học, năm sinh của em đầu (như cột danh sách) |
| `need` | nhu cầu |
| `empty_fields` | mảng tên trường lấy giá trị trống: `substage`, `channel`, `study_mode`, `campaign`, `supporter`, `school`, `need`, `student_birth_year` (khớp nhóm «Chưa có» của hàm đếm) |

Không có bộ lọc theo tên phụ huynh, SĐT phụ huynh, tên học sinh. Phạm vi quyền và lọc cơ sở giữ nguyên từng dòng của bản trước (mig 863): mỗi hàm chỉ thêm khai báo biến và điều kiện lọc. Mig 890 sửa thêm: trường học, năm sinh của hàm đếm đọc từ em đầu (`lead_first`, `opp_first`), chỉ tính khi nhóm theo chúng.
