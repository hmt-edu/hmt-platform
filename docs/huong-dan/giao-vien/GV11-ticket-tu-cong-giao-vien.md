---
title: Tạo ticket và xem ticket của lớp mình
slug: giao-vien-gv11-ticket-tu-cong-giao-vien
group: vai
order: 111
role: Giáo viên
portals: [crm, gv]
priority: P2
flow: GV11
screens: [GV-14]
checked: 2026-11-30
---

# Tạo ticket và xem ticket của lớp mình

**Làm xong bạn biết:** báo được việc cần cơ sở xử lý (học bù, cơ sở vật chất, học sinh nghỉ nhiều) và theo dõi trạng thái.
**Ai làm:** Giáo viên, Trợ giảng. **Màn:** Thanh dưới → «Hỗ trợ».

## Trước khi bắt đầu, kiểm
- [ ] Bạn đã chọn đúng lớp cần báo.

## Luật cần nhớ (lời thường)
- Giáo viên chỉ **tạo và theo dõi**; cơ sở xử lý.
- Không thấy số tiền và ghi chú nội bộ.
- Màn «Hỗ trợ» có ô tìm (mã, tiêu đề, tên học sinh), «Filters» (trạng thái, loại, mức độ, nhóm, lớp), ô ngày tạo, «Group By», «Favorites» và các nút «Đang mở», «Chờ thông tin», «Đã xử lý, chờ xác nhận». Máy tính chuyển được giữa «Danh sách» và «Kanban» (chỉ xem).
- «Tính chất» do hệ thống tự gán theo nhóm con, bạn không chọn.
- Nhãn «Người tạo: Tôi và lớp của tôi» chỉ để cho biết bạn đang xem gì, không bấm đổi được. Nút «Tài liệu hướng dẫn» mở trang hướng dẫn.

## Các bước
1. Bấm «Hỗ trợ».
   *Bạn thấy:* các yêu cầu bạn tạo và yêu cầu gắn với lớp của bạn. Kiểu «Bảng» có mã, yêu cầu, tính chất, mức độ, lớp, trạng thái, hạn xử lý, người phụ trách.
   [ẢNH: GV11/bang]
2. Muốn xem theo trạng thái, bấm «Kanban». Không kéo thả được: người phụ trách đổi trạng thái.
   [ẢNH: GV11/kanban]
3. Bấm «Tạo yêu cầu». Chọn nhóm, nhóm con (hệ thống tự gắn «Tính chất» và «Mức độ»), chọn lớp; chọn thêm buổi, học sinh nếu cần; nhập «Tiêu đề» và «Mô tả» (bắt buộc). Với «Sửa điểm danh», «Sửa nhận xét», «Học kém», «Nghỉ nhiều» phải chọn học sinh. Mỗi ô chọn có tên ở trên; chọn «Nhóm» trước thì ô «Nhóm con» mới có mục. Khung «Sau khi gửi» cho biết «Người nhận» và «Hạn xử lý» (giờ ví dụ).
   [ẢNH: GV11/tao]
4. Bấm «Gửi yêu cầu».
   *Bạn thấy:* thông báo «Đã gửi yêu cầu» kèm mã, rồi trang chi tiết của yêu cầu đó.

## Mở form đã điền sẵn
Mở form tạo yêu cầu từ trang của lớp thì lớp được điền sẵn. Cần CSKH gọi cho gia đình một em: mở hồ sơ của em đó, bấm «Nhờ CSKH liên hệ».
*Bạn thấy:* form có câu «Điền sẵn từ Hồ sơ học sinh.», đã chọn nhóm «Học sinh», nhóm con «Nhờ liên hệ phụ huynh», lớp và học sinh. Bạn vẫn đổi được; chỉ còn nhập «Tiêu đề», «Mô tả» rồi «Gửi yêu cầu». Không ghi số điện thoại phụ huynh vào «Mô tả».

## Theo dõi và trả lời
1. Mở một yêu cầu bạn tạo hoặc được giao. Đầu trang có thanh 5 bước «Mới» → «Đã giao» → «Đang xử lý» → «Đã xử lý» → «Đã đóng», chỉ để xem (đổi bước do người xử lý). Yêu cầu gắn buổi thì có dòng «Buổi».
2. Trả lời ở mục «Trao đổi»: máy tính gõ ô «Phản hồi» rồi bấm «Gửi phản hồi»; điện thoại gõ ở ô dính đáy màn và bấm nút gửi (biểu tượng).
3. Khi người phụ trách đã xử lý: bấm «Xác nhận đã ổn» để đóng, hoặc «Chưa ổn, mở lại», ghi «Lý do», bấm «Mở lại».

## Sau bước này
- **Ai làm tiếp:** CSKH cơ sở nhận và xử lý ticket.
- **Bạn xem ở đâu:** «Hỗ trợ».

## Làm nhầm thì sao
| Nhầm gì | Sửa thế nào |
|---|---|
| Chọn nhầm nhóm trước khi gửi | Đổi lại nhóm rồi gửi |
| Bấm «Huỷ» | Quay về danh sách, không tạo ticket |

## Lỗi hay gặp
| Thấy câu gì | Nghĩa là | Làm gì / báo ai |
|---|---|---|
| Thiếu tiêu đề hoặc mô tả | Ô bắt buộc còn trống | Nhập đủ rồi gửi lại |

## Hỏi đáp
- **Tạo xong sửa được không?** Chưa có nút sửa. Cần bổ sung thì gửi «Phản hồi» trong yêu cầu đó.

## Tập trên dữ liệu mẫu
- **Cần:** tài khoản `gvtap1–3.cs5` (mỗi người một tài khoản). Bấm ảnh đại diện ở góc trên bên phải, chọn «Dữ liệu mẫu của tôi» trong menu (cổng giáo viên, /gv/du-lieu-mau), rồi tạo bộ mẫu: buổi dạy hôm nay được gán cho chính bạn. Mỗi người MỘT bộ; tập xong bấm «Xoá bộ».
- **Dùng:** một lớp mẫu trong bộ vừa tạo. Ghi «[MẪU]» đầu tiêu đề khi tập.

## Tự kiểm: bạn làm được khi
- [ ] Bạn mở được màn «Tạo yêu cầu» và nói được ô nào bắt buộc.
- [ ] Bạn tìm được ticket của lớp mình.

**Bước trước:** Lớp của tôi
