---
id: dt10
ten: Đổi giáo viên hoặc lịch cố định của lớp đã duyệt
vai: [cskh, truong-co-so]
phan_he: dao-tao
ma_man: [LOP-07, LOP-10]
uu_tien: P2
cap_nhat: 2026-11-24
ma_luong: dt10
cong: crm
nguoi_viet: Code D
---

# Đổi giáo viên hoặc lịch cố định của lớp đã duyệt

**Làm xong bạn có:** lớp đã duyệt đổi sang giáo viên, giờ, phòng hoặc thứ mới kể từ một ngày bạn chọn; các buổi chưa diễn ra được sinh lại theo lịch mới.
**Ai làm:** CSKH, Trưởng cơ sở có quyền sửa lớp. **Màn:** Đào tạo → Lớp học → bản ghi lớp → «Sửa».

## Trước khi bắt đầu, kiểm
- [ ] Lớp đang ở **«Đã duyệt»**. Lớp chưa duyệt thì sửa theo bài «Tạo lớp, thời khoá biểu và trình duyệt».
- [ ] Bạn biết **từ ngày nào** áp dụng (không sớm hơn hôm nay) và đã báo giáo viên, phụ huynh.
- [ ] Chỉ đổi **một buổi** (dạy thay, dời một buổi)? Đừng dùng bài này: xem bài «Huỷ buổi và dời một buổi» hoặc đổi giáo viên ngay trên buổi đó.

## Luật cần nhớ (lời thường)
- Lớp đã duyệt sửa được **Time Table** (giáo viên, trợ giảng, phòng, giờ, thứ, cách lặp), **CSKH phụ trách**, **Sĩ số tối đa**, mã lớp cũ, khung chương trình, bài bắt đầu, hình thức học và nhóm lớp. Cơ sở, năm học, môn, khối, phân loại, trình độ, tổng số buổi và ngày khai giảng vẫn khoá.
- **Đổi lịch** thì phải chọn **«Áp dụng thay đổi Time Table từ ngày»**. Buổi trước ngày đó, buổi đã diễn ra và buổi đã chỉnh tay giữ nguyên; các buổi chưa diễn ra từ ngày đó được sinh lại. Chỉ sửa thông tin (không đổi lịch) thì không cần chọn ngày.
- Bạn nên bấm **«Xem trước số buổi đổi»** trước khi lưu để biết bao nhiêu buổi sẽ đổi.
- Xếp phòng sai luật phòng học hoặc trùng giờ giáo viên thì **không lưu được**.

## Các bước
1. Mở **Đào tạo → Lớp học**, bấm vào lớp cần đổi, rồi bấm **«Sửa»**.
   *Bạn thấy:* màn «Sửa lớp» với dòng «Đã duyệt» và lời nhắc «Lớp đã duyệt: sửa được Time Table (đổi lịch thì chọn ngày áp dụng…)», kèm danh sách ô sửa được và lý do các ô còn lại bị khoá.
   [ẢNH: dt10-b1]
2. Kéo xuống mục **«Time Table»**.
   *Bạn thấy:* ô **«Áp dụng thay đổi Time Table từ ngày»** và các tab thứ trong tuần.
   [ẢNH: dt10-b2]
3. Chọn **ngày áp dụng**.
4. Ở tab đúng thứ, sửa khung giờ: «Giờ bắt đầu», «Giờ kết thúc», «Giáo viên», «Trợ giảng», «Phòng», «Cách lặp (tuần)», «Buổi đầu». Đổi **giáo viên của cả lớp** thì đổi ở cột «Giáo viên» của từng khung. Cần thêm khung thì bấm «Thêm khung giờ», bỏ khung thì bấm «Xoá».
5. Bấm **«Xem trước số buổi đổi»**.
   *Bạn thấy:* một dòng cho biết số buổi chưa diễn ra sẽ bị đổi.
   [ẢNH: dt10-b3]
6. Nếu đúng ý, bấm **«Lưu thay đổi»**.
   *Bạn thấy:* quay về bản ghi lớp; mở «Buổi học» thấy các buổi từ ngày áp dụng theo lịch mới. Nếu sai luật phòng học hoặc trùng giờ giáo viên thì hiện lý do và không lưu được.

⚠ Chưa chụp được bước bị chặn vì phòng hoặc giáo viên.

## Sau bước này
- **Ai làm tiếp:** báo giáo viên mới và phụ huynh về lịch mới (hệ thống không tự báo).
- **Bạn xem ở đâu:** «Đào tạo → Lịch tuần cơ sở» (bài «Lịch tuần cơ sở và học sinh của lớp») và «Buổi học» lọc theo lớp.

## Làm nhầm thì sao
| Nhầm gì | Sửa thế nào |
|---|---|
| Đổi nhầm lịch | sửa lại Time Table lần nữa, chọn ngày áp dụng từ hôm nay trở đi |
| Chọn sai ngày áp dụng | sửa lại lần nữa; buổi đã diễn ra không đổi lại được |
| Cần sửa thông tin đã khoá (môn, khối, trình độ...) | nhờ quản lý cơ sở; thường phải huỷ lớp và tạo lớp mới |

## Lỗi hay gặp
| Thấy câu gì | Nghĩa là | Làm gì / báo ai |
|---|---|---|
| «Ngày áp dụng không được sớm hơn hôm nay.» (mã HMT_LOP_NGAY_AP_DUNG_SAI) | chọn ngày quá khứ | chọn từ hôm nay trở đi |
| «Lớp đã duyệt không sửa được ngày khai giảng, tổng số buổi và các trường tạo mã lớp.» (mã HMT_LOP_DA_KHOA) | gửi thay đổi vào ô đang khoá | sai trường tạo mã thì huỷ lớp và tạo lớp mới |
| «Lớp đã đóng hoặc đã huỷ không sửa được thời khoá biểu.» (mã HMT_LOP_DA_KHOA) | lớp không còn hoạt động | không sửa; tạo lớp mới nếu cần |
| «Giờ kết thúc phải sau giờ bắt đầu.» (mã HMT_BUOI_GIO_SAI) | nhập ngược giờ | sửa lại khung giờ |

## Tập trên dữ liệu mẫu
- **Cần:** tài khoản CSKH giả (cskh1–3.cs5).
- **Dùng:** lớp Toán mẫu đã duyệt do bạn tạo trong «Dữ liệu mẫu của tôi». Chọn ngày áp dụng là ngày mai, bấm «Xem trước số buổi đổi». Chỉ lưu trên lớp «[MẪU]» của bạn, không sửa lớp của người khác.

## Tự kiểm: bạn làm được khi
- [ ] Bạn nói được buổi nào đổi, buổi nào giữ nguyên.
- [ ] Bạn đã xem trước số buổi đổi trước khi lưu.

## Hỏi đáp
- **Muốn đổi giáo viên cả lớp thì làm ở đâu?** Ở «Sửa» lớp, mục Time Table, cột «Giáo viên» của từng khung, kèm ngày áp dụng.
- **Đổi giáo viên chỉ một buổi?** Mở buổi đó và dùng «Đổi giáo viên» (bài «Đổi giáo viên hoặc trợ giảng một buổi»).
- **Vì sao nút «Lưu thay đổi» báo thiếu ngày?** Bạn đã đổi khung giờ, giáo viên, trợ giảng, phòng hoặc cách lặp của lớp đã duyệt: chọn «Áp dụng thay đổi Time Table từ ngày».

**Bước trước:** Duyệt hoặc từ chối lớp · **Bước sau:** Lịch tuần cơ sở
