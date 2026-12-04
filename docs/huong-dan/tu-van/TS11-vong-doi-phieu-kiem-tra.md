---
title: Vòng đời phiếu Test
group: vai
slug: tu-van-ts11
order: 48
role: Tư vấn tuyển sinh
portals: [crm]
priority: P1
flow: ts11
screens: [TS-16, TS-17, GV-15]
checked: 2026-11-24
---

# Vòng đời phiếu Test

**Làm xong bạn có:** một phiếu đi hết các bước Nháp → Đang test → Chờ giáo viên chấm → Hoàn thành, và cơ hội tự cập nhật giai đoạn theo.
**Ai làm:** Tư vấn tuyển sinh, CSKH (giáo viên chỉ chấm điểm ở bước 5). **Màn:** Tuyển sinh → Phiếu Test → bản ghi phiếu.

> Video: [VIDEO: ts11]
> Không xem được video? Làm theo các bước dưới là đủ.

## Trước khi bắt đầu, kiểm
- [ ] Đã có phiếu «Nháp» (bài «Tạo phiếu Test từ cơ hội»).
- [ ] Phiếu đã chọn **Phòng** (khối «Lịch và phụ trách») và, nếu giáo viên sẽ chấm trong cổng Giáo viên, **GV chấm** (khối «Kết quả»).
- [ ] Bạn là người tạo, người phụ trách hoặc có quyền sửa phiếu; nếu không, các nút đổi trạng thái sẽ không hiện.

## Luật cần nhớ (lời thường)
- Thanh trạng thái chỉ **đọc**, đổi trạng thái bằng nút bên dưới. Có bốn trạng thái: **Nháp → Đang test → Chờ giáo viên chấm → Hoàn thành**. Ngoài ra có «Huỷ».
- Khi học sinh **nộp bài** (phiếu sang «Chờ giáo viên chấm»), cơ hội tự lên **L6**, nhóm con «L6A». Khi phiếu **Hoàn thành**, nhóm con tự thành «L6B» (có kết quả, cần phân loại). Bạn tự chọn L6C đến L6G (học xuất sắc … yếu) sau đó. Không tự chọn L6A, L6B.
- Muốn «Hoàn thành» chỉ cần có **điểm**; giáo viên chấm và nhận xét không bắt buộc. Phiếu không chọn GV chấm thì không hiện ở phần việc của giáo viên nào.
- Phiếu đã Hoàn thành không huỷ thẳng: phải đưa về Nháp (có lý do) rồi mới huỷ.
- Đưa phiếu về Nháp **không** kéo cơ hội lùi giai đoạn.

## Các bước
1. Mở **Phiếu Test** (menu Tuyển sinh), mở phiếu cần xử lý. Đến giờ test, bấm **«Bắt đầu test»**.
   *Bạn thấy:* thông báo «Đã bắt đầu test.», trạng thái «Đang test».
   [ẢNH: ts17-ts11-b1] [CHƯA CHỤP: cần chụp trên staging CS5]
2. Học sinh làm bài xong, bấm **«Nộp bài»**.
   *Bạn thấy:* «Đã nộp bài, chờ giáo viên chấm.», trạng thái «Chờ giáo viên chấm»; cơ hội sang L6A.
3. Nếu **GV chấm** còn trống: bấm sửa phiếu, ở khối «Kết quả» chọn «GV chấm» rồi lưu (ô nào đổi, hệ thống báo «Đã lưu.»). Giáo viên được giao sẽ chấm và nộp kết quả trong cổng Giáo viên.
   *Bạn thấy:* tên giáo viên ở ô «GV chấm».
4. Chưa nhập thì khối «Kết quả» ghi «Chưa có kết quả». Giáo viên nhập xong thì khối này hiện «Điểm», «Trình độ đề xuất», «Phân loại đề xuất», «Nhận xét». Giáo viên vắng, bạn có thể bấm **«Nhập kết quả»** thay (hộp «Nhập kết quả»: «Điểm (0–10)» bắt buộc, «Giáo viên chấm», «Trình độ đề xuất», «Phân loại đề xuất», «Nhận xét»); lịch sử ghi «nhập thay».
   *Bạn thấy:* khối «Kết quả» có điểm dạng «7,5/10».
   [ẢNH: ts17-ts11-b4] [CHƯA CHỤP: cần chụp trên staging CS5]
5. Bấm **«Hoàn thành»**. Nút mờ kèm «Cần có điểm trước khi Hoàn thành» nghĩa là phiếu chưa có điểm.
   *Bạn thấy:* «Đã hoàn thành phiếu.», trạng thái «Hoàn thành»; cơ hội sang nhóm con L6B.
6. Vào cơ hội, chọn nhóm con học lực L6C đến L6G theo kết quả (bài «Đi cơ hội qua L1–L8»). Nút «Gợi ý lớp» trên phiếu **đang mờ** (chức năng có sau khi xong màn Lớp học), nên chọn lớp theo tư vấn của giáo viên.
   *Bạn thấy:* cơ hội ở L6 với nhóm con bạn chọn.

⚠ **Huỷ phiếu:** menu «Hành động» → «Huỷ phiếu» → chọn lý do (chọn «Huỷ test, lý do khác» thì phải ghi chú). Phiếu đã huỷ chỉ xem; nút **«Mở lại»** đưa về Nháp và bắt buộc có lý do.

## Sau bước này
- **Ai làm tiếp:** bạn tư vấn lớp, lên «Tư vấn» rồi «Đăng ký học» cho cơ hội; giáo viên chấm bài ở cổng Giáo viên.
- **Bạn xem ở đâu:** Phiếu Test → lọc «Tôi tạo» / «Tôi phụ trách»; cơ hội → thẻ «Kiểm tra» hiện điểm.

## Làm nhầm thì sao
| Nhầm gì | Sửa thế nào |
|---|---|
| Bấm «Bắt đầu test» sớm | Menu «Hành động» → «Lùi về Nháp» (không cần lý do) |
| Bấm «Nộp bài» nhầm | «Lùi về Đang test» |
| Hoàn thành nhầm, hoặc nhập sai điểm | «Sửa kết quả» (lịch sử ghi từng ô đổi); muốn làm lại cả phiếu thì «Lùi về Nháp», bắt buộc lý do |
| Muốn đổi giờ test | Chỉ khi phiếu còn «Nháp»: nút «Đổi lịch» |
| Huỷ nhầm | «Mở lại» (ghi lý do) |

## Lỗi hay gặp
| Thấy câu gì | Nghĩa là | Làm gì / báo ai |
|---|---|---|
| «Chưa hoàn thành được: phiếu còn thiếu …» (HMT_THIEU_KET_QUA) | phiếu chưa có điểm | nhập điểm rồi bấm lại |
| «Điểm từ 0 đến 10, tối đa một chữ số thập phân.» (HMT_DIEM_SAI) | điểm sai dạng | nhập như 7,5 |
| «Chỉ nhập kết quả khi phiếu ở trạng thái Chờ giáo viên chấm hoặc Hoàn thành.» (HMT_PHIEU_TRANG_THAI_SAI) | phiếu chưa nộp bài | bấm «Nộp bài» trước |
| «Phiếu đã hoàn thành: đưa về Nháp (có lý do) trước rồi mới huỷ.» (HMT_PHIEU_HOAN_THANH_PHAI_VE_NHAP) | huỷ phiếu đã Hoàn thành | «Lùi về Nháp» rồi huỷ |
| «Chọn lý do huỷ phiếu.» (HMT_THIEU_LY_DO) hoặc «Chọn "Huỷ test, lý do khác" thì phải ghi chú lý do.» (HMT_THIEU_GHI_CHU) | thiếu lý do hoặc ghi chú | chọn lý do, ghi chú thêm |
| «Giáo viên chấm phải là giáo viên đang hoạt động.» (HMT_GIAO_VIEN_CHAM_SAI) | chọn giáo viên đã nghỉ | chọn người khác |
| «Phiếu đã huỷ chỉ xem được. Mở lại phiếu trước nếu cần sửa.» (HMT_PHIEU_TRANG_THAI_SAI) | sửa phiếu đã huỷ | bấm «Mở lại» |

## Hỏi đáp
- **Ai chấm bài?** Giáo viên được giao ở «GV chấm», trong cổng Giáo viên. Chỉ khi giáo viên vắng mới nhập thay.
- **Cơ hội không tự lên L6?** Cơ hội phải đang ở L5 trở xuống; đã ở L6 trở đi thì giữ nguyên giai đoạn.
- **Phiếu «Đưa về Nháp» có làm cơ hội lùi không?** Không.

## Tập trên dữ liệu mẫu
- **Cần:** `tvts1–3.cs5` (hoặc `cskh1–3.cs5`); một giáo viên mẫu để làm «GV chấm».
- **Dùng:** phiếu «[MẪU]» tạo ở bài trước. Đi hết Nháp → Hoàn thành, rồi thử «Lùi về Nháp» có lý do.

## Tự kiểm: bạn làm được khi
- [ ] Phiếu «[MẪU]» đã «Hoàn thành» và có điểm.
- [ ] Bạn nói được cơ hội nằm ở nhóm con nào sau «Nộp bài» và sau «Hoàn thành».

**Bước trước:** Tạo phiếu Test từ cơ hội · **Bước sau:** Đi cơ hội qua L1–L8 (từ L6 trở đi)
