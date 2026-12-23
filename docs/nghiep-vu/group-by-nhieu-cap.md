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
| `app.student_test_group_counts(p_filters, p_fields, p_date_levels)` | bộ trường riêng của phiếu; mig 899 thêm mức gom cho `test_at`, `created_at` |

Trường nhóm của Cơ hội và Lead: stage, substage, source_type, source, channel, study_mode, campaign, owner, supporter, branch, record_status, school, student_birth_year, need; trường ngày created_at, next_appointment_at.

Trường ngày nhận mức gom qua `p_date_levels`, ví dụ `{"created_at": "tuan"}`: `ngay` (YYYY-MM-DD), `tuan` (ngày thứ Hai đầu tuần), `thang` (YYYY-MM; thiếu thì thang). Giờ theo Asia/Ho_Chi_Minh. Phiếu Test (mig 899): `test_at` (ngày giờ test), `created_at` nhận mức ngày, tuần, tháng, quý, năm; ba trường cũ `test_day`, `test_week`, `created_day` vẫn gọi được, giao diện không còn dùng.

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

## Lọc và nhóm cơ hội đủ trường (mig 893, việc 7.2b)
Chỉ Cơ hội (Lead để mig 897). Đề bài: `HOP-THU/DE-XUAT-CO-HOI-18-12.md`.

- **Hai cột mốc mới** của `app.opportunity`: `stage_changed_at` (lúc chuyển giai đoạn gần nhất; trigger `opportunity_stage_changed` giữ; chưa chuyển lần nào = ngày tạo) và `last_activity_at` (muộn nhất của ngày tạo, lúc Hoàn thành lịch hẹn, lúc tạo ghi chú đang dùng; lịch hẹn Huỷ, Chưa làm và ghi chú đã huỷ không tính; trigger trên `app.appointment`, `app.note` gọi `app.refresh_opportunity_last_activity`). Điền bù từ `audit_log`, không có thì = ngày tạo.
- **Hàm lọc dùng chung** `app.opp_extra_match(cơ hội, bộ lọc)`, gọi từ `list_opportunities`, `export_opportunities`, `opportunity_board`, `opportunity_group_counts`. Khoá mốc (từ ≤ x < đến): `assigned_*`, `updated_*`, `stage_changed_*`, `last_activity_*`, `order_closed_*` (ngày chốt đơn Sheet), `test_*` (phiếu test mới nhất chưa huỷ), `birth_*`. Khoá khác: `birth_year_from/to`, `school_q`, `need_q`, `goal_q`, `self_rating_q` (chứa chữ, không phân biệt dấu), `self_rating`, `skip_reason[]`, `test_status[]`, `test_level[]`, `info_missing`, `origin[]` (DIRECT, LEAD); `empty_fields` thêm `self_rating`, `skip_reason`, `goal`, `birth_date`, `order_closed`, `test_at`, `test_status`, `test_level`.
- **Group By thêm:** `self_rating`, `skip_reason`, `origin`, `info_missing`, `assigned_at`, `updated_at`, `stage_changed_at`, `last_activity_at`, `external_order_closed_on`, `test_at`, `test_status`, `test_level`. Trường ngày có mức ngày, tuần, tháng, quý (`YYYY-Qn`), năm (`YYYY`); mặc định tháng. Mức quý, năm dùng chung cho Lead, Phiếu test.
- `opportunity_group_counts` nay áp cả bộ lọc dòng nhóm của mig 891 (người hỗ trợ, trạng thái bản ghi, trường, năm sinh, nhu cầu, «Chưa có»).
- Vẫn cấm lọc, nhóm theo tên phụ huynh, SĐT, tên học sinh (`HMT_GROUP_BY_TRUONG_CAM`).
- Kiểm thử: `supabase/tests/database/893_loc_nhom_co_hoi_du_truong.test.sql`.

## Lọc theo Sale phụ trách, Sale hỗ trợ (mig 900)
Anh Trường chốt 19/12/2026. Áp cho lọc nâng cao của Cơ hội và Lead, chọn nhiều người.

- Tám hàm danh sách, xuất, bảng, đếm nhóm của Lead và Cơ hội nhận thêm `owner_ids[]`, `supporter_ids[]` (nhiều người là HOẶC) và `supporter_none` («Chưa giao», HOẶC với `supporter_ids`). `owner_id`, `supporter_id` (một người, dùng khi mở nhóm) giữ nguyên và ghép VÀ.
- Không có «Chưa giao» cho Sale phụ trách: cột này bắt buộc ở cả hai bảng.
- `app.list_record_staff(loại)`: người đang phụ trách hoặc hỗ trợ ít nhất một bản ghi trong phạm vi được xem, gồm cả tài khoản đã khoá. Cần quyền Xem của loại đó, không cần quyền Giao việc.
- Kiểm thử: `supabase/tests/database/900_loc_theo_sale.test.sql`.
