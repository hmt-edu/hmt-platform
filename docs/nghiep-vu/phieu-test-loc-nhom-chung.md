# Phiếu Test (TS-16): lọc và nhóm đủ trường (migration 773)

Thẻ B-30-90, Chat duyệt 16:57 01/12. Bổ sung cho các hàm phiếu ở mig 039.

## Hàm lọc dùng chung

`app.student_test_filtered(p_filters, p_scope, p_with_status)` là hàm nội bộ, giao diện không gọi thẳng được.
- Dùng chung cho `list_student_tests`, `student_test_board` (bỏ khoá status), `student_test_group_counts`, `export_student_tests`.
- Phạm vi do hàm gọi truyền vào: theo quyền Xem, riêng file xuất theo quyền Xuất.
- Khoá lọc cũ giữ nguyên nghĩa (bài pgTAP 031).

## Khoá lọc mới

| Khoá | Nghĩa |
| --- | --- |
| `grade[]` | Khối |
| `created_branch_id` | Cơ sở tạo phiếu |
| `created_by_id` | Người tạo |
| `exam_name` | Đúng tên đề (dùng khi mở một nhóm) |
| `exam_q` | Tên đề chứa chữ, không dấu, không phân biệt hoa thường |
| `suggested_level[]`, `suggested_framework[]` | Trình độ, phân loại đề xuất |
| `cancel_reason[]` | Lý do huỷ |
| `opp_stage[]`, `opp_substage[]` | Stage, Sub-stage của cơ hội gốc |
| `created_from`, `created_to` | Ngày tạo (`created_to` là mốc loại trừ) |

Không có lọc khoảng Điểm và Năm sinh: Chat 16:57 bỏ, vì khuôn danh sách chung chưa có kiểu lọc số.

## Khoá «để trống» (migration 774)

Mở nhóm «Chưa có» phải ra đúng các phiếu để trống trường đó (Chat 19:00). Mỗi trường một khoá riêng, giá trị `true`:
`grader_empty`, `room_empty`, `creator_empty`, `exam_empty` (null hoặc chuỗi rỗng), `suggested_level_empty`,
`suggested_framework_empty`, `cancel_reason_empty`, `opp_substage_empty` (Sub-stage của cơ hội gốc trống).

Dùng khoá riêng vì nhóm hai cấp ghép bộ lọc kiểu `{...cấp 1, ...cấp 2}`, nên một khoá mảng chung sẽ bị cấp sau ghi đè.

Nhóm «Đề test» gộp tên đề rỗng và null vào một nhóm «Chưa có». Bài pgTAP 774 kiểm số đếm của mọi nhóm, ở một cấp và hai cấp,
bằng đúng số dòng mở ra.

## Trường nhóm mới

Gồm `grade`, `branch` (cơ sở cơ hội), `created_branch`, `room`, `creator`, `exam`, `suggested_level`, `suggested_framework`, `cancel_reason`, `opp_stage`, `opp_substage`, `test_day`, `test_week`, `created_day`. Mig 899 thêm `test_at`, `created_at` có mức gom (xem `group-by-nhieu-cap.md`); giao diện dùng hai trường này thay ba trường ngày cũ.
- Ngày tính theo giờ Việt Nam, khoá dạng `YYYY-MM-DD`.
- Tuần lấy khoá là ngày thứ Hai.
- Nhãn ngày dạng «dd/mm/yyyy», nhãn tuần dạng «Tuần dd/mm – dd/mm/yyyy».

## Dòng danh sách và file xuất

- Dòng danh sách thêm `created_branch_code`, `suggested_level_code`, `suggested_framework_code`, `opportunity_stage_code`, `opportunity_substage_code`.
- File xuất thêm `created_branch`.

Kiểm thử: `supabase/tests/database/773_phieu_test_loc_nhom_chung.test.sql`, cộng bài 031 (khoá cũ).
