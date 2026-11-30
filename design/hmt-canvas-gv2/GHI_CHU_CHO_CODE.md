# GHI CHÚ CHO CODE · HMT Cổng Giáo viên v2 (GV2-01..08)

Canvas: https://claude.ai/artifact/4GvGcaxjs44DSPFyuoehft · bản đăng 30/11/2026 (v7).
Số liệu trong khung là minh hoạ. Hôm nay giả định: Thứ Hai 30/11/2026 19:55, giáo viên Nguyễn Thu Mai, CS5.

## 1. Sửa so với bản cũ (đọc trước)

1. **«Đã xuất báo cáo lớp» là nhãn TRUNG TÍNH** (xám, icon tải xuống), không còn success. Áp dụng ở Lịch dạy, Trang chủ, Chi tiết lớp, CRM, Lời nhắn. «Chưa xuất báo cáo lớp» giữ warning, «Đúng hạn» giữ success. **Bảng nhãn cũ ghi success là SAI**, bỏ.
2. Nhãn dòng ngoài bảng GHI_CHU cũng phải dùng: «Chưa xuất báo cáo lớp», «BTVN treo», «Quá hạn 1 ngày 20 giờ», «Sắp quá hạn», «Chờ thông tin», «Đã xử lý, chờ xác nhận», «Làm chưa xong», «Nộp sau», «Không làm», «Chưa khai giảng», «Tuỳ chọn». Code lấy từ khung, không tự đặt tên khác.
3. GV2-07 tab đổi tên **«Xuất báo cáo»** (trước là Xuất PH). Không còn chữ «Gửi PH / đã gửi / chưa gửi» ở đâu, trừ nút «Gửi ticket sửa nhận xét».

## 2. Luật tính số (R-GV)

- **R-GV-26 Chuyên cần** = (Có mặt + Đi muộn) ÷ số buổi đã điểm danh. Vắng có phép và vắng không phép đều nằm ở MẪU SỐ. Câu hiển thị: «vắng có phép vẫn tính là vắng». Ví dụ: Quân 16/20 = 80%; lọc 5 buổi gần nhất 3/5 = 60%; cả lớp 94%. Biểu đồ đường giữ vắng có phép ở 0% và gắn nhãn P.
- **R-GV-12 Tỉ lệ hoàn thành BTVN** không tính «Nộp sau» vào tử số: 14/16 = 88%; lọc 5 buổi 3/3 = 100%. «Không làm» = ✕, không có điểm.
- **Điểm BTVN TB** chỉ tính bài Đã chấm + Làm chưa xong (ví dụ 3,5).
- **Nhận xét TB**: điểm TB cả lớp = TB các học sinh (K09: 3,9; ba nhóm tiêu chí 4,0 / 3,9 / 3,7). Quân 3,3. Xu hướng luôn so «5 buổi gần nhất so với 5 buổi trước» (Quân: Tăng 0,2), cùng một chuẩn ở Tổng quan, tab Học sinh và Báo cáo.
- **Giờ dạy** chỉ tính buổi Done (34 buổi = 51,0 giờ, khớp 34 buổi Done ở Đúng hạn).
- **Đúng hạn** có 4 chặng (không có chặng xuất báo cáo lớp); cờ trễ chỉ theo hạn hoàn tất 8 giờ sau khi hết giờ.

## 3. Mốc buổi mẫu và quy ước ghi ngày

- Lớp K09 mẫu: **Buổi 20/30**, khai giảng **24/09/2026**. Buổi hôm nay (T2 30/11) là **Buổi 20** (mã `…-020`); Buổi 19 là T5 26/11; Buổi 21 là T5 03/12.
- **Quy ước:** mọi chỗ hiện tên buổi có kèm thứ và ngày: «Buổi 20 · T2 30/11». Chip giờ: «T2 30/11 · 18:00–19:30». Chi tiết lớp vẫn giữ cột Ngày riêng.
- K10: trạng thái «Chưa khai giảng», Buổi 0/24. Trạng thái lớp: Chưa khai giảng, Đang học, Đã kết thúc.

## 4. Ticket (GV2-06)

- 7 trạng thái: Mới, Đã giao, Đang xử lý, Chờ thông tin, Đã xử lý, Đã đóng, Đã huỷ. «Chờ thông tin» ⇄ «Đang xử lý» là nhánh vòng; «Đã huỷ» tách riêng.
- Mức: Khẩn (chỉ an toàn/sức khoẻ), Cao, Thường, Thấp. Nhóm «Học sinh» luôn là Phản ánh.
- Bộ lọc: «Chờ thông tin», «Đã xử lý, chờ xác nhận». HT-0415 hiện «Sắp quá hạn»; HT-0416 là mẫu Khẩn.

## 5. CRM (GV2-08)

- Danh sách buổi có cột «Đã xuất phiếu» (x/y em) và cột mới «Báo cáo lớp» (Đã xuất hh:mm hoặc —).
- Chi tiết: «Báo cáo lớp», «Phiếu từng em», «Người xuất gần nhất». Smart button «Phiếu từng em 0/8» trung tính, chỉ đổi màu khi quá hạn.

## 6. Hồ sơ học sinh (GV2-05) — giao Code làm 2 đợt

- **Đợt 1:** Tổng quan, Chuyên cần, Lời nhắn. **Đợt 2:** Nhận xét, BTVN, Bài kiểm tra.
- 6 tab; banner chỉ ở Tổng quan; có bộ lọc thời gian; có khung đã lọc 5 buổi gần nhất và khung học sinh mới (rỗng). Khung «Hồ sơ rút gọn» cũ đã bỏ.
- Bộ lọc rỗng hiện nhãn «Toàn khoá (1 buổi)». Biểu đồ Điểm kiểm tra theo bộ lọc thời gian.

## 7. Quyết định của anh Trường

- Xếp hạng bài kiểm tra **giữ**: giáo viên thấy thứ hạng của học sinh trong lớp mình dạy, không thấy tên học sinh khác.
- Buổi Kiểm tra: «Nội dung buổi» là **Tuỳ chọn**.
- Tên 9 tiêu chí là chữ mẫu, **Admin sửa được**, không hard-code.
- A4 phiếu em: một trang (`GV2-02_phieu_a4_t1`), đã bỏ trang 2.

## 8. Khung đã đổi ở bản đăng này

- GV2-01: chỉ `done_dung_han` (nhãn trung tính, Buổi 20) và `buoi_kiem_tra` (Tuỳ chọn, Buổi 20). 11 khung còn lại giữ bản đã đăng. 3 khung hộp thoại (`hop_thoai_*`) chưa đăng.
- Mới đăng: GV2-02 (3), GV2-03 (5), GV2-04 (3), GV2-05 (11), GV2-06 (4), GV2-07 (5), GV2-08 (2) = 33 khung.

## Phụ lục: ghi chú GV2-01 Buổi dạy (bản nhập #914)

Mục 1–8 ở trên thắng khi khác phụ lục này.

### (a) Token: theo HMT Platform
- Laptop: control (nút, ô nhập) cao **40px** (`--control-lg`), bo góc **8px** (`--radius-lg`), chữ thân **15px**, chữ nhỏ nhất 12px.
- Hàng bảng cao **56px** (chưa có token, cần thêm).
- Nút chính `#CB4D0E` (brand-600). Nền trang `#FAF7F3`. Viền/đường kẻ `#E3DDD5`.
- Vùng bấm **≥ 44px chỉ áp cho bản điện thoại** (nút điểm danh điện thoại cao 56px, tab bar cao ≥ 56px). Laptop không ép 44px.
- Chỉ một nút chính (cam) trong mỗi vùng.

### (b) Chỗ lệch giữa BA và HMT Platform (đã làm theo HMT Platform)
| Hạng mục | BA | HMT Platform (dùng) |
|---|---|---|
| Nút chính | `#B54515` | `#CB4D0E` |
| Nền trang | `#F7F5F2` | `#FAF7F3` |
| Viền | `#DDD6CF` | `#E3DDD5` |
| Control | 48px | 40px |
| Bo góc | 12px | 8px |
| Chữ thân | 16px | 15px |
Đối chiếu khuôn với canvas HMT Platform v68 (khung BUOI02_da_chot): thanh bên, thanh trên, nhãn, hộp thoại, breadcrumb dùng đúng class `hmt-*` của v68. Không theo v68: chữ bảng 15px (v68 12,5px), hàng 56px, tiêu đề trang lớn, ô tìm nhanh trên thanh trên (riêng cổng giáo viên).

### (c) Nhãn trạng thái và màu (luôn kèm icon + chữ)
| Nhãn | Màu | Icon |
|---|---|---|
| Nháp | trung tính | bút |
| Đã chốt | info | khoá |
| Đang diễn ra | info | chấm ● |
| Done | trung tính (xám) | dấu tích tròn |
| Đúng hạn | success | dấu tích |
| Đã xuất báo cáo lớp | **trung tính (xám)** (sửa ở bản 30/11 v7, xem mục 1) | tải xuống |
| Lệch điểm danh | warning | cảnh báo |
| Còn thiếu: … | warning | cảnh báo |
| Chưa chốt danh sách | danger | cảnh báo |
| Quá hạn … | danger | cảnh báo |
| Học thử | trung tính | — |
| Đi muộn | warning (nền `--attendance-late-bg`) | đồng hồ |
| Vắng có phép | info | lịch |
Màu cam không bao giờ là màu trạng thái. «Dạy thay» (trung tính, xám) chưa vẽ ở GV2-01, sẽ vẽ ở Lịch dạy.

### (d) Điểm danh
- Bốn nút icon + một từ: ✓ **Có**, ⏱ **Muộn**, **P** **Phép**, ✕ **Vắng**; tooltip và aria-label là tên đầy đủ (Có mặt, Đi muộn, Vắng có phép, Vắng không phép). Luôn có hàng chú giải trên bảng.
- Cột **Vận hành**: chip icon 28px, chỉ xem. Chỉ chuyển **vàng kèm chữ «Lệch»** khi khác điểm danh giáo viên.
- Điện thoại: lưới 4 nút, cao 56px, chú giải gập thành nút «?» (popover chưa vẽ).
- Có mặt → Vắng: hộp xác nhận, **giữ dữ liệu nhưng không tính vào báo cáo và điểm TB; đổi lại Có mặt thì hiện lại** (luật R-V2-36).

### (e) BTVN buổi trước
Nhóm cột «BTVN buổi trước» gồm hai cột con **Trạng thái** (chọn) và **Điểm**. Ô Điểm chỉ mở khi trạng thái là Đã chấm hoặc Làm chưa xong; Không làm và Nộp sau hiện «—» (khoá). Ngăn kéo cũng dùng hai ô này, cùng dữ liệu với bảng.

### (f) Chấm theo cột
- Hàng nhóm: Thái độ / Tiếp thu kiến thức / Năng lực vận dụng. Tiêu đề cột rút gọn: Tập trung, Chủ động, Tự giác, Ghi nhớ, Hiểu, Nhận biết, Giải bài, Lập luận, Trình bày; tooltip là tên đầy đủ.
- Ô chỉ là số, không viền; ô đang gõ có viền; ô trống nét đứt; điểm ≤ 2 nền đỏ nhạt.
- Một thanh «Điền ô trống với mức [ ] cho [cột / cả bảng]» (không còn nút «Cả lớp mức…» từng cột), công tắc «Chỉ em còn thiếu». Chỉ điền ô trống, không ghi đè ô đã chấm, không chạm em vắng.
- Cột tên và Điểm TB nhận xét cố định hai bên; em vắng thu thành một dòng thấp; thanh mô tả 5 mức ở đáy theo ô đang chọn.

### (g) Báo cáo lớp và phiếu (luật «xuất báo cáo lớp theo buổi»)
- Thẻ tiến độ thứ 5 là **«Báo cáo lớp»**: «Đã xuất hh:mm» (xanh) hoặc «Chưa xuất», dòng phụ «Hạn 01/12 09:15»; khung chưa Done hiện «—», «Sau khi Done».
- Cột bảng là **«Đã xuất phiếu»**: giá trị «Đã xuất» hoặc «—» (không còn «Chưa gửi»).
- Tag Done: «Đã xuất báo cáo lớp» chỉ hiện khi đã xuất. Nút «Xuất báo cáo lớp» là **nút chính** khi buổi Done và chưa xuất; xuất rồi thì thành nút phụ **«Xuất lại»**.
- Không còn chữ «gửi PH» / «gửi phiếu». (Giữ «Gửi ticket sửa nhận xét», vì là ticket.)

### (h) Tên 9 tiêu chí
Tên 9 tiêu chí và 5 mô tả mức là **chữ mẫu theo migration 103, Admin sửa được**. Thứ tự nhóm Tiếp thu: Ghi nhớ công thức → Hiểu bản chất → Nhận biết dạng toán. Không hard-code trong giao diện.

### (i) Chỗ canvas vênh luật thì làm theo luật
- Buổi Kiểm tra 3/4/3 chỉ minh hoạ, chưa có trong BA.
- Giờ Done 22:40 và xuất 22:50 là ví dụ, không phải quy tắc.
- Nút «Xuất phiếu» của từng em khoá tới khi chấm đủ 9 tiêu chí: theo luật.
- Khung điện thoại chỉ hiện 5/8 em; chú giải «?» chưa có trạng thái mở.
- Thanh bên vẽ thu gọn để vừa bảng; hành vi mở rộng/thu gọn theo hệ thiết kế.
- Các luật hạn (hoàn tất = hết giờ + 8 giờ, điểm danh = 15 phút sau giờ bắt đầu) lấy theo BA, không theo con số trong khung.
