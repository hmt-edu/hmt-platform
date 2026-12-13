# Cổng Giáo viên: màn «Hỗ trợ» tìm, lọc, nhóm ở máy chủ (migration 762)

Nguồn: thẻ B-30-24 (Chat 30/11/2026 19:55; anh yêu cầu Filters, Group By, tìm kiếm cho Hỗ trợ, một thành phần danh sách dùng chung ở mọi màn /gv). Khung GV2-06. Code E dựng giao diện (E-30-18).
Luật: R-CS-10, AS-09 (phạm vi như migration 741, 750: giáo viên, trợ giảng thấy ticket mình tạo và ticket lớp mình ở cơ sở đang làm; Admin mọi ticket gắn lớp hoặc do giáo viên báo), R-GV-13 (không họ tên, SĐT phụ huynh), R-GV-25 (không mức nâng cấp, không ghi chú nội bộ, không ô xử lý khiếu nại; dòng dựng bằng `app.ticket_row`).

Hàm MỚI `app.teacher_ticket_list(p_limit, p_offset, p_class_id, p_filter, p_search, p_ticket_type, p_group_code, p_status_codes, p_priority_code, p_from, p_to, p_group_by)` → `{total, rows, status_counts, groups[{key, name, count}]}`. Cùng khuôn `app.teacher_class_tickets` (bản 750, không đổi, giao diện hiện tại vẫn gọi được).

| Tham số | Ý nghĩa |
|---|---|
| `p_filter` | Chip như 750: `DANG_MO`, `CHO_THONG_TIN`, `CHO_XAC_NHAN`. |
| `p_search` | Mã ticket, tiêu đề, tên học sinh; không dấu. Không tìm theo phụ huynh. |
| `p_ticket_type` | `GV`, `DN`, `KN`. |
| `p_group_code` | Mã nhóm (cha của nhóm con), ví dụ `GV_10` Buổi học. |
| `p_status_codes` | Mảng trạng thái (7 trạng thái ticket). |
| `p_priority_code` | `KHAN`, `CAO`, `THUONG`, `THAP`. |
| `p_class_id` | Lớp. |
| `p_from`, `p_to` | Ngày tạo (giờ Việt Nam), tính cả hai đầu. |
| `p_group_by` | `STATUS`, `GROUP`, `CLASS`, `PRIORITY`. Có nhóm thì dòng xếp theo nhóm rồi ngày tạo mới trước; `groups` có tên (trạng thái, mức theo danh mục; nhóm ticket; mã lớp) và số mỗi nhóm trên toàn tập đã lọc. |

- `status_counts` đếm sau mọi bộ lọc trừ chip và `p_status_codes` (chip, cột Kanban hiện số).
- Mỗi dòng như 750, thêm `category_code`, `class_id`, `group_key`.
- Phân trang: mặc định `list_page_size_default` (50), tối đa `list_page_size_max` (100).
- Lỗi: `HMT_KHONG_CO_QUYEN`, `HMT_THIEU_THONG_TIN` (chip không có), `HMT_THAM_SO_SAI` (loại, trạng thái, mức, cách nhóm không hợp lệ), phân hệ Aftersale chưa bật.

Hiệu năng: phạm vi của giáo viên là ticket một cơ sở (`ticket_branch_status_due_idx`) và lớp mình; tìm, lọc trên tập đó nên không thêm chỉ mục. Bài pgTAP `762` chèn 50.000 ticket giả ở cơ sở khác và in EXPLAIN (ANALYZE) vào log CI, có ca bắt buộc dùng chỉ mục.

Kiểm thử: `supabase/tests/database/762_gv_ho_tro_tim_loc_nhom.test.sql`.

## Sửa 14/12/2026 (migration 842)
`app.teacher_ticket_list`: giáo viên, trợ giảng **chỉ thấy yêu cầu do chính mình tạo** trong cùng cơ sở (anh Trường chốt 14/12 00:54, R-GV-25). Bỏ phạm vi «lớp của tôi» (764). Admin như cũ. `app.teacher_class_tickets` (tab «Yêu cầu» của lớp) đổi theo ở migration 848 (cũng chỉ yêu cầu do giáo viên tạo).
