# GHI CHÚ CHO CODE — GV2-01 Buổi dạy

## (a) Token: theo HMT Platform
- Laptop: control (nút, ô nhập) cao **40px** (`--control-lg`), bo góc **8px** (`--radius-lg`), chữ thân **15px**, chữ nhỏ nhất 12px.
- Hàng bảng cao **56px** (chưa có token, cần thêm).
- Nút chính `#CB4D0E` (brand-600). Nền trang `#FAF7F3`. Viền/đường kẻ `#E3DDD5`.
- Vùng bấm **≥ 44px chỉ áp cho bản điện thoại** (nút điểm danh điện thoại cao 56px, tab bar cao ≥ 56px). Laptop không ép 44px.
- Chỉ một nút chính (cam) trong mỗi vùng.

## (b) Chỗ lệch giữa BA và HMT Platform (đã làm theo HMT Platform)
| Hạng mục | BA | HMT Platform (dùng) |
|---|---|---|
| Nút chính | `#B54515` | `#CB4D0E` |
| Nền trang | `#F7F5F2` | `#FAF7F3` |
| Viền | `#DDD6CF` | `#E3DDD5` |
| Control | 48px | 40px |
| Bo góc | 12px | 8px |
| Chữ thân | 16px | 15px |
Đối chiếu khuôn với canvas HMT Platform v68 (khung BUOI02_da_chot): thanh bên, thanh trên, nhãn, hộp thoại, breadcrumb dùng đúng class `hmt-*` của v68. Không theo v68: chữ bảng 15px (v68 12,5px), hàng 56px, tiêu đề trang lớn, ô tìm nhanh trên thanh trên (riêng cổng giáo viên).

## (c) Nhãn trạng thái và màu (luôn kèm icon + chữ)
| Nhãn | Màu | Icon |
|---|---|---|
| Nháp | trung tính | bút |
| Đã chốt | info | khoá |
| Đang diễn ra | info | chấm ● |
| Done | trung tính (xám) | dấu tích tròn |
| Đúng hạn | success | dấu tích |
| Đã xuất báo cáo lớp | success | tải xuống |
| Lệch điểm danh | warning | cảnh báo |
| Còn thiếu: … | warning | cảnh báo |
| Chưa chốt danh sách | danger | cảnh báo |
| Quá hạn … | danger | cảnh báo |
| Học thử | trung tính | — |
| Đi muộn | warning (nền `--attendance-late-bg`) | đồng hồ |
| Vắng có phép | info | lịch |
Màu cam không bao giờ là màu trạng thái. «Dạy thay» (trung tính, xám) chưa vẽ ở GV2-01, sẽ vẽ ở Lịch dạy.

## (d) Điểm danh
- Bốn nút icon + một từ: ✓ **Có**, ⏱ **Muộn**, **P** **Phép**, ✕ **Vắng**; tooltip và aria-label là tên đầy đủ (Có mặt, Đi muộn, Vắng có phép, Vắng không phép). Luôn có hàng chú giải trên bảng.
- Cột **Vận hành**: chip icon 28px, chỉ xem. Chỉ chuyển **vàng kèm chữ «Lệch»** khi khác điểm danh giáo viên.
- Điện thoại: lưới 4 nút, cao 56px, chú giải gập thành nút «?» (popover chưa vẽ).
- Có mặt → Vắng: hộp xác nhận, **giữ dữ liệu nhưng không tính vào báo cáo và điểm TB; đổi lại Có mặt thì hiện lại** (luật R-V2-36).

## (e) BTVN buổi trước
Nhóm cột «BTVN buổi trước» gồm hai cột con **Trạng thái** (chọn) và **Điểm**. Ô Điểm chỉ mở khi trạng thái là Đã chấm hoặc Làm chưa xong; Không làm và Nộp sau hiện «—» (khoá). Ngăn kéo cũng dùng hai ô này, cùng dữ liệu với bảng.

## (f) Chấm theo cột
- Hàng nhóm: Thái độ / Tiếp thu kiến thức / Năng lực vận dụng. Tiêu đề cột rút gọn: Tập trung, Chủ động, Tự giác, Ghi nhớ, Hiểu, Nhận biết, Giải bài, Lập luận, Trình bày; tooltip là tên đầy đủ.
- Ô chỉ là số, không viền; ô đang gõ có viền; ô trống nét đứt; điểm ≤ 2 nền đỏ nhạt.
- Một thanh «Điền ô trống với mức [ ] cho [cột / cả bảng]» (không còn nút «Cả lớp mức…» từng cột), công tắc «Chỉ em còn thiếu». Chỉ điền ô trống, không ghi đè ô đã chấm, không chạm em vắng.
- Cột tên và Điểm TB nhận xét cố định hai bên; em vắng thu thành một dòng thấp; thanh mô tả 5 mức ở đáy theo ô đang chọn.

## (g) Báo cáo lớp và phiếu (luật «xuất báo cáo lớp theo buổi»)
- Thẻ tiến độ thứ 5 là **«Báo cáo lớp»**: «Đã xuất hh:mm» (xanh) hoặc «Chưa xuất», dòng phụ «Hạn 01/12 09:15»; khung chưa Done hiện «—», «Sau khi Done».
- Cột bảng là **«Đã xuất phiếu»**: giá trị «Đã xuất» hoặc «—» (không còn «Chưa gửi»).
- Tag Done: «Đã xuất báo cáo lớp» chỉ hiện khi đã xuất. Nút «Xuất báo cáo lớp» là **nút chính** khi buổi Done và chưa xuất; xuất rồi thì thành nút phụ **«Xuất lại»**.
- Không còn chữ «gửi PH» / «gửi phiếu». (Giữ «Gửi ticket sửa nhận xét», vì là ticket.)

## (h) Tên 9 tiêu chí
Tên 9 tiêu chí và 5 mô tả mức là **chữ mẫu theo migration 103, Admin sửa được**. Thứ tự nhóm Tiếp thu: Ghi nhớ công thức → Hiểu bản chất → Nhận biết dạng toán. Không hard-code trong giao diện.

## (i) Chỗ canvas vênh luật thì làm theo luật
- Buổi Kiểm tra 3/4/3 chỉ minh hoạ, chưa có trong BA.
- Giờ Done 22:40 và xuất 22:50 là ví dụ, không phải quy tắc.
- Nút «Xuất phiếu» của từng em khoá tới khi chấm đủ 9 tiêu chí: theo luật.
- Khung điện thoại chỉ hiện 5/8 em; chú giải «?» chưa có trạng thái mở.
- Thanh bên vẽ thu gọn để vừa bảng; hành vi mở rộng/thu gọn theo hệ thiết kế.
- Các luật hạn (hoàn tất = hết giờ + 8 giờ, điểm danh = 15 phút sau giờ bắt đầu) lấy theo BA, không theo con số trong khung.
