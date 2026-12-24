---
id: bc1
ten: Xem Báo cáo Khối Kinh doanh
vai: [truong-co-so, quan-tri]
phan_he: chung
ma_man: [BC-11, BC-12]
uu_tien: P2
cap_nhat: 2026-12-24
ma_luong: bc1
cong: crm
nguoi_viet: Code E
---

# Xem Báo cáo Khối Kinh doanh

**Làm xong bạn có:** câu trả lời cho «tháng này cơ sở (hoặc cả công ty) đang ra sao»: doanh số, học sinh mới, tái tục, nợ, nhân viên nào cần kèm.
**Ai xem:** người được cấp quyền «Báo cáo Kinh doanh · Tổng quan công ty» (xem cả công ty) hoặc «Báo cáo Kinh doanh · Chi tiết cơ sở» (xem cơ sở mình) trong ma trận quyền. **Màn:** menu **Báo cáo** → «Báo cáo» (mở ở tab mới).

Báo cáo chỉ để xem, không sửa được số. Số tính lại mỗi lần mở; bấm nút làm mới (biểu tượng vòng tròn trên thanh lọc) để lấy số mới nhất.

## Trước khi bắt đầu, kiểm
- [ ] Thanh lọc trên cùng: «Cơ sở» (chỉ có ở Chi tiết cơ sở), «Kỳ» (tháng), «So với» («Kỳ trước» hoặc «Cùng kỳ năm trước»). Đổi ô nào thì mọi số trên màn đổi theo.
- [ ] Kỳ là tháng đang chạy thì số tính **đến hôm nay**, chưa phải cả tháng.
- [ ] Một số cơ sở (ví dụ cơ sở dùng để thử) không đưa vào báo cáo; danh sách này do Admin cài trong tham số.

## Cách đi trong báo cáo
- Cột trái là menu ba cấp: **Khối Kinh doanh** → loại báo cáo → phần. «Khối giáo viên» ghi «sắp có», chưa mở được.
- **Tổng quan công ty** và **Chi tiết cơ sở** là hai tầng. Bốn màn còn lại (Doanh số HS mới, Tái tục T+2, So sánh nhân viên, Thu nợ) mở được ở cả hai tầng: dưới Tổng quan thì xem toàn công ty, dưới Chi tiết cơ sở thì xem một cơ sở.
- Mỗi thẻ có **tiêu đề là một câu kết luận** (ví dụ «Nguyễn An dẫn đầu, Trần Bình cần kèm về HS mới»). Rê chuột lên cột, thanh, chấm để đọc số cụ thể.
- Không có số trong kỳ thì thẻ ghi «Chưa có …» hoặc «Chưa có dữ liệu trong kỳ này.».
- Bấm «Về CRM» để quay lại CRM.

[ẢNH: bc1-khung]

## 1. Tổng quan công ty
**Trả lời:** cơ sở nào đang kéo, cơ sở nào tụt, so với mục tiêu tháng.
- **Kết quả:** «Doanh số tháng», «Doanh số so mục tiêu», «Học sinh mới so mục tiêu», «Doanh số 12 tháng» (mới đậm, tái tục nhạt), «Doanh số trên mỗi HS mới», «% chiết khấu trên doanh số mới».
- **Tuyển sinh:** «Số đạt từng bước» từ Lead tới Chốt, «Tỉ lệ qua từng bước» so với trung bình hệ thống, «Phiếu test hoàn thành theo học lực», «Cơ hội đã mất theo lý do», «Cohort chuyển đổi».
- **Tái tục & quy mô:** «Phiếu đến lượt tháng này», «Doanh số trên mỗi phiếu chốt», «Tái tục tiềm năng» tháng sau so mục tiêu, «Tỉ lệ dừng học giữa chừng», «Học sinh đang học cuối kỳ».
- **Lớp:** «Lớp đang chạy», «Học sinh trong lớp», «Sĩ số TB lớp chung», «% lấp đầy lớp chung», «Số lớp cần chú ý».
- Mục tiêu lấy từ **Cấu hình › Mục tiêu tháng**. Chưa đặt thì thẻ ghi «Chưa có mục tiêu doanh số tháng này».

[ẢNH: bc1-tong-quan]

## 2. Chi tiết cơ sở
**Trả lời:** trong một cơ sở, chỗ nào cần làm ngay. Chọn cơ sở ở ô «Cơ sở».
- Bốn phần như Tổng quan, đi sâu hơn: «Doanh số luỹ kế theo ngày», «HS mới theo nguồn», «% chiết khấu theo nhân viên», «Nhân viên × 3 mục tiêu»; «Tỉ lệ tái tục 12 tháng», «Lý do không tái tục», «Chuyên cần theo tuần», «Chuyên cần theo khối»; «% lấp đầy lớp chung · mỗi chấm một lớp».
- Ví dụ: chấm của lớp Toán 8 nằm thấp ở thẻ lấp đầy thì lớp đó còn nhiều chỗ trống, nên ưu tiên xếp thêm em.

[ẢNH: bc1-chi-tiet-co-so]

## 3. Doanh số, HS mới
**Trả lời:** tiền và học sinh mới đến từ đâu, ai mang về.
- Thẻ «Doanh số theo …»: chọn «Nguồn», «Nhân viên», «Khối» hoặc «Loại đơn». Mỗi dòng có doanh số mới, tái tục, tổng và tỉ trọng. Theo nguồn chỉ tính **đơn tuyển mới** (tái tục không có nguồn).
- Thẻ «Học sinh mới theo …»: chọn «Nguồn», «Nhân viên», «Khối». Mỗi em tính một lần trong kỳ.
- «Doanh số tuyển mới theo nguồn» theo từng tháng; «Nguồn nào ra tiền»: «Cơ hội», «HS mới», «Tỉ lệ chốt», «DS mỗi em» của từng nguồn.
- Đơn không ghi nguồn, nhân viên hay khối vào dòng «Chưa ghi …», đứng cuối. Cộng mọi dòng luôn bằng tổng của kỳ.
- Ví dụ: chọn «Khối», dòng Khối 8 cao nhất nghĩa là đơn môn Toán, Lý… của các em lớp 8 mang về nhiều tiền nhất.

[ẢNH: bc1-doanh-so]

## 4. Tái tục, xem trước T+2
**Trả lời:** tỉ lệ tái tục 12 tháng qua, và hai tháng tới đã có bao nhiêu em đóng tiếp sớm.
- Biểu đồ: 12 cột tháng đã qua và tháng đang xem, cộng **hai cột cuối là hai tháng tới**. Số dưới cột là «đã chốt / đến lượt». Vạch đứt là ngưỡng đạt; hai tháng tới không chấm đạt hay chưa đạt vì chưa hết hạn.
- **Cách tính:** tỉ lệ = số phiếu đã chốt ÷ số em đến lượt trong tháng (không tính em dừng học). Mỗi em chỉ tính vào tháng em ấy đến lượt.
  - Ví dụ: em học Toán dự kiến hết giờ tháng sau, phụ huynh đóng tiếp ngay tháng này. Tỉ lệ tái tục tính vào **tháng sau** (cột «tái tục sớm»); doanh số tái tục tính vào **tháng này** (tiền về tháng này).
- Bảng «Tái tục sớm theo nhân viên»: mỗi dòng là người phụ trách phiếu tái tục, cột «đến lượt», «Đã chốt sớm», «Tỉ lệ» cho từng tháng tới. Dòng «Cả cơ sở» (hoặc «Cả công ty») là số của cả phạm vi.

[ẢNH: bc1-tai-tuc]

## 5. So sánh nhân viên
**Trả lời:** ai đang đi đúng nhịp mục tiêu, ai cần kèm.
- Thẻ «Đạt so mục tiêu tháng»: chọn «Chỉ số» là «HS mới», «DS mới», «Tỉ lệ tái tục» hoặc «DS tái tục». **Vạch đứt** là phần mục tiêu lẽ ra đạt đến hôm nay; thanh vượt vạch là đúng nhịp. Tỉ lệ tái tục không cộng dồn theo ngày nên không có vạch.
- Thẻ «Tỉ lệ chốt sau test»: số em đã test và số em chốt của từng người, để tách lỗi tư vấn khỏi lỗi thiếu khách.
- «Bảng tổng hợp»: mỗi nhân viên một dòng, đủ 4 mục tiêu (dạng «đạt / mục tiêu»), «Tổng doanh số», «Cơ hội đang giữ». Ô vàng là gần đạt, ô đỏ là chậm rõ.
- Dòng tổng là số của cả phạm vi (gồm cả đơn không có nhân viên), nên có thể lớn hơn cộng các dòng.

[ẢNH: bc1-so-sanh-nhan-vien]

## 6. Thu nợ
**Trả lời:** còn bao nhiêu tiền phải thu, bao nhiêu đã quá hạn, tháng này thu được bao nhiêu nợ.
- Bốn ô đầu:
  - «Còn phải thu»: tiền các đợt đóng chưa thu của đơn đã duyệt, kèm số học sinh. **Cùng số với màn Kế toán › Công nợ.**
  - «Đã quá hạn»: phần đã qua ngày hạn, kèm tỉ lệ trên số phải thu.
  - «Thu nợ được trong tháng»: tiền về trong tháng cho các khoản **đã quá hạn lúc thu**, so với tháng trước.
  - «Thu đúng hạn»: trong các đợt có hạn trong tháng (tới hôm nay), phần tiền thu trước hoặc đúng ngày hạn.
- Bấm vào ô số: mở màn Công nợ đã lọc sẵn (ở Chi tiết cơ sở thì lọc đúng cơ sở đang xem).
- «Nợ theo số ngày quá hạn» (chưa đến hạn, rồi từng nhóm ngày quá hạn), «Nợ theo nhân viên phụ trách» (đơn vị triệu đồng), «Nợ thu được» theo tháng.
- «Khoản cần gọi trước»: các đợt quá hạn lâu nhất, có «Học sinh», «Khối», «Còn nợ», «Quá hạn», «Phụ trách». Ví dụ: em học Toán 9 nợ đợt 2 đã quá 45 ngày đứng đầu bảng thì gọi phụ huynh em đó trước.
- Nhân viên phụ trách nợ là người phụ trách cơ hội hoặc phiếu tái tục của đơn; đơn không có thì là người tạo đơn.

[ẢNH: bc1-thu-no]

## Sau bước này
- **Ai làm tiếp:** Trưởng cơ sở kèm nhân viên đang chậm nhịp; CSKH gọi các khoản cần gọi trước; Admin chỉnh mục tiêu ở **Cấu hình › Mục tiêu tháng** nếu mục tiêu sai.
- **Số lệch với màn nghiệp vụ?** Thu nợ phải khớp màn Công nợ cùng cơ sở, cùng ngày. Lệch thì chụp màn cả hai và gửi ticket cho Admin.
