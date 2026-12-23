# KH-08 Lên khối đầu năm học (Code F, 19/11/2026; thẻ F73)

Luật anh Trường chốt 19/11/2026 23:17 (bản đồ màn hình KH-08, trước đó «chưa có luật chi tiết»):
1. **Admin bấm tay** chạy «Lên khối đầu năm»; không tự chạy theo lịch.
2. **Em đủ điều kiện**: đã có khối (1 đến 12), chưa tốt nghiệp và **đang học** (có ghi danh Chờ xếp lớp, Đã xếp lớp hoặc Đang học; cùng định nghĩa `app.student_status`). Bỏ qua, không đổi khối: em bảo lưu, đã dừng học, tiềm năng (chưa ghi danh), chưa có khối, đã tốt nghiệp.
3. **Lên một khối**; **lớp 12 tốt nghiệp**: ghi `app.student.graduated_on` (ngày giờ Việt Nam), giữ khối 12.
4. **Xem trước từng em** (khối cũ → khối mới, hoặc Tốt nghiệp) và **loại trừ** từng em (bỏ tick) trước khi xác nhận; lọc theo cơ sở, tìm tên hoặc mã HS.
5. **Hoàn tác cả đợt** trong `grade_promotion_undo_days` ngày (mặc định 7, 1 đến 30, chỉnh ở Cài đặt). Em đã được sửa khối tay sau đợt thì giữ nguyên, không đè. **Nhật ký từng em**: bảng dòng đợt (`app.grade_promotion_item`: khối cũ, khối mới) và nhật ký thao tác của học sinh (trigger khung chung).

## Hàm DB (migration 566)
| Hàm | Làm gì | Lỗi |
|---|---|---|
| `app.preview_grade_promotion(p_filters, p_limit, p_offset)` | số em đủ điều kiện, tốt nghiệp, số em bỏ qua theo lý do; danh sách từng em phân trang máy chủ | `HMT_KHONG_CO_QUYEN` |
| `app.run_grade_promotion(p_filters, p_excluded, p_expected_count)` | chạy một đợt trong một giao dịch cho MỘT cơ sở (`p_filters.branch_id` bắt buộc, trong phạm vi ADMIN·SUA của người gọi; mig 937); `p_expected_count` là số em người dùng gõ lại ở hộp xác nhận, phải bằng số em sẽ đổi; trả `batch_id`, số lên khối, tốt nghiệp, loại trừ | `HMT_KHONG_CO_QUYEN`, `HMT_LEN_KHOI_CHON_CO_SO`, `HMT_LEN_KHOI_SO_LECH`, `HMT_KHONG_CO_EM_LEN_KHOI`, `HMT_DA_LEN_KHOI_NAM_NAY` |
| `app.undo_grade_promotion(p_batch_id)` | hoàn tác cả đợt trong hạn | `HMT_DOT_DA_HOAN_TAC`, `HMT_QUA_HAN_HOAN_TAC`, `HMT_KHONG_TIM_THAY` |
| `app.list_grade_promotion_batches()` | các đợt đã chạy kèm hạn hoàn tác | `HMT_KHONG_CO_QUYEN` |

Chỉ Admin đã xác thực hai bước (Quản trị · Sửa để chạy và hoàn tác, Quản trị · Xem để xem). Bảng đợt, dòng đợt: bật RLS, đọc cho Admin, ghi chỉ qua hàm; khung chung (người, giờ, nhật ký, không xoá).

## Giao diện
`/crm/len-khoi-dau-nam` (menu Khách hàng, mục «Lên khối đầu năm», chỉ Admin): danh sách xem trước K03 (Mã HS, Học sinh, Cơ sở, Khối hiện tại, Khối mới, Loại trừ), chọn dòng rồi «Loại trừ khỏi đợt» hoặc «Bỏ loại trừ»; dòng tóm tắt số em sẽ chạy; nút «Xác nhận lên khối» mở hộp xác nhận K08; bên dưới bảng «Các đợt đã chạy» có nút Hoàn tác trong hạn. Bản đồ màn hình ghi «hộp thoại K08»; làm thành trang vì cần danh sách phân trang và lịch sử đợt (ghi chú để anh biết).

## Còn mở
- Em loại trừ chỉ giữ trên trình duyệt trong lúc xem; đổi bộ lọc cơ sở vẫn giữ danh sách loại trừ.
- Chặn chạy lần hai trong năm học: xem mục «Chặn lần hai» (migration 635). Danh mục «năm học» thật chưa có; đang dùng tham số tạm.

## Hiệu năng
`app.grade_promotion_candidates` trên 30.000 học sinh giả, một nửa có ghi danh: 14 ms. Xem trước phân trang ở máy chủ (50 dòng).

## Chặn lần hai trong năm học (migration 635, anh chốt 23/11/2026)
- «Năm học này» = từ ngày 1 của tháng `school_year_start_month` (INT 1..12, mặc định 6, chỉnh ở Cài đặt, ghi đè theo cơ sở được) gần nhất tính đến hôm nay (giờ Việt Nam). Đây là định nghĩa tạm theo tham số; anh Trường đổi tháng khi cần.
- Em có dòng đợt chưa hoàn tác của một đợt «Đã chạy» tạo từ ngày đó thì bị bỏ qua ở xem trước và khi chạy (theo cơ sở hay mọi cơ sở đều vậy). Hoàn tác đợt (7 ngày) thì em chạy lại được.
- Hàm: `app.school_year_start(branch)`, `app.grade_promotion_done_this_year(branch)` (nội bộ); `app.grade_promotion_candidates` loại em đã lên khối năm nay; xem trước thêm `skipped.da_len_khoi_nam_nay`, `last_run_at`; chạy báo `HMT_DA_LEN_KHOI_NAM_NAY` (kèm ngày chạy lần trước) khi không còn em nào mà có em đã lên khối năm nay.
- pgTAP: `635_kh08_chan_len_khoi_lan_hai.test.sql`.

## Khối tính từ năm sinh (migration 950, Q-124, anh chốt 22/12)
- Khối của học sinh không lưu tay nữa: `app.student_grade(năm sinh, cơ sở)` = năm bắt đầu năm học (`app.school_year_start`, tham số `school_year_start_month`) − năm sinh − `school_entry_age` (mặc định 6) + 1. Ngoài 1..12 thì không có khối.
- Chấp nhận: em học sớm/muộn tuổi lệch khối; năm sinh ước lúc nạp giữ như thường.
- Hàm đọc trả khối tính (khoá `grade`, `student_grade_code` giữ nguyên tên): `list_students`, `student_group_counts`, `get_student_record`, `get_parent_record`, `prospect_students_json` (phiếu Test, lead, cơ hội), `enrollment_assign_options` (Xếp lớp), `sheet_lead_row`, `merge_side_people`.
- Lọc khối KH-04 dùng `app.grade_birth_years(khối)` trên chỉ mục `student_birth_year_idx`, rồi kiểm lại đúng khối theo cơ sở.
- `app.student_birth_year_for_grade(khối, cơ sở)`: ngược lại, dùng khi nạp dữ liệu thiếu năm sinh (PR sau).
- PR sau (mig 951): ngừng ghi cột `student.grade` (sửa học sinh, phiếu Cập nhật hồ sơ, nạp), ẩn màn Lên khối khỏi menu, giữ bảng đợt cũ.
- Kiểm thử: `supabase/tests/database/950_khoi_tinh_tu_nam_sinh.test.sql`.
- Tốc độ (Tester 16:07 22/12): `app.list_students` và `app.student_group_counts` không gọi `app.student_grade` cho từng dòng. Đầu hàm đọc `app.grade_base_map()` (năm gốc mỗi cơ sở, tính một lần), rồi khối = `app.grade_of(năm gốc, năm sinh)`, một hàm sql thuần mà Postgres gộp vào câu truy vấn. Hai hàm này đã thu quyền gọi thẳng.

## Ngừng ghi khối bằng tay, ẩn Lên khối (migration 951, Q-124 PR b)
- `app.update_student` (bản mig 570) không ghi cột `grade`; KH-05 hiện «Khối» chỉ xem, ghi chú «tự tính từ năm sinh».
- Phiếu Cập nhật hồ sơ: trường «Khối» Ngừng trong `app.ticket_task_field`; tạo phiếu đổi khối bị chặn `HMT_PHIEU_TRUONG_SAI`. Phiếu cũ đã tạo vẫn thực hiện được.
- Màn Lên khối đầu năm (KH-08): ẩn khỏi menu (`hidden`), vẫn mở được bằng đường dẫn; giữ bảng đợt và hàm để tra lịch sử.
- Chưa làm: nạp dữ liệu thôi ghi cột `khoi` (chờ PR #1618 cùng hàm `app.import_one_student`).

## Group By Cơ sở, Khối hiện tại (migration 1004, Soi UX Đào tạo dòng 78, 23/12/2026)
- `app.grade_promotion_group_counts(p_filters, p_fields)`: đếm em đủ điều kiện theo một hoặc hai trường nhóm (`branch`, `old_grade`), cùng bộ lọc `branch_id`, `q` với `preview_grade_promotion`. Chỉ Admin (`app.assert_account_admin`). Trường lạ hoặc hai cấp trùng nhau: lỗi `HMT_NHOM_SAI`. Nhãn: mã cơ sở, «Khối n»; xếp theo khối.
- `app.preview_grade_promotion` thêm bộ lọc `old_grade` (mở nhóm Khối hiện tại), chỉ áp cho `rows` và `total`; số tóm tắt (`eligible`, `graduating`, `skipped`) không đổi.
- Giao diện: Group By của khuôn K03; mở nhóm lá tải dòng bằng `preview_grade_promotion` (như Sắp hết giờ).
- Kiểm thử: `supabase/tests/database/1004_len_khoi_group_by.test.sql`.
