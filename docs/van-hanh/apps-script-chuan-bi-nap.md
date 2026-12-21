# Apps Script «HMT chuẩn bị nạp» (KHO 3.7, thay HMT5_CHUAN_BI_IMPORT bản 03/11)

Mã: `scripts/apps-script/chuan-bi-nap/*.gs`. Script chạy trong **một bảng tính Google riêng của anh Trường** («HMT chuẩn bị nạp»), **chỉ đọc** các Sheet cũ của 5 cơ sở, gom và làm sạch thành các tab đúng khuôn nạp của hệ thống (sau migration 811–817), kèm tab `DOI_SOAT` và tab `CAN_NGUOI_XEM`. Claude Code không đọc Sheet thật: mã viết theo khuôn Sheet cũ ghi ở tab `MO_TA_COT` của `docs/van-hanh/mau/HMT5_FILE_MAU_NAP_DU_LIEU_GIA.xlsx`; tiêu đề cột thật anh chỉnh ở tab `COT_NGUON`, không phải sửa mã.

Chưa làm (chờ anh duyệt riêng): nút «tạo bản ẩn danh». Tab 07_BUOIHOC, 08_DIEMDANH (chỉ đối chiếu, nằm ở từng file lớp) không gom.

## Cài (một lần)
1. Tạo bảng tính mới trên Drive của anh, đặt tên «HMT chuẩn bị nạp» (để cùng thư mục với nơi muốn nhận file xuất).
2. Tiện ích mở rộng › Apps Script. Xoá `Code.gs` mặc định. Tạo 5 tệp, dán nội dung đúng tên: `Khuon.gs`, `LamSach.gs`, `DocNguon.gs`, `Gom.gs`, `Menu.gs` (lấy từ repo, thư mục `scripts/apps-script/chuan-bi-nap/`). Lưu.
3. Cài đặt dự án: múi giờ `Asia/Ho_Chi_Minh`, bật «V8».
4. Tải lại bảng tính: có menu **HMT chuẩn bị nạp**. Lần đầu chạy Google hỏi quyền (đọc bảng tính anh có quyền, tạo bảng tính mới, di chuyển tệp trong Drive): đồng ý bằng tài khoản của anh.

## Chạy Phase 1 CS4 trong file «máy chạy» (`HMT_THU_CHAY_AGENT`)
Công cụ chạy trong **một file cố định**, không gắn vào từng file nguồn.
1. Mở file máy chạy › Tiện ích mở rộng › Apps Script. Tạo 5 tệp `Khuon.gs`, `LamSach.gs`, `DocNguon.gs`, `Gom.gs`, `Menu.gs`, dán đúng nội dung từ `scripts/apps-script/chuan-bi-nap/` (bản đã gộp vào main). Múi giờ `Asia/Ho_Chi_Minh`, bật V8.
2. Tải lại file: có menu **HMT chuẩn bị nạp**. Chọn «Tạo tab cấu hình» (tạo `CAU_HINH_CO_SO`, `COT_NGUON`, `QUY_DOI`; đã có thì không ghi đè). Tab `COT_NGUON` đã có thì «Tạo tab cấu hình» không ghi đè; sau khi cập nhật mã phải thêm tay dòng `CO_HOI_MKT | valid | MKT | Lead MKT T*-2026 | 3 | Valid` (hoặc xoá tab `COT_NGUON` rồi chạy lại để tab theo khuôn mới).
3. Tab **`CAU_HINH_CO_SO`** là chỗ khai mã file nguồn, **không viết cứng trong code**: dòng CS4 điền `bat` = Có, `file_cac_lop`, `file_hen_test`, `file_mkt` (id hoặc đường dẫn file, đọc bằng `SpreadsheetApp.openById`, chỉ đọc), `phase` = 1, `tu_ngay` = 2026-01-01, `quan_ly` = tên đăng nhập quản lý CS4, `ten_goi` = các cách Sheet cũ ghi cơ sở.
4. Chạy «Soát khuôn», rồi «Gom và làm sạch». Kết quả ghi vào **tab mới trong chính file máy chạy** (`05_COHOI`, `06_PHIEUTEST`, `DOI_SOAT`, `TRUY_VET`, `DOI_SOAT_PHASE1`, `CAN_NGUOI_XEM`); không ghi vào file gốc.
5. **Quyền**: gom chỉ dùng `SpreadsheetApp` (đọc 3 file nguồn, ghi tab trong file máy chạy), không cần quyền Drive. Riêng mục menu «Xuất file nạp» dùng `DriveApp` và `SpreadsheetApp.create` (tạo bảng tính mới cùng thư mục): **không cần cho gom, đừng bấm nếu chưa cấp quyền Drive**; muốn dùng thì báo Chat để xin anh cấp một lần.
6. Dữ liệu thật chỉ nằm trong file máy chạy của anh, không đưa vào repo hay log. Tên và SĐT trong các tab kết quả là dữ liệu thật: không chụp, không dán vào chat.

## Cấu hình (tab tạo bằng mục 1 của menu; đã có thì không ghi đè)
- **`CAU_HINH_CO_SO`**: 5 dòng CS1…CS5, **một khuôn chung**. `ten_goi`: các cách Sheet cũ ghi cơ sở (ví dụ `HMT5-MĐ; HMT5`), cách nhau «;». `bat` = Có để gom cơ sở đó (CS5 trước, anh chốt 08/12). `file_cac_lop`, `file_hen_test`, `file_hoc_phi`, `file_nguoi_dung`: đường dẫn hoặc id Google Sheet của cơ sở (file người dùng có thể dùng chung). `ngay_chot`: để tham khảo. `don_vi_tien`: 1000 (Sheet ghi nghìn đồng).
- **`COT_NGUON`** (dùng chung 5 cơ sở): mỗi dòng một khoá mã cần đọc: `nhom`, `khoa`, `file` (CAC_LOP, HEN_TEST, HOC_PHI, NGUOI_DUNG), `tab_nguon` (dấu `*` khớp mọi chữ, ví dụ `Lead MKT T*`), `dong_tieu_de`, `dong_du_lieu` (dòng dữ liệu đầu; trống = ngay dưới dòng tiêu đề; file thật Hẹn test, LỊCH LỚP, Thông tin HS có dòng trống hoặc ghi chú dưới tiêu đề nên khai 3; tab COT_NGUON bản cũ chưa có cột này vẫn chạy như trước), `tieu_de` (các tên cột có thể có, cách «;»), `dien_tiep` (Có: ô trống lấy ô trên, cho ô gộp, nhãn nhóm), `gop` (Có: nối mọi cột khớp thành một ô, dùng cho ghi chú). **Sửa `tieu_de` cho đúng Sheet thật**, không đổi `nhom`, `khoa`.
- **`QUY_DOI`**: `muc`, `gia_tri_cu`, `gia_tri_moi`, `nhap_tron`. Mục:
  - `HOC_SINH` tình trạng cũ → một trong 8 tình trạng ghi danh (bắt buộc có).
  - `LOP_TINH_TRANG` (Mở → Đang chạy, Đóng → Đã đóng), `MON`, `HINH_THUC`, `VAI_TRO` (tên vai trò → mã).
  - `NGUON` chữ cũ → `loại nguồn|nguồn|medium` (ví dụ `Marketing|Facebook Ads|Facebook Ads: Inbox`).
  - `CO_HOI` tình trạng cũ → `giai đoạn|nhóm con` (mã L1…L8; L5, L6, L8 hệ thống tự đặt nhóm con).
  - `TEST` tình trạng phiếu → `trạng thái|mã lý do huỷ` (Huỷ cần lý do, ví dụ `Huỷ|L5M`).
  - `NHAN_VIEN` tên gọi → tên đăng nhập.
  - `PHUONG` phường cũ → phường mới: **chỉ đổi khi `nhap_tron` = Có** (phường cũ nhập trọn vào một phường mới); phường bị chia thì giữ nguyên và ghi vào `CAN_NGUOI_XEM`.
- **`KHUON_HE_THONG`** (không bắt buộc): mỗi dòng một tab, cột A tên tab (`03_LOP`…), các cột sau là tiêu đề của file mẫu tải từ màn Nhập dữ liệu. Có tab này thì «Soát khuôn» so khuôn script với khuôn hệ thống.

## Dùng
1. **Soát khuôn** (mục 2): tab `KET_QUA_SOAT` ghi từng cơ sở, nhóm, tab nguồn: ĐỦ, THIẾU TIÊU ĐỀ (bắt buộc), KHÔNG CÓ TAB, KHÔNG MỞ ĐƯỢC FILE; và chỗ khuôn script lệch khuôn hệ thống. Sửa `COT_NGUON` đến khi không còn dòng bắt buộc thiếu.
2. **Gom và làm sạch** (mục 3): ghi các tab `00_NGUOIDUNG`, `03_LOP`, `01_PHUHUYNH`, `02_HOCSINH`, `04_GHIDANH`, `09_SODU`, `05_COHOI`, `06_PHIEUTEST`, `DOI_SOAT`, `CAN_NGUOI_XEM` (ghi đè lần trước).
3. Xem `CAN_NGUOI_XEM`: `muc` = **Sửa** (để nguyên thì hệ thống báo Lỗi/Hoãn dòng đó) hoặc **Lưu ý** (vẫn nạp được). Sửa ở **Sheet nguồn** hoặc `QUY_DOI`, rồi chạy lại mục 3.
4. **Xuất file nạp** (mục 4): tạo bảng tính mới `HMT_FILE_NAP_<ngày giờ>` cùng thư mục, chỉ gồm các tab nạp và `DOI_SOAT` (không có `CAN_NGUOI_XEM`, cấu hình). Tải về .xlsx rồi nạp ở màn Nhập dữ liệu › Nạp cả bộ.

File nguồn, bảng tính chuẩn bị và file xuất chứa dữ liệu thật: chỉ để trên Drive của anh, không gửi qua chat, không đưa lên staging.

## Làm sạch tự động
SĐT (bỏ ký tự lạ, +84/84 → 0, 9 số thêm 0, ô hai số tách thành số thứ hai); ngày về `yyyy-mm-dd` (ô ngày, `dd/mm/yyyy`, `d/m/yy`; ô chỉ ngày/tháng lấy năm từ tên tab); ngày sinh chỉ năm vẫn giữ (Lưu ý); tiền nghìn đồng → đồng (bỏ dấu ngăn nghìn); tên cơ sở → mã; lịch học về dạng `Thứ 7 (14h30-17h00); CN (08h00-10h00)`; giờ test `17h30` → `17:30`; điểm `7,5đ` → 7.5 (ô bị Sheet đổi thành ngày → ngày.tháng, Lưu ý); mã giáo viên, mã nhân viên lấy phần trước «-»; khối từ mã lớp; phân loại «Cơ bản/Nâng cao» → CB/NC; phường cũ → mới khi nhập trọn.

## Luật gom (theo hàm nạp sau 811–817 và quyết định 08/12)
- Người dùng: **không xuất Admin** (16:43 câu 8); nhiều cơ sở: Lưu ý (cơ sở đầu là chính).
- Lớp: lớp hai buổi (ô Lớp gộp hai dòng) nối hai lịch; lớp đóng **vẫn xuất** để hệ thống ghi nhận lớp đóng (không nạp lớp, ghi danh còn giờ vào Chờ xếp lớp); mã lớp cũ trùng giữa hai cơ sở: Sửa.
- Phụ huynh: một SĐT một phụ huynh; tên trống → «PH của <tên học sinh>».
- Học sinh: cùng SĐT + tên không dấu + ngày sinh là một em; mã cũ `M-Tên-1234`, thiếu số đuôi → `SĐT|tên không dấu|ngày sinh`.
- Ghi danh: mỗi dòng thông tin học sinh là một ghi danh; giờ còn lại phải bằng dự kiến − đã học; Đang học, Bảo lưu cần ngày vào lớp; hai ghi danh cùng em cùng lớp cần cột mã ghi danh cũ (`khoa` ma_ghi_danh).
- **Học phí còn dư** (`hoc_phi_con_du_dong`, bắt buộc, anh chốt 23:49): lấy cột «Học Phí còn dư» của file học phí, **không gộp vào tiền thu thừa** (khác bản 03/11). Em chỉ một ghi danh còn giờ: gán thẳng; nhiều ghi danh còn giờ: để trống, Sửa (chia tay, script không tự chia); em không có ở file học phí: để trống, Sửa.
- Số dư: «Còn phải TT» dương là công nợ, âm là tiền thu thừa (đồng); dòng 0 không xuất.
- Cơ hội: một SĐT một cơ hội; cùng SĐT nhiều tháng giữ dòng mới nhất, gộp danh sách em (tối đa 5); ngày chỉ có số ngày lấy tháng-năm từ tên tab «Lead MKT T9-2026».
- Phiếu test: mã cũ `SĐT|ngày|tên không dấu`; Hoàn thành không điểm → Chờ GV chấm; không có cơ hội hoặc hồ sơ học sinh cùng SĐT và tên: Lưu ý (hệ thống Hoãn).
- `DOI_SOAT` theo khuôn hệ thống (mig 816), đếm như hệ thống sau khi nạp: lớp đóng không tính; ghi danh của lớp đóng không tính Đang học; phiếu test tính khi có cơ hội.

## Phase 1 CS4 (chỉ tuyển sinh tới báo giá; thẻ A-1313)
Chỉ cấu hình và gom, **chưa chạy trên Sheet thật** (kiểm bằng dữ liệu giả). Cơ sở không đặt `phase` (hoặc khác 1) chạy Phase 2 như cũ, không đổi cách sinh mã cũ.
- **`CAU_HINH_CO_SO` thêm 4 cột**: `file_mkt` (file MKT dùng chung 5 cơ sở), `phase` (1 = Phase 1), `tu_ngay` (Phase 1 CS4 = 2026-01-01; dòng nguồn trước ngày này bị bỏ), `quan_ly` (tên đăng nhập quản lý cơ sở). Menu «Tạo tab cấu hình» không ghi đè tab đã có: ở bảng tính đã dùng, anh xoá hai tab `CAU_HINH_CO_SO`, `COT_NGUON` để tạo lại (rồi điền lại), hoặc thêm tay 4 tiêu đề vào cuối hàng 1 của `CAU_HINH_CO_SO`, 2 tiêu đề `tab_rieng`, `cot_vi_tri` của `COT_NGUON` cùng các dòng nhóm `CO_HOI_MKT`, `SDT_HOC_SINH`, và dòng `PHIEU_TEST` mới ở bản mẫu.
- **Nguồn cơ hội**: tab `Lead MKT T*-2026` của file MKT (chỉ tháng 2026; tab 2025 và tab lạ như `Lead MKT Ebook 2026` không đọc) và các tab file Hẹn test (`2026 - OFF`, `2026 - ONL`, `HMT4.Hẹn test (25-26)`, `Quý 3- 4.2025`). Dòng MKT lấy theo cột Cơ sở khớp `ten_goi`; **ONLINE hoặc cơ sở lạ không tự gán** (ghi TRUY_VET một lần, `co_so` để trống).
- **Gộp theo SĐT**: một SĐT một cơ hội (SĐT 9 số tự thêm 0, ngày `d/m/yy` và ngày chỉ có số ngày đọc được). Tình trạng lấy từ dòng **mới nhất có quy đổi `CO_HOI`**; người phụ trách lấy từ dòng mới nhất có tên. `NHAN_VIEN` quy đổi thành `*` (nhân viên đã nghỉ) thì dùng `quan_ly` của cơ sở.
- **Không lớp, học sinh, ghi danh, số dư.** SĐT có trong tab `1. Thông tin HS` của file Các lớp (nhóm `SDT_HOC_SINH`, tiêu đề thật «SDT(1) - Mã») hoặc tab `3. Đang học` của file Học phí (nhóm `SDT_HOC_SINH_DANG_HOC`; mỗi nhóm chỉ đọc một file nên hai tab ở hai file khai hai nhóm; cần khai `file_hoc_phi` ở `CAU_HINH_CO_SO`) bị loại, ghi TRUY_VET «đã là học sinh» (nhóm `SDT_HOC_SINH` ở `COT_NGUON`; tiêu đề tab `3. Đang học` chưa thấy Sheet thật, anh sửa nếu khác `SDT(1)`).
- **Chốt mà không là học sinh** → `giai_doan` L8, `nhom_con` L8D, `ngay_chot_don_sheet` = ngày dòng chốt. `05_COHOI` thêm hai cột tuỳ chọn sau `nhom_con`: `ngay_chot_don_sheet`, `hinh_thuc` (để trống).
- **Tab ONL lệch cột**: khai ở `COT_NGUON` bằng hai cột `tab_rieng` (mẫu tên tab) và `cot_vi_tri` (chữ cái cột, hoặc `-` nếu tab không có cột đó), không viết cứng tên tab trong mã. Mẫu: `2026 - ONL` tình trạng cột K, ghi chú L, GV chấm M, không có người tư vấn.
- **`TRUY_VET`**: mỗi dòng nguồn một dòng (`co_so`, `file`, `tab`, `so_dong_nguon`, `khoa` = SĐT, `ket_qua`, `ly_do`, `legacy_ref_dich`). Dòng XUAT có thêm cột KỲ VỌNG (Code B so từng trường): cơ hội `giai_doan`, `nhom_con`, `nguoi_phu_trach`, `nguon_source`, `nguon_channel`, `nguon_medium`, `hinh_thuc_hoc`, `ngay_chot_l8d`; phiếu test `ngay_test`, `trang_thai`, `diem`. Khi dòng đại diện của cơ hội (dòng mới nhất của SĐT) là dòng Hẹn test, dòng `XUAT_PHIEU_TEST` đó mang luôn cột kỳ vọng của cơ hội (không có dòng `XUAT_CO_HOI` riêng; các dòng MKT cũ hơn là `GOP_VAO`). Tình trạng của dòng Hẹn test («Đã test»…) là tình trạng phiếu, **không** đoán thành giai đoạn cơ hội: không có quy đổi `CO_HOI` thì giai đoạn để trống và ghi `CAN_NGUOI_XEM` chờ anh chốt. Kết quả: `XUAT_CO_HOI`, `GOP_VAO`, `XUAT_PHIEU_TEST`, `BO_QUA`. Tổng dòng theo tab phải bằng số dòng có dữ liệu của tab nguồn (kiểm trong test).
- **Tra chéo tên con giữa Hẹn test và MKT** (anh Trường chỉ ra 14/12, hai file nối nhau qua SĐT): dòng Hẹn test thiếu tên con thì lấy tên ở dòng MKT cùng SĐT chuẩn hoá (dòng mới nhất theo ngày; MKT có nhiều tên khác nhau thì ghi `CAN_NGUOI_XEM` mức Lưu ý). Cả hai file đều không có tên thì **không xuất phiếu**: `TRUY_VET` ghi lý do «thiếu tên con ở Hẹn test và MKT» (`BO_QUA`; nếu dòng đó là dòng đại diện của cơ hội thì ghi `GOP_VAO` để cơ hội vẫn có dòng mang kỳ vọng) và cơ hội vẫn xuất, kèm Lưu ý «Không có tên học sinh…». Chiều ngược lại (MKT thiếu tên, Hẹn test có) đã có sẵn vì danh sách em của cơ hội gom tên từ mọi dòng cùng SĐT ở cả hai file.
- **Phiếu test thiếu khối** (Agent Migrate báo 14/12): khối lấy từ số đầu của cột Lớp; trống hoặc ngoài 1–12 thì phiếu vẫn xuất nhưng ghi `CAN_NGUOI_XEM` mức Sửa (cột `khoi`), vì lúc nạp sẽ lỗi `HMT_NAP_KHOI_SAI`.
- **Phiếu test có tình trạng gốc trống** (Chat chốt 14/12, R6): có điểm → «Hoàn thành», không điểm → «Nháp»; mọi ca đều ghi `CAN_NGUOI_XEM` mức Sửa (cột `trang_thai_phieu`), vì không quy đổi thì lúc nạp lỗi `HMT_NAP_TINH_TRANG_SAI`.
- **Cột `Valid` của file MKT** (anh chốt 14/12): dòng `Valid` = FALSE (hoặc 0, không, no) **không tạo cơ hội**, ghi `TRUY_VET` `BO_QUA` lý do `VALID_FALSE` và đếm riêng ở `DOI_SOAT_PHASE1` (`so_dong_VALID_FALSE`). Thiếu cột Valid hoặc ô trống thì dòng vẫn được gom.
- **`DOI_SOAT`** như cũ (khớp hàm đối soát mig 816). **`DOI_SOAT_PHASE1`** (KHÔNG nạp, mig 816 chưa có các chỉ số này): `so_sdt_khac_nhau`, `so_co_hoi_L8D`, `so_co_hoi_nguoi:<tên>`, `so_phieu_test_trang_thai:<trạng thái>`, `so_dong_nguon_<kết quả>`, `so_co_hoi_dai_dien_la_dong_hen_test`. **Đối soát số cơ hội:** số dòng `05_COHOI` = số dòng `XUAT_CO_HOI` + `so_co_hoi_dai_dien_la_dong_hen_test` (cơ hội mà dòng mới nhất là dòng Hẹn test chỉ có dòng `XUAT_PHIEU_TEST` mang kỳ vọng cơ hội, không có dòng `XUAT_CO_HOI`) = `so_sdt_khac_nhau`; đếm riêng `XUAT_CO_HOI` thấp hơn số dòng `05_COHOI` là đúng, không phải mất dòng. Cơ hội có giai đoạn trống (tình trạng gốc trống hoặc quy đổi để trống) luôn có một dòng `CAN_NGUOI_XEM`.
- **Quy đổi nguồn mẫu** (anh giải nghĩa 14/12, nạp vào `QUY_DOI` mục `NGUON` khi tạo cấu hình, anh sửa được): `Page`, `Page T6`…`Page T12`, `Page 12` và TNC → Marketing|Facebook Ads|Inbox; ACE, HSC → Marketing|Upsale|Cross-Sale; PH/HS GT, PH qua TT, PH qua nhà 9 → Marketing|Referral|By Customer; GVGT → Marketing|Referral|By HMT; BGĐ, Hotline → Marketing|(cùng tên)|(trống); Sự kiện → Event|Event|Indoor; Lạnh → Telemarketing|Cold Call|Buy. «Chuyển ngang» (chuyển học phí cho anh chị em, anh chốt 14/12) → Marketing|Transfer|Sibling Transfer (danh mục thêm ở mig 871). Nguồn lạ khác chưa có dòng thì ghi `CAN_NGUOI_XEM` để anh quyết.
- Chưa làm: hàm DB chỉ đọc `app.import_export_check` (cần migration, mức CAO; chờ Chat chốt thiết kế).

## Kiểm thử
`scripts/apps-script/chuan-bi-nap/chuan-bi-nap.test.ts` và `chuan-bi-nap-phase1.test.ts` (Vitest, bảng tính giả, dữ liệu giả): từng hàm làm sạch và một lượt gom đủ 8 tab + `DOI_SOAT` + `CAN_NGUOI_XEM`. Chưa chạy trên Sheet thật: anh chạy Soát khuôn trước rồi báo lại chỗ thiếu tiêu đề.

### Nạp bổ sung và nguồn trống mặc định (11.5, 21/12)
- **`CAU_HINH_CO_SO` thêm cột `bo_sung`** (cuối hàng 1). «Có» (chỉ với `phase` = 1): chỉ xuất khách **đã chốt** (giai đoạn L8, thành L8D kèm ngày chốt) và khách **không có nguồn ở dòng nào**; mọi khách khác ghi TRUY_VET `BO_QUA` «ngoài nạp bổ sung» (không ghi CAN_NGUOI_XEM). Không xuất phiếu test (dòng Hẹn test ghi TRUY_VET «nạp bổ sung không nạp phiếu test»). Cách sinh `legacy_ref`, `ngay_tao` giữ nguyên Phase 1 nên khách đã nạp trước đó không bị nạp trùng (nếu lỡ có thì báo TRÙNG). Trống: Phase 1 như cũ. Ở bảng tính đã dùng, thêm tay tiêu đề `bo_sung` vào cuối hàng 1.
- **QUY_DOI mục `NGUON` khoá `*`** (gia_tri_cu = `*`): nguồn mặc định khi khách không có nguồn ở dòng nào, cùng cách viết `loại|nguồn|medium` như các dòng khác (ví dụ `Telemarketing|Cold Call|Buy`). Không có dòng `*` thì để trống như cũ và nạp báo `HMT_THIEU_NGUON`. Dòng `*` áp cho MỌI khách không nguồn; vì vậy chỉ điền khi chạy chế độ bổ sung hoặc khi đã biết đúng những khách đó. Nguồn, kênh phải có thật trong danh mục QT-07 (nguồn có kênh con thì bắt buộc kênh).
- Kiểm thử: `chuan-bi-nap-phase1.test.ts` mục «chế độ nạp bổ sung».
