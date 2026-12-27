# Khách hàng: hàm đọc cho KH-01, KH-02, KH-04, KH-05 (migration 117)

Làm bởi Code 2, 11/11/2026. Chỉ đọc, không có Tạo tay (R-CRM-27). Sửa (KH-03, KH-06), Gộp (KH-07), Xuất CSV (R-CRM-29), ticket, tài khoản học tập: để sau 17/11.

| Hàm                                              | Ai (quyền)                                        | Việc                                                                                                                                      |
| ------------------------------------------------ | ------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------- |
| `list_parents(bộ lọc, sắp xếp, limit, offset)`   | Phụ huynh · Xem (phạm vi Toàn hệ thống hoặc Cơ sở, mig 573)                                   | KH-01: tìm theo tên, SĐT, mã; lọc tình trạng (có con đang học), cơ sở tiếp nhận; số con; đang học tại                                      |
| `get_parent_record(phụ huynh)`                   | Phụ huynh · Xem (phạm vi Toàn hệ thống hoặc Cơ sở, mig 573)                                   | KH-02: thông tin, các con, 50 đơn hàng và 50 phiếu thu mới nhất, số đếm cho nút liên kết. Đơn, phiếu thu và số đếm của chúng chỉ gồm phần người gọi được xem (mig 684)                                                   |
| `list_students(bộ lọc, sắp xếp, limit, offset)`  | Học sinh · Xem                                    | KH-04: tìm theo tên, mã, mã cũ; lọc tình trạng, cơ sở, khối; lớp đang học; SĐT phụ huynh                                                   |
| `get_student_record(học sinh)`                   | Học sinh · Xem                                    | KH-05: thông tin, ghi danh và lớp, tổng kết điểm danh, 20 buổi gần nhất, điểm kiểm tra (chỉ bài em Đã làm, R-GV-04), phiếu kiểm tra đầu vào                             |
| `student_status(học sinh)`                       | nội bộ                                            | Tình trạng tính từ ghi danh: Đang học, Bảo lưu, Dừng, Tiềm năng (S02-TT-HS)                                                                |

Phạm vi: vai trò CRM có Học sinh · Xem toàn hệ thống; giáo viên và trợ giảng (phạm vi được phân công) chỉ thấy học sinh trong lớp của mình và **không thấy số điện thoại phụ huynh** (R-GV-13).
Tình trạng học sinh (**quy tắc hiển thị tạm, chưa vào luật**): 1) có ghi danh Chờ xếp lớp, Đã xếp lớp hoặc Đang học → Đang học; 2) không thuộc (1) và có ghi danh Bảo lưu → Bảo lưu; 3) không thuộc (1), (2) và có ghi danh bất kỳ (Hoàn thành, Chuyển lớp, Dừng, Hoàn phí) → Dừng học; 4) chưa có ghi danh → Tiềm năng. "Có con đang học" của phụ huynh dùng cùng nhóm (1).

## Mig 981: ô đếm Cơ hội, Điểm gần nhất (Soi UX Khách hàng dòng 11, Chat 21:20 22/12)
- `app.get_student_record` (chép bản 950): `counts.opportunities` = số cơ hội gắn em (qua `prospect_student`) mà người xem thấy được (`app.can_see_note_target`); `last_opportunity_id` để ô đếm «Cơ hội» mở thẳng cơ hội gần nhất.
- `app.student_summary_base` (chép bản 906): `last_score` lấy điểm mới nhất trong bài kiểm tra trong lớp (chỉ bài Đã làm, R-GV-04) và điểm phiếu test; thêm `source` (`EXAM`, `TEST`), giao diện ghi «Bài kiểm tra» hoặc «Bài test».
- `app.student_summary_base` (mig 1121, vá trên thân đang chạy): thêm `expiring_hours`, là giờ còn ít nhất trong các ghi danh Hết giờ hoặc Sắp hết giờ (`app.record_expiring`, chỉ lớp ở cơ sở người xem thấy). Nhãn «Sắp hết giờ · N giờ» ghi số này; `hours_left` (ô «Giờ còn lại») vẫn là tổng. Thêm `hours_check`: em có ghi danh mang dấu «Cần kiểm giờ» (Q-192) ở cơ sở người xem thấy; phạm vi được phân công luôn false. Thẻ hiện cờ «Cần kiểm giờ», bấm mở tab Học tập.
- Cột Khối của danh sách Học sinh (dòng 10) đã do mig 950 tính từ năm sinh (Q-124).

## Cờ «Chờ xếp lớp» ở danh sách (migration 975, Soi UX 22/12 KH-L1)
- `app.list_students`, `app.list_parents` trả thêm `waiting_class` (có ghi danh Chờ xếp lớp, R-GD-05). Giao diện ghi «Chờ xếp lớp» ở ô «Đang học tại», «Lớp» khi chưa có lớp, thay «—». Tình trạng học sinh (`app.student_status`) chưa đổi.
- Kiểm thử: `supabase/tests/database/975_kh_cho_xep_lop.test.sql`, Vitest `choXepLop.test.tsx`.

- Mig 996 (soi UX Khách hàng dòng 3, KH-01): `list_parents`, `parent_group_counts` thêm khoá lọc `balance_sign` (NO còn nợ, THUA thu thừa; tổng sổ số dư khách hàng; cần quyền Phiếu thu · Xem, không có thì HMT_KHONG_CO_QUYEN) và `last_contact_before` (ngày: không có lần liên hệ chưa huỷ trên hồ sơ phụ huynh hay hồ sơ con từ ngày đó, giờ Hà Nội; gồm cả chưa liên hệ lần nào). Điều kiện chung ở `app.parent_extra_match` (không cấp cho người dùng). Giao diện: lọc nâng cao «Số dư» (chỉ hiện khi xem được Phiếu thu), «Lần liên hệ cuối» đến ngày.
- Mig 1018 (sau #1718): `list_parents`, `parent_group_counts` tìm được SĐT gõ có dấu cách, chấm, gạch, ngoặc («0912 345 678»): chữ tìm chỉ gồm chữ số và các dấu đó thì so thêm phần chữ số với `search_text` (có SĐT 1, SĐT 2), dùng `app.search_phone_digits` (mig 1007). Vá trên thân đang chạy, mỗi hàm một chỗ; số đếm Group By khớp danh sách.
- Mig 1024 (Soi UX Khách hàng vòng hai, dữ liệu thật: tên phụ huynh thường chỉ là «Ms Hương»): `list_parents` trả thêm `children_names` (tên các con đang dùng hồ sơ, theo mã HS; cột «Các con» ở KH-01). `list_parents`, `parent_group_counts` tìm được phụ huynh theo **tên con** (con đang dùng hồ sơ; chỉ khớp họ tên, không khớp trường, mã cũ của em), dùng `student_search_idx` rồi lọc lại đúng họ tên. Vá trên thân đang chạy (giữ chỗ vá 1018); quyền không đổi; số đếm Group By khớp danh sách.

## Tìm học sinh bằng SĐT phụ huynh (migration 1007, Ra soát 23/12)
- `app.list_students`, `app.student_group_counts`: ô tìm khớp thêm SĐT 1, SĐT 2 của phụ huynh gắn với em, qua `parent.search_text` (chỉ mục trigram có sẵn). Trước đây chỉ khớp `student.search_text` (mã, tên, trường, mã cũ), nên chỉ em có mã cũ chứa SĐT mới tìm ra.
- `app.search_phone_digits(chữ tìm)`: chữ chỉ gồm chữ số và dấu cách, chấm, gạch, ngoặc thì trả riêng chữ số («0912 345 678» → «0912345678»), chữ khác trả null. Chỉ hàm danh sách gọi.
- Chỉ chữ tìm dạng số mới tìm qua phụ huynh: gõ tên phụ huynh không ra con.
- Giáo viên, trợ giảng (phạm vi Được phân công) không tìm theo SĐT phụ huynh (R-GV-13).
- Kiểm thử: `supabase/tests/database/1007_hoc_sinh_tim_sdt_phu_huynh.test.sql`.

## Em học hai cơ sở (migration 1109, Q-198, anh OK 15:14 25/12)
- Hai hàm kiểm (chỉ trả kết quả cho nhân sự, `app.is_staff`): `app.studying_student_ids(mảng cơ sở, chỉ còn hiệu lực)` trả tập id em có ghi danh ở các cơ sở đó (danh sách, đếm nhóm, ô tìm, RLS dùng dạng `s.id in (select …)`, tính một lần mỗi câu); `app.student_studying_in(học sinh, mảng cơ sở, chỉ còn hiệu lực)` cho một em (mở hồ sơ). Còn hiệu lực = Chờ xếp lớp, Đã xếp lớp, Đang học, Bảo lưu.
- EXPLAIN trên 1.550 em giả, vai Trưởng cơ sở: `1109_explain_hoc_hai_co_so.test.sql` in vào log CI.
- Phạm vi Cơ sở (STUDENT · XEM = CO_SO): `app.list_students`, `app.student_group_counts`, `app.search_match_student_ids` thêm em có ghi danh **còn hiệu lực** ở cơ sở mình; bộ lọc «cơ sở X» (cả Admin) tính cả em đang học ở X.
- Mở hồ sơ (`app.get_student_record`, `app.student_summary_base`, `app.can_see_note_target` loại STUDENT, `app.student_legacy_attendance`, `app.student_legacy_attendance_tab`, RLS `student_read`, `legacy_attendance_history_read`): thêm em có ghi danh **bất kỳ tình trạng** ở cơ sở mình (em Dừng, Hoàn thành mở được, không vào danh sách mặc định).
- Người xem không thuộc cơ sở tiếp nhận: giờ còn lại chỉ ghi danh tại cơ sở mình (ghi danh cơ sở khác để trống); điểm danh cũ chỉ dòng cơ sở mình. Tiền, phiếu thu vẫn lọc theo cơ sở của đơn, phiếu.
- Không đổi: sửa hồ sơ, gộp trùng (`app.duplicate_students_of_parent`, `app.merge_candidates_people`), đổi cơ sở tiếp nhận theo cơ sở tiếp nhận (R-CRM-28); phụ huynh vốn đọc toàn hệ thống với phạm vi Cơ sở; giáo viên (Được phân công) giữ R-GV-13.
- Kiểm thử: `supabase/tests/database/1109_hoc_hai_co_so.test.sql`.

## Mig 1126: ô tìm nhận SĐT dạng +84 (Chat 21:00 27/12/2026)

- `app.search_phone_digits` (mig 1007) nhận thêm dấu «+» ở đầu. Chữ số đủ 11 số và bắt đầu bằng 84 thì đọc là số 0… (+84 912 345 678 → 0912345678), vì số trong DB luôn là 0xxxxxxxxx.
- Chữ số khác giữ như cũ: đuôi số bắt đầu bằng 84 (ví dụ «84123») vẫn là đuôi số.
- Áp cho ô tìm của Học sinh và Phụ huynh (`list_students`, `student_group_counts`, `list_parents`, `parent_group_counts`). Giáo viên, trợ giảng vẫn không dò theo SĐT (R-GV-13).
- pgTAP: `1126_tim_sdt_dang_84.test.sql`.

## Mig 1127: ô «Tìm mọi thứ» nhận SĐT dạng +84, tìm em qua SĐT phụ huynh (Chat 21:45 27/12/2026)

- `app.search_records` (CHUNG-11) đọc SĐT cùng phép với `app.search_phone_digits` (mig 1007, 1126), thay cho biểu thức riêng của mig 1050. Kết quả là SĐT (bắt đầu bằng 0, đủ 9 chữ số trở lên) thì tìm bằng số đó, nên nhận cả «+84…» và «84…». Chữ khác giữ `fold_text` như cũ. Biểu thức viết trong hàm, vì `search_records` chạy bằng quyền người gọi, còn `app.search_phone_digits` giữ không mở cho người dùng (bài 1007).
- `app.search_match_student_ids`: nhánh Học sinh khớp thêm SĐT 1, SĐT 2 của phụ huynh gắn với em, như màn Học sinh (mig 1007). Phạm vi Được phân công (giáo viên, trợ giảng) không dò theo SĐT (R-GV-13).
- pgTAP: `1127_tim_moi_thu_sdt_84.test.sql`.
