# R-GV-13: người dùng không đọc thẳng mã cũ, chữ tìm của học sinh, lớp, ghi danh (migration 1012, 23/12/2026)

Tiếp theo migration 1011 (xem `ra-soat-r-gv-13.md` mục 4). Mã cũ (`legacy_ref`) nạp từ Sheet chứa SĐT phụ huynh, và `search_text` gộp mã cũ. Giáo viên đọc thẳng `app.student`, `app.class`, `app.enrollment` qua API (RLS cho em, lớp được phân công) vẫn lấy được hai cột này. Chat chọn hướng (a) lúc 04:06.

## Hàm

| Hàm | Ai gọi | Làm gì |
|---|---|---|
| `app.search_match_student_ids(p_q text)` | `app.search_records` (người dùng đăng nhập) | security definer. Trả id học sinh khớp chữ tìm (đã `fold_text`), lọc phạm vi y chính sách `student_read`. Phạm vi `DUOC_PHAN_CONG` khớp mã, tên, trường, không khớp mã cũ. |
| `app.search_match_class_ids(p_q text)` | `app.search_records` | Như trên cho lớp, lọc y `class_read`. Phạm vi `DUOC_PHAN_CONG` chỉ khớp mã lớp. |
| `app.enrollment_legacy_hold_from(p_ids uuid[])` | Hồ sơ ghi danh, Học sinh của lớp, hộp phiếu nghiệp vụ (`useLegacyHoldFrom.ts`) | security definer. Ghi danh Bảo lưu theo dữ liệu cũ (`enrollment_is_legacy_hold`, mig 990) trong danh sách id của trang, kèm `legacy_hold_from`. Phạm vi y `enrollment_read`. Tối đa `list_page_size_max` id. Thay chỗ giao diện lọc thẳng `legacy_ref is not null` (Tester 06:13). |
| `app.search_records(p_query text)` | Ô tìm chung (`GlobalSearch.tsx`) | Vẫn chạy bằng quyền người gọi (RLS tám bảng lo phạm vi). Hai nhánh học sinh, lớp lọc bằng hai hàm trên thay cho đọc thẳng `search_text`. Sửa thẳng trên thân đang chạy, mỗi chỗ thay khớp đúng một lần. |

## Quyền đọc theo cột

- `authenticated` đọc thẳng được mọi cột của ba bảng, trừ `legacy_ref` và `search_text` (cách của migration 763 với `app.session_attendance`).
- **Thêm cột mới vào `app.student`, `app.class`, `app.enrollment`:** cấp quyền đọc cột đó cho `authenticated`. Bài 1012 có ca canh, quên cấp thì đỏ.
- Bài pgTAP soát kết quả nạp bằng `legacy_ref` (đọc khi đang mang vai `authenticated`) thêm một câu trước lần `set local role authenticated` đầu tiên: `grant select (legacy_ref, search_text) on app.student, app.class, app.enrollment to authenticated;`. Câu này chạy trong giao dịch của bài, rollback là mất. 22 bài nạp, lớp đã thêm câu này ở migration 1012.

## Đã dò trước khi thu quyền (Code F đọc chéo 04:35)

- Hàm không definer duy nhất người dùng gọi được mà đọc hai cột là `search_records`.
- `legacy_fp_*`, `assert_class_curriculum`, `*_search_text` chỉ chạy trong hàm definer hoặc trigger. `authenticated` không có quyền ghi thẳng bảng `app` nào.
- Không chính sách RLS, view nào đọc hai cột.
- Giao diện chỉ đọc thẳng `enrollment` ở 3 chỗ. Bản đầu chỉ dò cột trong `select` nên sót `useLegacyHoldFrom.ts` lọc `.not('legacy_ref', 'is', null)`. Dò lại 06:2x cả lọc (`.eq`, `.not`, `.or`, `.ilike`, `.order`), nhúng, `.from()` bằng biến, Edge Function: không còn chỗ nào.

Bài kiểm: `supabase/tests/database/1012_doc_thang_bang_khong_ra_ma_cu.test.sql`.

## Mig 1115: máy chủ che mã cũ với người không phải Quản trị (Chat 18:33 25/12/2026)

Lỗi Tester 17:58: `list_students` trả mã cũ đầy đủ («SĐT|họ tên|ngày sinh») cho Sale; trước đó chỉ giao diện che. Luật 5.6 đòi máy chủ phải che.

- **Hàm che dùng chung:** `app.legacy_ref_for_viewer(mã cũ)`. Người có ADMIN · Xem thấy đủ mã. Người khác chỉ thấy phần mã an toàn theo `app.legacy_ref_safe`, cùng quy tắc `maCuHienThi` ở `src/lib/maCu.ts`. Mã có SĐT, tên, ngày thì trống; lớp riêng chỉ còn «LR»; mã lớp chung như «8H2» giữ nguyên.
- **Áp cho:**
  - học sinh: `list_students`, `get_student_record`;
  - lớp: `list_classes`, `get_class_record`;
  - ghi danh: `enrollment_record` (Quản trị nay thấy đủ);
  - hàm trả cả dòng: `get_lead`, `get_opportunity`, `get_order`, `get_quotation`, `get_student_test`.
- **Phiếu kiểm tra:** thu quyền đọc thẳng `legacy_ref`, `search_text` của `app.student_test`, vì giáo viên và trợ giảng (Được phân công) đọc thẳng được bảng này. Thêm cột mới vào bảng thì phải cấp quyền đọc theo cột, như student, class, enrollment.
- **Hồ sơ ghi danh trả thêm `is_imported`** (ghi danh nạp từ dữ liệu cũ). Nút «Sửa tiền đầu kỳ» của Kế toán dựa vào cờ này, không dựa vào mã cũ khác rỗng, vì mã đã che có thể trống (Code D 18:36).
- **Lưu lớp, tạo lớp** (Chat 19:25): chỉ người có ADMIN · Xem ghi được mã cũ của lớp. `save_class_info` bỏ qua `legacy_ref` của người khác, giữ mã đang có; `create_class` để trống. Lý do: mã cũ là khoá nạp lại, mà ô Mã cũ của người không phải Quản trị đọc bản đã che.
- **Không đổi:**
  - Tìm theo mã cũ: giáo viên đã bị chặn (mig 1002, 1011). Các hàm tìm khác chỉ nhận phạm vi Toàn hệ thống hoặc Cơ sở.
  - Hàm nạp, hàm đối của Quản trị, khoá chống trùng.
- **Còn đọc thẳng được** (vai đó vốn đã xem được SĐT trên chính bản ghi, chưa thu): `parent`, `lead`, `opportunity`, `sales_order`, `receipt`, `quotation` `.legacy_ref`; `legacy_enrollment_check`, `legacy_attendance_record`, `legacy_session_record` (vai có Điểm danh · Duyệt).
- **Kiểm thử:** `supabase/tests/database/1115_che_ma_cu_may_chu.test.sql`.
