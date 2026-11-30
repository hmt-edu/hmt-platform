# Kịch bản demo 01/12 (đọc khoảng 10 phút)

Địa chỉ: `https://hmt-staging.pages.dev`. Bản đối chiếu: main `ea989e09` (đã triển khai staging trưa 30/11).

> **Các bước bấm chưa được thử trên staging.** Kịch bản soạn từ mã và các bài trong `docs/huong-dan/`; đoạn Sale từ bước 4 đã sửa sau góp ý của người kiểm thử, đoạn mới chưa bấm thử. Trưa 30/11 mới mở xem (không ghi dữ liệu) các màn Điểm danh, Buổi học, hồ sơ học sinh, hồ sơ phụ huynh, Ticket: xem mục «Ảnh các màn». Tối 30/11 cần có người đi thử một lượt bằng đúng tài khoản sẽ dùng.

## Trước buổi demo

1. Chỉ dùng tài khoản giả và dữ liệu giả. Không gõ tên, số điện thoại thật. Mật khẩu không ghi trong tài liệu.
2. Đăng nhập thử từng tài khoản (có bước chống máy tự động). `bgd.tap` là Admin: phải thiết lập xác thực hai bước **trước** buổi demo.
3. Mỗi tài khoản: menu ảnh đại diện → «Dữ liệu mẫu của tôi» → «Tạo bộ dữ liệu mẫu». Giáo viên làm bước này để có buổi dạy **hôm nay**, nên tạo trong ngày demo.
4. Mở sẵn mỗi vai một cửa sổ (hoặc hồ sơ trình duyệt) riêng. Demo trên máy tính.
5. Mỗi vai đi trên bản ghi của bộ mẫu của mình. Bước ghi «Không hoàn tác» thì tối 30/11 thử trên bản ghi khác.

| Vai | Tài khoản giả |
|---|---|
| Sale (Tư vấn tuyển sinh) | `tvts1.cs5` |
| CSKH | `cskh1.cs5` |
| Vận hành | `vh1.cs5` (đang dùng tạm quyền CSKH) |
| Quản lý đào tạo | Chưa có vai riêng: dùng Trưởng cơ sở `ql.cs5`; phần cấu hình dùng `bgd.tap` |
| Giáo viên | `gvtap1.cs5` |
| Kế toán | `ketoan.tap` |

Thứ tự gợi ý theo đường đi của một học sinh: Sale → Kế toán → CSKH → Quản lý đào tạo → Giáo viên → Vận hành.

## 1. Sale

| # | Màn | Bấm | Kết quả mong đợi |
|---|---|---|---|
| 1 | Tuyển sinh → Lead | «Tạo»; điền «Họ tên», «Số điện thoại» (số giả), cơ sở, người phụ trách, Source; «Lưu» | Lead mới; nhập số đã có thì có cảnh báo trùng |
| 2 | Bản ghi lead | «Lên lịch hẹn»; chọn loại, ngày giờ, người phụ trách; lưu | Lịch hiện ở lead và màn Lịch hẹn |
| 3 | Lịch hẹn | «Hoàn thành» trên lịch vừa tạo | Lịch sang Hoàn thành; thẻ Quá hạn, Hôm nay, Sắp tới đổi số |
| 4 | Bản ghi lead, thanh giai đoạn | Bấm «C4», chọn nhóm con «C4C Đủ điều kiện tạo cơ hội», xác nhận. Lead mới còn ở C1 thì đi C1 → C2 → C4 | Nút «Tạo cơ hội» hết mờ. Hoàn thành lịch hẹn **không** tự đưa lead lên C4 |
| 5 | Bản ghi lead | «Tạo cơ hội», tích học sinh (lead phải có ít nhất một em), «Tạo cơ hội» | Cơ hội mới ở L1; lead sang C4D |
| 6 | Bản ghi cơ hội | «Tạo báo giá» → «Tìm sản phẩm», chọn học sinh, số giờ → «Lưu» | Báo giá tính tiền theo bảng giá |
| 7 | Bản ghi báo giá | «Gửi»; menu «Hành động» → «In» | Có bản in cho phụ huynh |
| 8 | Bản ghi cơ hội, thanh giai đoạn | Nói rõ «phụ huynh đã đóng tiền», bấm «L8», chọn nhóm con (L8A, L8B hoặc L8C), tích «Tôi xác nhận: Chuyển L8 không hoàn tác được», «Chuyển L8». Chưa có phiếu kiểm tra hoàn thành thì chọn thêm «Lý do bỏ qua test». **Không hoàn tác** | Cơ hội ở L8; tạo được đơn hàng (chỉ L8 mới tạo được) |
| 9 | Báo giá «Đã gửi» | «Chuyển thành đơn»; chọn «Điều khoản thanh toán», «Lưu»; để chưa chọn lớp (cho bước xếp lớp của CSKH); «Trình duyệt» | Đơn «Đã trình»; cạnh nút có dòng «Người duyệt: …» |
| 10 | Người duyệt ghi ở bước 9: Việc chờ tôi duyệt | Mở đơn, «Duyệt», xác nhận | Đơn «Đã duyệt · khoá», có nút «Tạo phiếu thu» |
| 11 | Sale, đơn đã duyệt | «Tạo phiếu thu»; số tiền (đủ mức cọc tối thiểu), hình thức, «Tạo phiếu nháp»; điền «Ngày nhận», «Người nhận tiền»; «Trình quản lý» | Phiếu «Đã gửi», chờ quản lý duyệt |
| 12 | Người duyệt ghi cạnh nút «Trình quản lý»: Việc chờ tôi duyệt | Mở phiếu, «Duyệt (chuyển Kế toán)», tích ô đã kiểm tra, «Xác nhận duyệt» | Phiếu «Chờ kế toán»; phần Kế toán dùng được phiếu này |

**Không bấm:** khung vàng «Lead này đã có … cơ hội đang dùng» thì đóng lại, đừng tạo thêm. Không bấm «Cho học trước» ở đơn (cơ sở chưa bật thì nút vẫn bấm được, bấm «Bật» mới báo lỗi).

## 2. Kế toán

| # | Màn | Bấm | Kết quả mong đợi |
|---|---|---|---|
| 1 | Kế toán → Phiếu thu, tab «Chờ kế toán duyệt» | Mở một phiếu | Thấy số tiền, hình thức, ngày nhận, tab «Chia về các dòng đơn» |
| 2 | Bản ghi phiếu thu | «Duyệt phiếu thu», tích ô đã kiểm tra, xác nhận. **Không hoàn tác** | Tiền được ghi nhận, sinh khoản tiền vào |
| 3 | Kế toán → Khoản tiền vào | Mở khoản vừa sinh | Khoản trỏ về phiếu thu; chỉ đọc |
| 4 | Kế toán → Công nợ | Lọc sắp đến hạn, quá hạn; bấm một dòng | Thấy đợt, hạn, đã đóng, còn nợ; mở được đơn |
| 5 | Kế toán → Đối soát thu tiền | Tích vài phiếu, «Đánh dấu đã khớp» | Phiếu sang Đã khớp |

Dùng phiếu của bước Sale 12, hoặc chuẩn bị trước một phiếu đã qua bước quản lý. Sau khi Kế toán duyệt, ghi danh chỉ sinh khi tổng tiền vào đạt mức cọc tối thiểu. Bộ mẫu có thể không có công nợ để lọc.
**Không bấm:** nút đảo khoản tiền, Phiếu chi, «Thu nợ đầu kỳ» (cần dữ liệu dựng riêng).

## 3. CSKH

| # | Màn | Bấm | Kết quả mong đợi |
|---|---|---|---|
| 1 | Khách hàng → Học sinh | Tìm em giả, mở hồ sơ | Hồ sơ 360°: ghi danh, giờ còn, lớp, điểm danh, ticket |
| 2 | Đào tạo → Ghi danh, tab «Chờ xếp lớp» | «Xếp lớp», chọn nhóm lớp hoặc lớp lẻ, «Ngày vào lớp», «Xếp lớp» | Ghi danh sang «Đã xếp lớp»; lớp không xếp được hiện mờ kèm lý do |
| 3 | Chăm sóc khách hàng → Ticket | «Tạo»: Loại, Tiêu đề, Kênh, Người gửi, Nhóm, Mô tả; «Lưu» | Ticket mới, mức độ lấy mặc định nếu để trống |
| 4 | Bản ghi ticket | «Giao ticket», chọn đội và người, «Giao» | Có người phụ trách |
| 5 | Bản ghi ticket | Bước «Đang xử lý», ghi chú, bước «Đã xử lý» (gõ «Kết quả») | Trạng thái đi theo thanh bước, có nhật ký |
| 6 | Đào tạo → Lớp học → một lớp | «Hành động» → học bù hoặc bổ trợ; điền; «Gửi duyệt» | Yêu cầu buổi ở trạng thái chờ duyệt |

Ghi danh chờ xếp lớp có được khi đi hết phần Sale và Kế toán duyệt phiếu thu. Demo riêng phần CSKH thì kiểm trước bước 2 là đã có sẵn.
**Không bấm:** gộp phụ huynh hoặc học sinh, đóng hoặc huỷ lớp.

## 4. Quản lý đào tạo

| # | Tài khoản, màn | Bấm | Kết quả mong đợi |
|---|---|---|---|
| 1 | `ql.cs5`: Việc chờ tôi duyệt, loại «Lớp» | Mở lớp, đọc thời khoá biểu và cảnh báo trùng | Thấy giáo viên, phòng, buổi đầu tiên |
| 2 | Bản ghi lớp | «Hành động» → «Xác nhận», rồi «Duyệt» | Lớp «Đã duyệt», tự sinh buổi |
| 3 | Bản ghi lớp | Nút «Buổi học» | Danh sách buổi vừa sinh |
| 4 | Đào tạo → Buổi chưa hoàn tất | «Mở buổi» ở một dòng | Mỗi dòng có lý do còn thiếu |
| 5 | Báo cáo → Giáo viên trễ hạn, Giờ dạy giáo viên | Mở, đổi bộ lọc | Số theo giáo viên |
| 6 | `bgd.tap`: Cấu hình → Khung chương trình, Rubric nhận xét | Chỉ **xem** bài và mô tả mức | Thấy 9 tiêu chí và mô tả từng mức |

Chuẩn bị trước một lớp ở trạng thái «Đã trình». «Nhắc GV» đang mờ: không giới thiệu.
**Không bấm:** «Tạo phiên bản» rubric, «Tạo bản mới» khung, Tham số nghiệp vụ, Công tắc tính năng, Ma trận quyền.

## 5. Giáo viên (cổng `/gv`)

| # | Màn | Bấm | Kết quả mong đợi |
|---|---|---|---|
| 1 | Lịch dạy | Mở buổi hôm nay | Màn Buổi dạy một trang: tiến độ, bảng học sinh |
| 2 | Buổi dạy | «Cả lớp có mặt», đổi một em sang vắng, «Lưu» | Điểm danh được ghi; không tự lưu |
| 3 | Buổi dạy | Thêm dòng nội dung, «BTVN giao mới», «Lưu» | Tiến độ nội dung đổi |
| 4 | «Chấm BTVN buổi trước» | Chọn trạng thái, điểm từng em, «Lưu» | Có 5 trạng thái; buổi đầu của lớp thì không có gì để chấm |
| 5 | Chấm nhận xét | «Mở nhận xét của buổi» (lần đầu), chọn mức 1–5, «Lưu và em tiếp theo» | Ô trống không tính là 0; có lời nhắn phụ huynh |
| 6 | Cuối màn chấm nhận xét | «Xuất nhận xét» hoặc «Xuất cả lớp» | Tạo ảnh hoặc PDF trên máy; giáo viên tự gửi |
| 7 | Buổi dạy | «Kiểm và hoàn tất» | Liệt kê việc thiếu; đủ thì buổi Done, có dấu Đúng hạn hoặc Trễ hạn |
| 8 | Lớp học, rồi Báo cáo | Mở một lớp; xem giờ dạy trong tháng | Lớp của mình; Báo cáo hiện mới có **giờ dạy** |

Nhớ bấm «Lưu» trước khi rời màn.
**Không bấm:** ticket «Sửa sau Done» (form chưa gửi được); không demo trên điện thoại màn Buổi dạy (bản sửa chưa lên).

## 6. Vận hành

| # | Màn | Bấm | Kết quả mong đợi |
|---|---|---|---|
| 1 | Đào tạo → Buổi học | Lọc hôm nay, mở một buổi | Hai cột điểm danh: trung tâm và giáo viên (chính thức) |
| 2 | Bản ghi buổi Nháp | «Chốt danh sách», xác nhận | Buổi «Đã chốt», có danh sách em |
| 3 | Đào tạo → Điểm danh | «Hôm nay», lọc nhanh «Chưa vào lớp» | Em cần gọi ngay |
| 4 | Cùng màn, cuộn bảng sang phải | Cột «Lý do liên hệ»: chọn lý do; cột «Ghi chú»: gõ; «Lưu cả ghi chú» (hoặc «Lưu cả lý do») | Báo «Đã ghi liên hệ phụ huynh» |
| 5 | Cùng màn | Bấm «Có», «Muộn», «Phép» hoặc «Vắng» ở cột «Vận hành» (bấm là lưu); xem cột «Lệch» | Lệch được đánh dấu; cột giáo viên quyết định |
| 6 | Đào tạo → Lịch tuần cơ sở | Đổi xem theo phòng, giáo viên | Thấy lịch; trùng chỉ cảnh báo |

**Không bấm:** huỷ buổi, dời buổi (đổi lịch của cả lớp).

## Ảnh các màn và điều cần biết trước khi demo (D-30-08, trưa 30/11)

Ảnh nằm ngoài repo, trong `ANH-HUONG-DAN/d-30-08/` (tên `<vai>-<màn>.png`). Chụp lại: `scripts/huong-dan/demo-01-12.mjs`. Ảnh chụp bằng tài khoản thử cùng vai (`cskh.cs5` cho CSKH và Vận hành, `truongcs.cs5` cho Quản lý đào tạo), **không phải** tài khoản tập của buổi demo, nên dữ liệu «của tôi» và bộ dữ liệu mẫu có thể khác.

- **Buổi học:** cột «Nhãn» và «Báo cáo lớp» không nằm trong các cột hiện mặc định. Trước khi demo, mỗi trình duyệt dùng để demo bấm «Cột», tích hai cột này (máy nhớ cho lần sau). Lúc chụp, trong 4 buổi hôm nay của CS5 chỉ buổi 08:00 có nhãn («Chưa điểm danh», «Còn thiếu…»); ba buổi còn lại trống.
- **Điểm danh:** màn rộng 1440 chỉ thấy tới cột «Vận hành»; các cột «Lệch», «Lý do liên hệ», «Ghi chú», «Phụ trách» phải cuộn ngang. Lúc chụp chưa em nào được điểm danh nên chưa có dòng «Lệch».
- **Hồ sơ:** dùng em `HS000009` (CS5, có lớp, buổi kế tiếp, cảnh báo sắp hết giờ) và phụ huynh số `0996000101` (`PH000021`). Có bản trùng tên ở CS1 (`HS000001`, `PH000001`) gần như trống: tìm theo mã hoặc số điện thoại, đừng tìm theo tên.
- **Ticket:** danh sách còn nhiều ticket thử cũ (tiêu đề bắt đầu «HD-», «RS kiểm», «Thử HD»). Lọc hoặc tìm theo «[MẪU]» khi trình bày. Mới xem phía CRM; trang Hỗ trợ của cổng Giáo viên chưa chụp.

## Màn đã lên staging và chưa lên (đối chiếu main trưa 30/11)

**Đã lên:** các màn trong bảng trên; màn Điểm danh CRM kiểu mới (#921); thẻ «Yêu cầu sửa sau Done» ở trang Buổi học CRM (#934, chưa mở xem); hồ sơ phụ huynh, học sinh chia khối hai cột (#927) và hồ sơ học sinh không còn hàng «Làm nhanh» (#920); nhãn «Chưa xuất báo cáo lớp» (#924). Phía cổng Giáo viên: Lịch dạy, Buổi dạy một trang (đợt 1), Lớp học, Hỗ trợ, Báo cáo giờ dạy.

**Chưa lên, đừng giới thiệu là đã có:**

- Cổng Giáo viên: Trang chủ; Báo cáo đủ 5 nhóm (mới có hàm đọc cho một phần); Chi tiết lớp kiểu mới (mới có hàm đọc, #930); báo cáo lớp một ảnh dài theo mẫu mới; thứ hạng bài kiểm tra.
- Đang chờ gộp lúc soạn: #928 (sửa màn Buổi dạy, gồm điện thoại), #922 (ô tìm ở Điểm danh CRM), #929, #935, #939, #941 (hồ sơ phụ huynh, học sinh: khung mới, nút «Tạo ticket», «Nhu cầu», nguồn tạo), #933 (dữ liệu giả cho demo). Nếu các PR này gộp trước buổi demo, kiểm lại các bước chạm tới và chụp lại ảnh.

Gộp vào main sau lúc chụp ảnh, **chưa kiểm đã lên staging hay chưa**: #936 (Hỗ trợ cổng Giáo viên dạng bảng), #937 (màn «Lớp học» kiểu mới), #942 (cột tiến độ ở Buổi học CRM). Kiểm trên staging trước khi giới thiệu.


## Nếu gặp lỗi trong lúc demo

Đọc câu báo trên màn (tiếng Việt), chuyển sang vai kế tiếp, ghi lại màn và bước để sửa sau. Không sửa dữ liệu bằng SQL.
