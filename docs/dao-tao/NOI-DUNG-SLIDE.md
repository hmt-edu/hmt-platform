# Nội dung slide đào tạo HMT Platform (BẢN NHÁP chờ anh Trường duyệt)

Soạn 01/12. Đây là **nội dung** để duyệt, chưa phải slide. Nguồn: `docs/spec/01-tong-quan.md`, `docs/spec/04-luat-nghiep-vu.md` (mã luật ghi trong ngoặc để tra, **không đưa mã lên slide**), các bài trong `docs/huong-dan/`. Ví dụ dùng môn Toán và dữ liệu giả. Chưa đối chiếu từng ý trên bản thử nghiệm.

Ký hiệu: **[CHƯA LÀM]** đặc tả đã chốt nhưng đặc tả ghi chưa có trong mã (kiểm lại trước khi nói). **[CẦN CHỐT]** chờ anh quyết.

## Việc cần anh quyết khi duyệt

1. **Bao giờ bật bắt buộc nhận xét** [CẦN CHỐT]: hệ thống đang làm đúng luật. Khi tham số tắt (đang tắt trên bản thử nghiệm), buổi đã hết giờ, mọi em có điểm danh của giáo viên khớp vận hành và buổi thường có nội dung thì tự Hoàn thành, khoá nhận xét dù chưa chấm. Khi bật, còn phải đủ nhận xét (buổi kiểm tra: đủ điểm) và đã chấm bài tập buổi trước nếu có giao (R-GIO-06). Đang tắt thì dạy giáo viên chấm xong rồi mới nhập nội dung.
2. Có đưa phần **tiền** (giá, chiết khấu, hoàn phí) vào buổi chung không, hay chỉ cho nhóm bán hàng và kế toán. Đề xuất: tách buổi riêng, vì giáo viên không thấy tiền.
3. Có giới thiệu **cổng Học tập (học sinh, phụ huynh)** không. Đề xuất: chỉ nói một câu «giai đoạn sau».

## Phần 1. Giới thiệu nhanh

- HMT (Hòa Ma Toán) là trung tâm dạy thêm ở Hà Nội, dùng một hệ thống thay cho bảng tính và công cụ rời.
- Một ứng dụng, một cơ sở dữ liệu. CRM cho tuyển sinh, chăm sóc, vận hành, kế toán, quản lý. Cổng Giáo viên cho giáo viên, trợ giảng. Cổng Học tập cho học sinh, phụ huynh.
- Quyền chặn ngay trong cơ sở dữ liệu: mỗi người chỉ thấy phần việc và cơ sở của mình.
- Tiền, giờ học, mã và chuyển trạng thái do hệ thống tính; không sửa tay, không xoá lịch sử.

## Phần 2. Các phân hệ

| Phân hệ | Làm gì | Ai dùng chính |
|---|---|---|
| Tuyển sinh | Lead, cơ hội, lịch hẹn, kiểm tra đầu vào | Tuyển sinh |
| Khách hàng | Hồ sơ phụ huynh, học sinh (360°), ghi nhận liên hệ | Tuyển sinh, CSKH |
| Bán hàng | Báo giá, đơn hàng, chính sách ưu đãi | Tuyển sinh, quản lý |
| Kế toán | Phiếu thu, khoản tiền vào, công nợ, phiếu chi, đối soát | Kế toán |
| Đào tạo | Lớp, buổi học, ghi danh, quỹ giờ, điểm danh | Vận hành, quản lý cơ sở |
| Chăm sóc khách hàng | Ticket đề nghị, khiếu nại, ticket giáo viên, tái tục | CSKH |
| Cổng Giáo viên | Trang chủ, Lịch dạy, Lớp học, Hỗ trợ, Báo cáo | Giáo viên, trợ giảng |
| Báo cáo | Giáo viên trễ hạn, giờ dạy; báo cáo tổng hợp ở Looker Studio | Quản lý, Ban giám đốc |
| Cấu hình, quản trị | Danh mục, tham số, người dùng, phân quyền | Quản trị |

## Phần 3. Luồng nghiệp vụ

### 3.1 Từ người quan tâm đến học sinh vào lớp
1. Lead → cơ hội (khi lead đủ điều kiện) → hẹn và kiểm tra đầu vào.
2. Báo giá (không bắt buộc) → đơn hàng → quản lý trực tiếp duyệt.
3. Phiếu thu → quản lý trực tiếp duyệt → kế toán duyệt → khoản tiền vào.
4. Đủ mức cọc tối thiểu thì sinh ghi danh và quỹ giờ → xếp lớp.

### 3.2 Một lớp và một buổi học
1. Lớp: soạn → trình → xác nhận → duyệt. Duyệt xong tự sinh buổi từ thời khoá biểu.
2. Buổi: Nháp → Chốt lịch (chốt danh sách) → Hoàn thành; hoặc Huỷ · Không tạo lại (có tính phí), Huỷ · Được tạo lại (không tính phí).
3. Giáo viên: điểm danh → nhận xét → chấm bài tập buổi trước → nội dung buổi và bài tập mới.
4. Buổi Hoàn thành: trừ giờ theo danh sách, đóng dấu Đúng hạn hoặc Trễ hạn.
5. Giáo viên tự xuất ảnh hoặc PDF báo cáo, tự gửi vào nhóm lớp.

### 3.3 Yêu cầu và chăm sóc
1. Giáo viên gửi yêu cầu ở mục Hỗ trợ; CSKH, sale, quản lý cũng tạo được ticket.
2. Người phụ trách nhận, xử lý theo thanh bước, ghi kết quả.
3. Đổi lớp, chuyển cơ sở, bảo lưu, chuyển phí, hoàn phí, dừng học: bắt buộc qua ticket đề nghị đã duyệt.

## Phần 4. Khái niệm quan trọng theo phân hệ

**Tuyển sinh**
- **Lead:** một đầu mối quan tâm. **Cơ hội:** một khả năng đăng ký học; một lead có thể có nhiều cơ hội.
- **Giai đoạn:** lead C1–C4, cơ hội L1–L8, có nhóm con ghi tình trạng cụ thể.
- **Phiếu kiểm tra đầu vào:** tạo từ cơ hội, cho điểm và trình độ đề xuất.

**Khách hàng**
- Hồ sơ phụ huynh, học sinh dùng chung toàn hệ thống: một người một hồ sơ.
- Hồ sơ sinh tự động từ nghiệp vụ, khớp theo số điện thoại; không tạo tay.
- **Hồ sơ 360°:** ghi danh, giờ còn, lớp, điểm danh, ticket của một người ở một nơi.

**Bán hàng và kế toán**
- Bốn tầng tách biệt: Báo giá → Đơn hàng → Phiếu thu → Khoản tiền vào.
- **Số dư khách hàng:** tiền của phụ huynh còn lại để dùng cho đơn sau.
- **Công nợ** theo lịch đóng từng đợt của đơn.

**Đào tạo**
- **Ghi danh:** quyền học của một em theo một dòng đơn, gắn một **quỹ giờ**.
- **Sổ giờ:** mọi lần cộng, trừ giờ là một dòng; số dư tính từ sổ.
- **Loại buổi:** chính, củng cố, kiểm tra (trừ giờ; kiểm tra có mẫu chấm riêng); học bù, học bổ trợ (không trừ giờ).
- **Học thử:** tư cách của một em trong một buổi, miễn phí.

**Cổng Giáo viên**
- **Nhận xét 9 tiêu chí:** Thái độ, Tiếp thu kiến thức, Năng lực vận dụng; thang 1 đến 5.
- **Hạn hoàn tất:** tính từ lúc buổi kết thúc (mặc định 8 giờ).
- **Hai cột điểm danh:** giáo viên và vận hành ghi riêng.
- **Trang chủ:** buổi tiếp theo, buổi hôm nay, «Việc cần làm» (không liệt kê buổi quá hạn; xem ở «Lịch dạy» → «Việc còn nợ»), «Tuần này», «Học sinh cần chú ý», «Yêu cầu của tôi».
- **Báo cáo của tôi:** giờ dạy (có giờ theo tuần), đúng hạn (trễ trung bình từng khâu), lớp học (xu hướng nhận xét), học sinh (tiến bộ nhiều nhất), xuất báo cáo (xuất trễ); xuất được Excel (tệp CSV) và PDF (qua hộp in).
- **Lớp cần chú ý:** thẻ ở tab «Lớp học» của «Báo cáo»: lớp có chuyên cần hoặc tỉ lệ làm bài tập thấp hơn ngưỡng (mặc định 70%, quản trị chỉnh được).

**Chăm sóc khách hàng**
- Ba loại ticket: Đề nghị, Khiếu nại, Ticket giáo viên (Cần hỗ trợ hoặc Phản ánh).
- **Hạn xử lý** theo loại và mức độ.
- **Tái tục** là một dạng đề nghị.
- **Sửa ticket trên CRM:** sửa được khi ticket chưa đóng, chưa huỷ; ô «Phương án» là ghi chú nội bộ, giáo viên và phụ huynh không thấy; đổi loại ticket phải ghi lý do.

## Phần 5. Luật nghiệp vụ quan trọng

### Tuyển sinh, khách hàng
- Giai đoạn cơ hội chỉ đi tới, không lùi (R-CRM-02). Đổi nhóm con trong cùng giai đoạn được, có vài ngoại lệ (R-CRM-35). Giai đoạn lead đổi được hai chiều (R-CRM-09).
- Từ L5, cơ hội phải có ít nhất một em đủ họ tên và năm sinh (R-CRM-03).
- Trùng số điện thoại khi tạo lead, cơ hội: chỉ cảnh báo (R-V2-05).
- Xuất dữ liệu: chỉ quản trị và người được cấp quyền (R-V2-06).

### Bán hàng, tiền
- Giá và thành tiền do hệ thống tự tính (R-TIEN-13). Đơn giữ giá lúc tạo, đổi bảng giá không đổi đơn cũ (R-TIEN-14).
- Đơn đã duyệt thì khoá (R-TIEN-03). Một đơn thu được nhiều đợt (R-TIEN-04).
- Trần chiết khấu 20% chỉ cảnh báo, đã có quản lý và kế toán duyệt (R-V2-11).
- Không sửa, không xoá khoản tiền: sai thì đảo bằng khoản ngược dấu (R-TIEN-26).

### Ghi danh, giờ học
- Tạo ghi danh khi tiền vào đạt mức cọc tối thiểu (R-TIEN-20); giờ cấp theo tỉ lệ tiền đã thu, dòng tặng có ngoại lệ (R-TIEN-21).
- Có tên trong danh sách và buổi Hoàn thành thì trừ giờ, dù có mặt, đi muộn hay vắng (R-GIO-01).
- Học bù, học bổ trợ không trừ giờ (R-BUOI-01, 03, 05).
- Sổ giờ chỉ thêm dòng, không sửa, không xoá (R-GD-04).
- Quỹ giờ bằng 0 thì không điểm danh trừ giờ được vào lớp đó (R-GD-18); trường hợp «cho học trước» do quản lý cơ sở bật (R-GD-12).

### Lớp, buổi, điểm danh
- Phải duyệt lớp và có thời khoá biểu thì mới sinh buổi (R-LOP-03).
- Bốn trạng thái điểm danh: Có mặt, Đi muộn, Vắng có phép, Vắng không phép; trống là chưa điểm danh (R-DD-01).
- Ô của giáo viên quyết định trạng thái chính thức (R-DD-02).
- Sửa điểm danh sau Hoàn thành: chỉ quản lý cơ sở hoặc quản trị, bắt buộc lý do (R-GIO-07).
- CRM, buổi chưa Hoàn thành: «Hoàn thành tay» (quyền Điểm danh · Sửa; chưa đủ điều kiện thì không Hoàn thành) (R-GIO-09); «Nhập thay» điểm danh giáo viên, bắt buộc lý do (quyền Điểm danh · Duyệt; nhập thay nhận xét, điểm, BTVN chưa có màn) (R-GIO-11).
- «Hoàn thành hàng loạt» (quyền Điểm danh · Duyệt), bắt buộc lý do; buổi không đủ điều kiện bị bỏ qua (R-GIO-12).
- Đưa buổi quá hạn vào «Việc của tôi» của quản lý cơ sở (R-GIO-10) **[CHƯA LÀM]** (không thấy trong mã).

### Giáo viên
- Chỉ thấy buổi và lớp được phân công; trợ giảng có quyền như giáo viên ở lớp được phân (R-GV-08, 09).
- Không thấy học phí, công nợ, số điện thoại, thông tin phụ huynh (R-GV-13).
- Điểm trống khác điểm 0 (R-GV-02).
- Trễ hạn hiện chỉ ghi nhận và báo cáo, chưa tự tính vi phạm (R-GV-06).
- Sau Hoàn thành giáo viên không sửa điểm danh, nhận xét, điểm; cần sửa thì gửi ticket. Điểm danh do quản lý cơ sở hoặc quản trị sửa, có lý do; nhận xét do quản lý đào tạo duyệt; điểm kiểm tra do quản lý đào tạo sửa. Riêng bài tập «Nộp sau» giáo viên cập nhật thẳng được (R-V2-21, R-GV-23, R-GV-11).
- Chuyên cần = (Có mặt + Đi muộn) chia số buổi đã điểm danh; vắng có phép vẫn tính là vắng (R-GV-26).

### Chăm sóc khách hàng
- Việc làm thay đổi lớp, tiền, giờ của học sinh phải có ticket đề nghị đã duyệt (R-CS-02, R-V2-24A).
- Ai duyệt phụ thuộc nhóm yêu cầu và cấu hình (R-CS-07, R-V2-24).
- Từ chối bắt buộc ghi lý do (R-CS-05).

### Hệ thống
- Đăng nhập sai nhiều lần thì tạm khoá (R-HT-03).
- Quản trị làm được mọi việc, kể cả làm thay; lịch sử ghi rõ (R-HT-01).
- Mọi mốc ngày, giờ theo giờ Việt Nam (R-HT-07).

## Gợi ý chia buổi

| Buổi | Người nghe | Phần |
|---|---|---|
| Chung | Tất cả | 1, 2, 3 |
| Giáo viên | Giáo viên, trợ giảng | 3.2, 3.3, khái niệm và luật Giáo viên, buổi học |
| Tuyển sinh, bán hàng, kế toán | Sale, kế toán, quản lý | 3.1, Tuyển sinh, Bán hàng và tiền |
| Vận hành, chăm sóc | Vận hành, CSKH, quản lý | 3.2, 3.3, Đào tạo, Chăm sóc khách hàng |
