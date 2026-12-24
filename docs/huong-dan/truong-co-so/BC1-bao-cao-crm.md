---
id: bc1-bao-cao-crm
ten: Xem báo cáo trên CRM (tổng quan, giáo viên trễ hạn, giờ dạy)
vai: [truong-co-so]
phan_he: bao-cao
ma_man: [BC-01, BC-08, BC-09]
uu_tien: P2
cap_nhat: 2026-11-30
ma_luong: bc1
cong: crm
nguoi_viet: Code D
di_thu: chưa
---

# Xem báo cáo trên CRM

**Làm xong bạn biết:** xem số tổng quan theo khoảng ngày, ai có buổi trễ hạn trong tháng, và giờ dạy của giáo viên, trợ giảng.
**Ai làm:** người được cấp quyền xem Báo cáo. **Màn:** menu «Báo cáo».

## Trước khi bắt đầu, kiểm
- [ ] Menu có «Báo cáo». Không thấy thì phân hệ chưa bật ở cơ sở hoặc bạn chưa được cấp quyền: báo Admin.

## Luật cần nhớ (lời thường)
- Ô «Cơ sở» chỉ hiện khi bạn xem được nhiều hơn một cơ sở.
- Giờ dạy tính cho người dạy thật, chỉ buổi đã hoàn thành, theo thời lượng buổi; buổi huỷ không tính. Tháng tính theo ngày buổi diễn ra.
- Báo cáo trễ hạn chỉ ghi số liệu. Hệ thống không tự tính vi phạm và không đề ra mức xử lý.

## Các bước
1. Vào «Báo cáo» → «Tổng quan Ban giám đốc». Chọn «Thời gian» (mở màn là tháng này) và «Cơ sở» nếu có.
   *Bạn thấy:* bốn thẻ «Học sinh đang học», «Doanh thu ghi nhận», «Tiền đã thu», «Quỹ giờ còn quy ra tiền». Số học sinh tính theo tình trạng tại ngày xem; học sinh đang bảo lưu ghi riêng, không cộng vào. Giờ đã dạy của ghi danh nạp từ hệ thống cũ chưa có giá thì chưa tính vào doanh thu, màn có dòng báo.
2. Vào «Giáo viên trễ hạn», chọn «Tháng».
   *Bạn thấy:* số người có buổi trễ, số buổi trễ hạn, tổng giờ trễ và bảng từng người. Người được phép xuất có nút «Xuất CSV».
3. Vào «Giờ dạy giáo viên», chọn «Tháng».
   *Bạn thấy:* «Tổng giờ dạy», số giáo viên, trợ giảng có giờ, bảng giờ theo người và loại buổi, và nhãn «Đã chốt» hoặc «Chưa chốt».
4. Chỉ người được phép mới có nút «Chốt tháng». Đọc kỹ hộp xác nhận rồi mới bấm «Chốt tháng».

⚠ **Chốt giờ dạy không sửa lại được.** Sửa buổi sau khi chốt thì phần chênh lệch đưa vào tháng sau. Hộp xác nhận ghi phạm vi «Tất cả cơ sở».

## Sau bước này
- **Ai làm tiếp:** người phụ trách nhân sự, lương dùng số của tháng đã chốt theo quy định của HMT.

## Làm nhầm thì sao
| Nhầm gì | Sửa thế nào |
|---|---|
| Xem nhầm tháng hoặc cơ sở | Đổi ô «Tháng», «Cơ sở» |
| Đã bấm «Chốt tháng» nhầm | Không mở lại được; báo Admin |

## Lỗi hay gặp
| Thấy câu gì | Nghĩa là | Làm gì / báo ai |
|---|---|---|
| «Không tải được báo cáo» | Lỗi mạng hoặc không đủ quyền | Bấm «Thử lại»; vẫn lỗi thì chụp câu báo gửi Admin |
| «Tháng này chưa có buổi dạy» | Chưa buổi nào hoàn thành trong tháng | Chọn tháng khác |
| «Tháng này không có buổi trễ hạn» | Không ai trễ hạn | Không cần làm gì |

## Tự kiểm: bạn làm được khi
- [ ] Bạn đổi được tháng và đọc được tổng giờ dạy.
- [ ] Bạn nói được vì sao không nên bấm «Chốt tháng» khi số chưa kiểm.
