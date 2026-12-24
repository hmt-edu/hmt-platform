---
id: dt17
ten: Kiểm giờ ghi danh nạp từ dữ liệu cũ («Cần kiểm giờ»)
vai: [truong-co-so, ke-toan]
phan_he: dao-tao
ma_man: [GD-01, GD-02, GD-05]
uu_tien: P1
cap_nhat: 2026-12-25
ma_luong: dt17
cong: crm
nguoi_viet: Code E
---

# Kiểm giờ ghi danh nạp từ dữ liệu cũ («Cần kiểm giờ»)

**Làm xong bạn có:** ghi danh nạp từ file cũ có số giờ đúng, đã gỡ dấu «Cần kiểm giờ», và Dừng học, Chuyển phí, Hoàn học phí mở lại được.
**Ai làm:** Trưởng cơ sở, hoặc Kế toán (người có quyền Điều chỉnh giờ ở cơ sở của ghi danh). **Màn:** Đào tạo → Ghi danh, rồi hồ sơ ghi danh.

## «Cần kiểm giờ» là gì

- Khi nạp từ file Học phí cũ, một số em có giờ không chắc đúng: file ghi giờ còn lại **âm**, để trống giờ, hoặc còn tiền mà không còn giờ. Hệ thống vẫn nạp các em này với **0 giờ** và gắn dấu vàng «Cần kiểm giờ».
- Số giờ của file cũ được giữ lại để đối chiếu. Chỉ nhân viên thấy số này; giáo viên, học sinh, phụ huynh không thấy.
- Khi dấu còn bật: **Dừng học, Chuyển phí, Hoàn học phí bị khoá**. Điểm danh, học bình thường vẫn được.
- «Điều chỉnh giờ» **không gỡ dấu**. Chỉ nút «Đã kiểm» gỡ dấu.

## Trước khi bắt đầu, kiểm

- [ ] Ô «Cơ sở» đúng cơ sở bạn quản lý.
- [ ] Bạn có file Học phí cũ, hoặc sổ của cơ sở, để đối lại giờ của em.

## Các bước

1. Vào Đào tạo → Ghi danh. Ở hàng lọc nhanh, bấm chip «Cần kiểm giờ» (có số kèm theo, ví dụ «Cần kiểm giờ 12»).
   _Bạn thấy:_ chỉ các ghi danh còn dấu. Cột giờ còn lại có nhãn vàng «Cần kiểm giờ» cạnh số giờ.
   Muốn xem số của file cũ ngay trên danh sách: bấm «Cột», bật «Giờ theo file cũ».
   [ẢNH: dt17-b1]
2. Bấm vào một dòng, ví dụ em Nguyễn Minh An học Toán 8. Xem khối «Quỹ giờ».
   _Bạn thấy:_ khung vàng «Cần kiểm giờ», với câu «Ghi danh nạp từ dữ liệu cũ, giờ chưa chắc đúng.» và một dòng số của file cũ, ví dụ «File cũ: âm 3 giờ», «File cũ: còn 6 giờ» hoặc «File cũ: file không ghi giờ».
   [ẢNH: dt17-b2]
3. Đối lại với sổ của cơ sở, rồi chọn đúng tình huống ở mục dưới (điền sai, học quá thật, chưa kiểm kịp).
4. Đối xong, giờ đã đúng: bấm «Đã kiểm». Ở hộp «Đã kiểm giờ», ghi «Ghi chú (đã đối với gì)» (bắt buộc), ví dụ «Đối sổ điểm danh lớp Toán 8A tháng 11». Bấm «Đã kiểm».
   _Bạn thấy:_ thông báo «Đã kiểm giờ»; khung vàng mất, thay bằng dòng chữ nhỏ «Đã kiểm giờ · tên người · giờ · ghi chú». Giờ đầu kỳ được chốt theo sổ giờ lúc bấm (gồm các lần Điều chỉnh giờ).
   [ẢNH: dt17-b4]

Lớp học cũng hiện nhãn «Cần kiểm giờ» ở danh sách học sinh của lớp, để biết em nào trong lớp còn chưa kiểm.

## Ba tình huống

**a. File cũ điền sai** (em thật ra còn giờ, file ghi nhầm).

- Ở khối «Quỹ giờ», bấm «Điều chỉnh giờ» → «Cộng giờ», nhập «Số giờ», ghi «Lý do» (ví dụ «File Học phí ghi nhầm, sổ lớp còn 6 giờ»). Bấm «Cộng … giờ».
- Tiền còn lại cũng sai thì báo Kế toán «Sửa tiền đầu kỳ» (bài TC11).
- Xong cả giờ lẫn tiền thì bấm «Đã kiểm».

**b. Em học quá thật** (đã học hết giờ đã đóng, vẫn học thêm).

- Học tiếp: lập đơn tái phí như bình thường, thu tiền, rồi ở ghi danh mới «Điều chỉnh giờ» → «Trừ giờ» đúng số giờ em đã học quá. Ghi danh cũ bấm «Đã kiểm», ghi chú «Học quá 3 giờ, đã trừ ở gói mới».
- Không học tiếp: bấm «Đã kiểm» trước (Dừng học bị khoá khi còn dấu), rồi làm Dừng học.

**c. Chưa kiểm kịp** (em vẫn đến lớp mà chưa đối xong).

- Cộng tạm giờ cho 1–2 buổi bằng «Điều chỉnh giờ» → «Cộng giờ», «Lý do» ghi rõ «Cộng tạm, chưa kiểm xong». Em học được tiếp.
- Dấu vẫn giữ, nên chưa Dừng học, Hoàn được. Kiểm xong thì sửa lại giờ nếu cần và bấm «Đã kiểm».

## Lỗi thường gặp

- «Cần kiểm giờ: giờ của ghi danh nạp này chưa được kiểm…» khi Dừng học hoặc Chuyển phí: ghi danh còn dấu. Đối giờ, bấm «Đã kiểm» rồi làm lại.
- Bấm «Đã kiểm» bị chặn vì giờ đầu kỳ bằng 0 mà ghi danh có tiền đầu kỳ: không tính được đơn giá một giờ. Cộng giờ cho đúng (hoặc nhờ Kế toán sửa tiền) rồi bấm lại.
- Không thấy nút «Đã kiểm», «Điều chỉnh giờ»: bạn không có quyền ở cơ sở này. Nhờ Trưởng cơ sở hoặc Kế toán của cơ sở.

## Sau bước này

- **Ai làm tiếp:** Kế toán sửa tiền đầu kỳ nếu tiền sai (bài TC11). CSKH làm Dừng học, Chuyển phí khi cần.
- **Bạn xem ở đâu:** chip «Cần kiểm giờ» hết số là cơ sở đã kiểm xong.
