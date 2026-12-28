# Khuôn file Lead MKT 2027 (Apps Script), khuôn gọn 28/12/2026

Anh Trường 28/12: Sheet chỉ giữ thứ cần để sau này nạp vào hệ thống, thao tác càng ít càng tốt; cột thừa xoá, menu cấu hình chỉ quản trị thấy.
Nguồn chuẩn là bản v12 của Chat (chạy trên file thật, đối 3.048 lead không lệch; «Cập nhật danh mục» tự nâng tab 15 hoặc 17 cột lên 18); từ v9 (thêm ở v9: chỉ hẹn test khi lead từ L5; mỗi cơ sở một tab «Hẹn test CS1»…, mã hẹn không trùng giữa các tab, CS4 không có tab; danh sách chọn cho mọi cột chuẩn hoá ở tab hẹn test; bỏ hàng đợi lưu ngầm). Từ v8 (đã chạy thật trên file thử): đọc hết rồi mới ghi, nhớ DANH_MUC và số mã lead cuối (CacheService; `xoaNho_()` bỏ nhớ), bảng đổi màn hình ngay rồi lưu ngầm, Ghi chú tự thêm ngày giờ (`ghiChuGio_`). Chú thích đầu `LeadMkt.gs` và `HenTest.gs` mô tả tab, cột, luật.

## Tab

- Tab cơ sở nhập tay và tab mẫu: 18 cột (`HMT.TIEU_DE`; Tháng, Năm sau Ngày nhận tự điền; Source trước Channel, tự điền theo Channel (v12); Mã lead và Ngày chốt ẩn), dòng 1 tiêu đề, dữ liệu từ dòng 2. Cột A là ô tick «Hẹn test». Từ v11 (anh 21:32) mỗi cơ sở 4 tab: «CS1», «Hẹn test CS1» (khách 2027) và «CS1 2026», «Hẹn test CS1 2026» (khách cũ); lượt hẹn ghi vào tab cùng năm với dòng lead, cột Cơ sở vẫn CS1. Danh sách chọn nhận thêm giá trị cũ đang có trong cột; file để vùng en_GB (gõ 5/1/2027 ra 05/01).
- `CS4 (tự động)`: `DongBoCs4.gs` tự tạo và tự dựng khuôn RIÊNG 29 cột (dòng 1 ghi chú, dòng 2 tiêu đề, dữ liệu từ dòng 3), không nhân bản tab mẫu, không có ô tick. Mỗi lần đồng bộ gỡ danh sách chọn, định dạng có điều kiện còn sót rồi ghi đè cả 29 cột; ghi xong gọi `xoaNho_()` để lần cấp mã lead sau đọc lại cả file. Công thức `_GOP` đọc `A3:AC` của tab này.
- `Hẹn test <cơ sở>`: `HenTest.gs` ghi, mỗi dòng một lượt hẹn; tên cột nạp được vào Phiếu Test (`HT.NAP`). `Báo cáo` đọc tab ẩn `_GOP` (ghép các tab về 29 cột cũ).

## Cài

Dán `LeadMkt.gs`, `HenTest.gs`, `DongBoCs4.gs` vào cùng dự án Apps Script của file (sửa ở repo rồi dán lại, không sửa thẳng trên file). Khoá đồng bộ CS4 xem chú thích đầu `DongBoCs4.gs`.

## Menu

- **Hẹn test › Mở bảng hẹn test**: mọi người.
- **Quản trị** (chỉ người sửa được tab DANH_MUC đang khoá; gọi thẳng hàm cũng bị chặn): cập nhật danh mục, cập nhật báo cáo, tạo tab cơ sở, đồng bộ tab CS4, hiện/ẩn tab cấu hình.
- `chuyenKhuonGon` (chuyển tab 29 cột cũ sang khuôn gọn) chạy MỘT lần từ trình soạn script, sau khi sao lưu file.

## Kiểm thử

- `khuon-gon.test.ts` (vitest, chạy trên `thu/gia.cjs`): chuyển khuôn, cấp mã, hẹn, dời, sửa tay. Bài «sửa lỗi n» là 8 lỗi phản biện v7 (Chat sửa ở v8); «sửa lỗi v8» là lỗi phản biện v8 (Chat sửa ở v9). Có bài chạy `DongBoCs4.gs` cùng `LeadMkt.gs` trên bộ giả lập.
- `thu/thu.cjs`: bộ thử của Chat, giao diện bảng thật trong Chromium (`node scripts/apps-script/lead-mkt/thu/thu.cjs`).
- `dong-bo-cs4.test.ts`, `chuyen-doi-lead-cu.test.ts`: vitest.

# Chuyển đổi Lead MKT cũ (`ChuyenDoiLeadCu.gs`)

Việc 15.5 (Q-94 anh Trường chốt 21/12/2026). Script gắn vào **một file chuyển đổi riêng**, không gắn vào file Lead MKT 2027. Nó CHỈ ĐỌC các tab `Lead MKT Tx` kiểu cũ (cột lệch giữa các tháng, Tình trạng gõ tay, Nguồn một tầng, tên gọi người phụ trách) rồi ghi ra khuôn 2027 (26 cột như tab mẫu của `LeadMkt.gs`) cộng 3 cột truy vết `Tab cũ`, `Dòng cũ`, `Đã có trên hệ thống`. Tab nguồn không bị sửa.

## Cài

1. Tạo file Sheet chuyển đổi, mở Tiện ích mở rộng → Apps Script, dán nguyên `ChuyenDoiLeadCu.gs`, lưu, tải lại file. Menu **HMT → Chuyển đổi tab cũ sang khuôn 2027**.
2. Điền các tab cấu hình (dòng 1 là tiêu đề):
   - `CAU_HINH` (`khoa`, `gia_tri`): `tab_nguon` (mẫu tên tab, `*` thay mọi chữ, nhiều mẫu cách `;`, mặc định `Lead MKT T*`), `file_nguon` (đường dẫn hay id file cũ; trống thì đọc chính file này), `dong_tieu_de` (chỉ là **gợi ý**: script tự dò dòng tiêu đề, xem dưới).
   - `COT_NGUON` (`khoa`, `tieu_de`, `gop`, `bat_buoc`): các tên cột có thể gặp, cách `;`. `gop = Có` thì nối mọi cột khớp.
   - `QUY_DOI` (`muc`, `gia_tri_cu`, `gia_tri_moi`): `CO_SO`, `NGUON` (`Source|Channel|Medium`), `TINH_TRANG` (`Giai đoạn|Nhóm con`, đúng chữ `DANH_MUC`), `NHAN_VIEN` (tên gọi → tên đăng nhập).
   - `DA_CO_TREN_HE_THONG`: cột A là SĐT đã có cơ hội trên hệ thống.
3. Id hay đường dẫn file thật chỉ điền vào ô `file_nguon` của file chuyển đổi, không đưa vào repo.

## Kết quả

Mỗi lần chạy ghi đè ba tab của file chuyển đổi: `KET_QUA_CHUYEN_DOI` (dòng đã chuyển), `CAN_NGUOI_XEM` (mức `Sửa` hay `Lưu ý`, tab, dòng, cột, giá trị cũ, lý do), `TONG_KET` (số dòng đọc, bỏ, xuất, trùng, đã có; tab không dò ra dòng tiêu đề; bảng **dòng tiêu đề, dòng đọc, dòng xuất theo từng tab** và **dòng xuất theo từng cơ sở** để đối soát từng dòng).

- **Dòng tiêu đề:** dùng dòng `dong_tieu_de` nếu dòng đó có đủ cột bắt buộc; không thì lấy dòng đầu tiên trong 10 dòng đầu tab có đủ cột bắt buộc. Không dò ra thì bỏ cả tab, ghi `Sửa` từng cột thiếu và ghi tên tab ở `TONG_KET`.
- **Ô «Ngày» chỉ có số ngày** (ví dụ `1`, `22`): ghép tháng, năm theo tên tab `Tmm-yyyy`. Số ngày lớn hơn số ngày của tháng thì ghi `Sửa`, giữ chữ gốc.

- Bỏ dòng trống và dòng `Valid = FALSE` (ghi Lưu ý). Giá trị chưa có quy đổi thì để trống và ghi `Sửa`.
- Trùng SĐT giữa các tháng, hay đã có trên hệ thống, chỉ đánh dấu, không bỏ So cả số phụ của ô nhiều số.
- Ô SĐT nhiều số: lấy số đầu không gắn nhãn «con», «zalo», «bố» (không có thì «bố», «zalo», «con»), cả ô vào Ghi chú «SĐT khác: …», mức Lưu ý. Ô chỉ có chữ («add zalo»): SĐT trống, chữ vào Ghi chú, Lưu ý. Số thiếu/thừa chữ số: SĐT trống, chữ vào Ghi chú, Sửa (không đoán).
- L8 thiếu ngày chốt ghi `Lưu ý` (file cũ không có cột này); từ L5 nhắc tên và năm sinh học sinh.
- Chỉ báo bằng toast. Danh mục và quy đổi đọc từ tab, không viết cứng.

## Lead 2026 đợt cuối: thêm và cập nhật (31/12/2026)

Hai menu của file chuyển đổi: **Lead 2026 đợt cuối: chạy thử (không ghi)** (`themLead2026ChayThu`) và **Lead 2026 đợt cuối: thêm và cập nhật** (`themLead2026`). Dùng cùng CAU_HINH như trên: `file_nguon`, `tab_nguon`, `file_2027`, `co_so_tu_dong`.

Mỗi cơ sở được so ba bên (Chat 22:51 28/12):

1. **Bản lúc chuyển:** tab ẩn «<cơ sở> (khuôn cũ)» của file 2027, 29 cột, dữ liệu từ dòng 3. Có nhiều bản thì lấy số lớn nhất.
2. **File cũ bây giờ:** chạy lại bộ quy đổi (chỉ đọc), nhóm theo cột Cơ sở. Bỏ cơ sở tự động (CS4) và dòng thiếu cơ sở.
3. **Tab «<cơ sở> 2026» bây giờ:** khuôn gọn 18 cột, LeadMkt.gs v12. Tab nào không có thì báo, không tạo.

Ghép dòng:

- (1) với (3) ghép bằng Mã lead.
- (1) với (2) ghép qua ba lượt:
  1. Cùng mã `CU-Tmm-2026-nnnn` (mã này cho biết tab nguồn và số dòng) và cùng khoá. Khoá gồm SĐT 10 số (trống thì tên PH) và ngày nhận.
  2. Cùng khoá, theo thứ tự trùng. Lượt này dành cho dòng bị lệch số do có dòng chèn ở trên.
  3. Cùng mã, khoá đổi đúng một nửa (giữ SĐT đổi ngày, hay giữ ngày đổi SĐT) và cùng tên PH. Đây là lead đã sửa SĐT hay ngày nhận ở file cũ: được ghép, không thành dòng mới. Mã theo số dòng của tab tháng nên chèn hay xoá dòng thì cùng mã là người khác; đổi cả hai nửa hay khác tên PH thì không ghép.

Cập nhật, cho mỗi cột mà (2) khác (1):

- (3) còn bằng (1): sửa theo (2).
- (3) đã bằng (2): không làm gì.
- (3) khác cả hai: **không ghi**, chỉ liệt kê.

Ngày nhận kéo theo Tháng, Năm. Channel kéo theo Source. Danh sách Medium và Lý do được gắn lại theo Channel và Giai đoạn mới. Ô tick và Mã lead không đụng tới.

Các trường hợp khác:

- Dòng có ở (1) mà không còn ở (2): chỉ liệt kê, không xoá.
- Dòng ở (2) không ghép được: đối theo khoá với các dòng của (3) chưa được ghép (kể cả dòng đã thêm ở lần chạy trước), đếm theo số lần. Dòng chưa có thì ghi thêm sau dòng cuối. Mã lead của dòng thêm không trùng mã nào ở (3) hay (1): trùng thì thêm hậu tố «-2», «-3»…; mã cũ trùng vị trí một người ở (1) thì ghi «Cần xem» trong danh sách.
- Ngày nhận từ 01/01/2027: không ghi, chỉ báo.
- Cơ sở không có tab «(khuôn cũ)»: chỉ thêm dòng, đối với cả tab (3).

Kết quả:

- Toast báo các số đếm.
- Tab `XEM_2026` của file chuyển đổi (ghi đè mỗi lần chạy, kể cả chạy thử) có các cột: Việc, Cơ sở, Mã lead, Cột, Bản lúc chuyển, File cũ nay, Tab 2026 nay.
- Chạy thử không ghi gì vào file 2027.
- Chạy lại không thêm trùng và không sửa lại các ô đã sửa.
- Không xoá dòng, không xoá tab «(khuôn cũ)».

## Đổ vào file 2027 (Q-115): ĐÃ KHOÁ 28/12

File 2027 nay là khuôn gọn 18 cột; đường đổ dưới đây viết cho khuôn 29 cột cũ nên menu chỉ báo khoá, không ghi gì (`doVaoFile2027`). Phần dưới giữ để đối chiếu.

Menu **HMT → Đổ vào file 2027** chạy lại chuyển đổi rồi ghi dòng đã chuyển vào file «HMT · Lead MKT 2027»:

- File đích: khoá `file_2027` của `CAU_HINH` (id hay đường dẫn; chỉ điền ở file thật). Khoá `co_so_tu_dong` (trống = CS4): cơ sở có tab tự động.
- Mỗi dòng vào đúng tab cơ sở theo cột `Cơ sở` (lead ONLINE vào tab `ONLINE`). Dòng của cơ sở tự động **không** đổ (tab đó lấy từ hệ thống). Dòng thiếu cơ sở bỏ qua (đã có mục `Sửa` ở `CAN_NGUOI_XEM`). File đích chưa có tab của cơ sở thì báo, không tự tạo.
- Không ghi, không xoá cột Z `Cảnh báo` (công thức của tab); nội dung cảnh báo của dòng cũ nằm ở `Cần xem`. Cột ngày (`Ngày giờ nhận`, `Ngày hẹn test`, `Ngày test`, `Ngày chốt`) ghi là **ô ngày thật** (dd/mm/yyyy) để lọc, sắp xếp; cột khác dạng chữ (giữ số 0 đầu SĐT). Tab đích còn 26 cột thì tự thêm cột. Dòng cuối của tab tính theo các cột khác Z (công thức Cảnh báo tràn xuống không làm dòng mới bị nối xa).
- Thêm 3 cột: `Tháng` theo ngày nhận, `Cần xem` gộp các mục `CAN_NGUOI_XEM` của dòng cũ đó (mức: cột · lý do), `Nguồn dòng` = `chuyển đổi`.
- Chạy lại: chỉ thay các dòng `chuyển đổi` đã đổ lần trước, dùng lại đúng chỗ cũ; ít hơn thì xoá chữ chỗ thừa, nhiều hơn thì nối sau dòng cuối. Dòng nhân sự nhập (`Nguồn dòng` trống) không bị dời, không bị sửa.

Hàm làm sạch chép nguyên văn từ `../chuan-bi-nap/LamSach.gs` và `DocNguon.gs` (mỗi Sheet một dự án Apps Script nên không gọi chung được). `chuyen-doi-lead-cu.test.ts` bắt bản chép giống hệt bản gốc: sửa ở bản gốc rồi chép lại.
