---
title: Xem lịch dạy (ngày, tuần)
slug: giao-vien-gv2-lich-day
group: vai
order: 102
role: Giáo viên
portals: [crm, gv]
priority: P2
flow: GV2
screens: [GV-03]
checked: 2026-11-30
---

# Xem lịch dạy (ngày, tuần)

**Làm xong bạn biết:** hôm nay và tuần này bạn dạy buổi nào, giờ nào, lớp nào, buổi nào còn nợ việc.
**Ai làm:** Giáo viên, Trợ giảng. **Màn:** Thanh dưới → «Lịch dạy». **Dùng trên điện thoại.**

## Trước khi bắt đầu, kiểm
- [ ] Thanh dưới có «Lịch dạy».

## Luật cần nhớ (lời thường)
- Chỉ thấy buổi của **bạn** (nhãn «Chỉ buổi của tôi» ở đầu màn).
- Ngày có chấm đen dưới số là ngày có buổi dạy.
- Buổi trợ giảng cũng hiện, kèm chữ «Trợ giảng».
- Nhãn trên thẻ buổi (ví dụ «Còn thiếu», «Lệch điểm danh») cho biết buổi còn việc gì; vạch màu bên trái thẻ theo nhãn, xem chú giải «Viền trái theo nhãn» ở kiểu xem «Tuần». Thẻ viền đứt là buổi Nháp.

## Các bước
1. Bấm «Lịch dạy» ở thanh dưới.
   *Bạn thấy:* kiểu xem «Ngày»: dải bảy ngày của tuần này và các buổi hôm nay.
   [ẢNH: GV2/01]
2. Muốn đổi tuần, bấm mũi tên ‹ (tuần trước) hoặc › (tuần sau); bấm «Hôm nay» để về tuần hiện tại. Lịch dạy có kiểu xem «Lịch», «Danh sách» và (chỉ máy tính) «Kanban». Trong «Lịch», bấm «Tuần» để xem cả tuần; trên máy tính còn có «Tháng». «Kanban» chia cột «Nháp», «Chốt lịch», «Hoàn thành», «Huỷ» (thu gọn, bấm «Mở cột Huỷ»), mặc định 7 ngày tới, chỉ xem (không kéo thả). «Danh sách» có ba góc nhìn «Tuần này», «Việc còn nợ», «Chưa xuất báo cáo lớp»; buổi quá hạn xếp đầu; trên điện thoại chọn thêm trạng thái «Nháp», «Chốt lịch», «Hoàn thành».
3. Bấm một ngày có chấm đen (ví dụ T5 26).
   *Bạn thấy:* các buổi của ngày đó theo giờ, mỗi buổi có giờ, lớp, «Buổi 2», nhãn «Nháp», «Chốt lịch» hoặc «Hoàn thành» và các nhãn việc còn thiếu. Buổi không đánh số (ví dụ củng cố, học bù) ghi tên loại buổi.
   [ẢNH: GV2/02]
   [ẢNH: GV2/tuan]
   [ẢNH: GV2/danh-sach]
4. Bấm vào một buổi để mở trang «Buổi dạy» và làm tiếp (điểm danh, nội dung…).
   [ẢNH: GV2/03]
5. Ngày không có buổi: màn ghi «Ngày này không có buổi dạy»; tuần trống ghi «Tuần này bạn chưa có buổi dạy». Còn buổi nợ việc thì cuối kiểu xem «Ngày» có dải «… buổi còn nợ việc»; bấm vào để xem danh sách.

## Sau bước này
- **Ai làm tiếp:** không ai; đây là màn xem.
- **Bạn xem ở đâu:** buổi hôm nay cũng nằm ở «Hôm nay».

## Làm nhầm thì sao
| Nhầm gì | Sửa thế nào |
|---|---|
| Xem nhầm tuần | Bấm «Hôm nay» để về tuần hiện tại |

## Lỗi hay gặp
| Thấy câu gì | Nghĩa là | Làm gì / báo ai |
|---|---|---|
| Màn báo lỗi mạng, có nút «Thử lại» | Mạng yếu | Bấm «Thử lại» |
| Thiếu một buổi bạn đang dạy | Buổi chưa được gán cho bạn | Báo CSKH cơ sở |

## Hỏi đáp
- **Vì sao có chữ «Giờ dạy của tôi» ở góc phải?** Là đường vào màn giờ dạy (xem bài «Giờ dạy của tôi»).

## Tập trên dữ liệu mẫu
- **Cần:** tài khoản `gvtap1–3.cs5` (mỗi người một tài khoản). Bấm ảnh đại diện ở góc trên bên phải, chọn «Dữ liệu mẫu của tôi» trong menu (cổng giáo viên, /gv/du-lieu-mau), rồi tạo bộ mẫu: buổi dạy hôm nay được gán cho chính bạn. Mỗi người MỘT bộ; tập xong bấm «Xoá bộ».
- **Dùng:** các buổi mẫu trong tuần này của bộ vừa tạo.

## Tự kiểm: bạn làm được khi
- [ ] Bạn đổi được sang tuần sau và kiểu xem «Tuần».
- [ ] Bạn mở được một buổi từ lịch.

**Bước trước:** Xem buổi hôm nay
