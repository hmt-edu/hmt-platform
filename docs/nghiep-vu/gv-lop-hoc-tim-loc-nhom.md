# Cổng Giáo viên: màn «Lớp học» tìm, lọc, nhóm ở máy chủ (migration 761)

Nguồn: thẻ B-30-23 (Chat 30/11/2026 19:42; anh yêu cầu màn Lớp học có khuôn chung: tìm kiếm, Filters, Group By, Favorites, chế độ Danh sách + Kanban). Khung GV2-05. Code E dựng giao diện (E-30-17).
Luật: R-GV-08 (chỉ lớp của chính giáo viên: có khung giờ hoặc buổi mình dạy chính, trợ giảng), R-GV-13 (không tiền, SĐT, phụ huynh).

`app.teacher_my_classes(p_include_ended, p_limit, p_offset, p_search, p_subject_code, p_grade_code, p_state, p_branch_id, p_group_by)` → `{total, groups[{key, name, count}], rows[...]}`

| Tham số mới (đều mặc định null) | Ý nghĩa |
|---|---|
| `p_search` | Tìm theo mã lớp và tên lớp (môn + khối, như «Toán K08»), không dấu, không phân biệt hoa thường. |
| `p_subject_code`, `p_grade_code`, `p_branch_id` | Lọc môn, khối, cơ sở (trong các lớp của chính mình). |
| `p_state` | `CHUA_KHAI_GIANG`, `DANG_HOC`, `DA_KET_THUC`. Có giá trị thì lọc đúng trạng thái đó (kể cả Đã kết thúc); không có thì như cũ (ẩn Đã kết thúc trừ khi `p_include_ended`). |
| `p_group_by` | `SUBJECT`, `GRADE`, `STATE`, `BRANCH`. Có nhóm thì dòng xếp theo nhóm rồi mã lớp, `groups` có số lớp mỗi nhóm trên toàn tập đã lọc (không theo trang). `STATE` không có `name` (giao diện đặt chữ Chưa khai giảng, Đang học, Đã kết thúc). |

- Mỗi dòng thêm `subject_code`, `grade_code`, `branch_id`, `group_key`; các khoá cũ giữ nguyên.
- `p_limit`, `p_offset` như cũ: mặc định `list_page_size_default` (50), tối đa `list_page_size_max` (100).
- Lỗi: `HMT_KHONG_CO_QUYEN` (không có Lớp · Xem), `HMT_THAM_SO_SAI` (trạng thái hoặc cách nhóm không hợp lệ).
- Không truyền tham số mới thì kết quả như bản 745 (thêm khoá, `groups` rỗng); giao diện hiện tại gọi bằng tham số có tên nên vẫn chạy.

Hiệu năng: tập lớp của một giáo viên nhỏ (hàng chục), lấy qua `class_slot_teacher_idx`, `class_slot_assistant_idx`, `class_session_teacher_idx`, `class_session_assistant_idx`; lọc, tìm, nhóm trên tập đó nên không thêm chỉ mục. Bài pgTAP `761` chèn 50.000 buổi giả của giáo viên khác và in EXPLAIN (ANALYZE) vào log CI, có ca bắt buộc dùng chỉ mục người dạy.

Kiểm thử: `supabase/tests/database/761_gv_lop_hoc_tim_loc_nhom.test.sql`.

## Trạng thái lớp chung với CRM (migration 1025, Code D 23/12/2026)

- Chat 09:16 (Code F thấy): cổng Giáo viên tính «Đang học» khi đã qua ngày khai giảng, CRM tính theo buổi đã dạy, nên một lớp hiện hai trạng thái khác nhau.
- `app.teacher_my_classes` (cột, lọc, nhóm theo trạng thái), `app.teacher_class_overview` (Chi tiết lớp) và ô «lớp đang học» của `app.teacher_classes_overview` dùng chung `app.class_operating_status` (mig 100, sửa 1020). Lớp chưa Đã duyệt: «Chưa khai giảng».
- Vá trên thân đang chạy, giữ vá 1014 (tìm theo mã lớp). Kiểm thử: `1025_gv_lop_trang_thai_chung_crm`.
