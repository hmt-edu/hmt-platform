# Canvas cổng Giáo viên (anh Trường sửa dần, chốt 13/12/2026)

Nguồn: artifact canvas «HMT Cổng Giáo viên · anh sửa dần» (26 khung, bản 1797145769-bd22) và artifact bấm thử «Trải nghiệm luồng» (`luong-trai-nghiem.html` ở đây, mở bằng trình duyệt: có ô «Màn khác» để nhảy tới từng màn, bấm được menu, lớp, hỗ trợ, buổi học).

- `khung/`: 26 file `.dc.html` (HTML của từng khung 1440x900).
- `anh/`: ảnh chụp từng khung, đọc ảnh trước cho nhanh.
- Đây là bản chuẩn thay mọi bản canvas GV trước (`design/hmt-canvas-gv2`, 9189 phần GV). Khung có ở cả hai thì bản này thắng. Vênh luật thì làm theo luật, ghi vào PR.
- Số liệu, tên người, mã trong khung là số minh hoạ, không chép vào code hay test.
- Thư mục này nằm ở hmt-ca/thiet-ke-gv-13-12/ (ngoài repo), không commit nguyên thư mục. Cần giữ trong repo thì nhập vào `design/hmt-canvas-gv-13-12/` ở PR đầu tiên (chỉ khung và ảnh, không kèm file lớn).

## Danh sách khung và việc cần làm

| Khung | Màn | Ghi chú |
|---|---|---|
| S01 | Trang chủ | 5 chỉ số, lịch hôm nay, việc cần xử lý, thông báo, truy cập nhanh |
| S02, S02a, S02b, S02c | Lịch dạy: Tháng, Tuần, Danh sách, Kanban | thanh lọc kiểu K03 (Filters, Group By, Favorites giữ tiếng Anh) |
| S03, S03a, S03b, S03c | Buổi dạy: còn nhiều thời gian, sắp hết hạn, quá hạn điểm danh, chưa đến giờ | bốn trạng thái của một màn |
| S05, S06, S07, S08, S09 | Điểm danh, Nội dung buổi, Nhận xét, Chấm kiểm tra, Chấm BTVN | đã làm ở thẻ 5.13, soát lại cho khớp bản này |
| GV09 | Hộp «Kiểm và hoàn tất buổi» | nút «Hoàn tất buổi» khoá hay ghi nợ: CHƯA CHỐT, xem mục dừng |
| GV10, GV10b, GV10c | Lớp của tôi: danh sách, các trạng thái, dạng thẻ | người dùng đổi qua lại giữa danh sách và thẻ |
| GV11 | Lớp chi tiết, 5 tab: Tổng quan, Học sinh, Buổi học, Nhận xét, Bài tập về nhà | tab Buổi học: bấm buổi hoàn thành mở màn Điểm danh của buổi (chỉ xem), buổi nháp/chốt lịch mở Buổi dạy «chưa đến giờ» |
| GV13 | Hồ sơ học sinh | từ tab Học sinh của Lớp chi tiết |
| GV14a, GV14b, GV14c | Hỗ trợ: danh sách, tạo yêu cầu, chi tiết | trường form theo `teacher_create_ticket` và `TeacherTicketCreatePage`; chi tiết theo `TeacherTicketDetailPage` (thanh 5 trạng thái ngang ở trên, dòng thời gian trao đổi); không có ô ảnh đính kèm tới khi có R2 |
| GV16 | Báo cáo | giờ dạy trong tháng, thống kê giờ theo lớp chung/riêng, xuất Excel/PDF |
| GV18 | Hồ sơ cá nhân (menu người dùng) | mở từ avatar |
| GV19 | Thông báo (bảng thả từ chuông) | mở từ chuông |

Menu bên trái còn 5 mục: Trang chủ, Lịch dạy, Lớp của tôi, Hỗ trợ, Báo cáo. Chuông và avatar ở góc phải trên. Màn Buổi dạy và các bước (Điểm danh, Nội dung, Nhận xét, Chấm BTVN) không có mục riêng ở menu, đi từ Lịch dạy, Trang chủ hoặc tab Buổi học của lớp.

## Luật cần giữ (đã có trong CLAUDE.md và docs/spec)

- R-V2-37: màn Lịch dạy, Trang chủ không hiện buổi quá hạn như buổi đang học (xem GHI_CHU_9189_CHO_CODE.md của gói cũ).
- R-V2-35: BTVN tuỳ giáo viên, không có ô «Không giao BTVN» (artifact bấm thử còn ô này ở Nội dung buổi vì bản mẫu cũ, không làm theo).
- R-CS-10: tạo yêu cầu chỉ cho lớp thuộc cơ sở của người tạo và được phân công; học sinh phải thuộc lớp; buổi phải thuộc lớp và chưa huỷ.
- Chữ giao diện tiếng Việt; nhãn tiếng Anh giữ nguyên theo Đ268 (Filters, Group By, Favorites, Save to Favorites...). Không `alert`, `confirm`, `prompt`.
- Tiền, giờ, trạng thái tính ở hàm Postgres, giao diện gọi rpc. Danh sách phân trang ở máy chủ. Không dữ liệu thật.
- Màn nào cần khuôn mà không có khuôn nào: DỪNG màn đó, ghi PR, báo Chat; làm tiếp phần khác.

## Mục dừng, hỏi Chat trước khi làm phần đó

1. GV09: nút «Hoàn tất buổi» khoá khi còn mục chưa xong, hay cho hoàn tất rồi ghi nợ.
2. GV16: luật xuất Excel/PDF; «lớp chung» và «lớp riêng» trong thống kê giờ là phân loại nào trong dữ liệu (kiểm docs/spec, nếu không có thì dừng).
3. GV14a: có K03 đầy đủ (Filters, Group By, Favorites) ở Hỗ trợ không.
4. Vòng phần trăm (L14) ở S01.
5. Lọc theo cơ sở chỉ hiện khi người dùng có từ 2 cơ sở.
