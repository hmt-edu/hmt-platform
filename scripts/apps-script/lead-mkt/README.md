# Khuôn file Lead MKT 2027 (Apps Script)

Việc 15.3 (Q-92, Q-94 anh Trường chốt 21/12/2026). **Q-115 (anh chốt 22/12/2026): file chia TAB THEO CƠ SỞ, không còn tab theo tháng.** Script gắn vào file Google Sheet theo dõi lead marketing: tạo tab cơ sở, gắn danh sách chọn theo tab `DANH_MUC`, danh sách phụ thuộc, tự điền Tháng và mã lead, gộp báo cáo. File trong repo là nguồn chính: sửa ở đây, rồi dán lại vào file.

## Tab của file

- `MẪU Lead MKT (chuẩn)`: khuôn 29 cột (dòng 1 nhóm cột, dòng 2 tiêu đề, dữ liệu từ dòng 3): 26 cột cũ + `Tháng` (yyyy-mm) + `Cần xem` + `Nguồn dòng`. Mọi tab cơ sở nhân bản từ tab này.
- Một tab mỗi cơ sở nhập tay, tên đúng tên cơ sở ở cột M «Cơ sở» của `DANH_MUC` (ví dụ `CS1`, `CS2`, `CS5`, `ONLINE`). Chứa cả lead cũ đã chuyển đổi (`Nguồn dòng` = `chuyển đổi`) và lead nhân sự nhập mới (`Nguồn dòng` trống). Có sẵn bộ lọc theo Tháng.
- `CS4 (tự động)`: CS4 không nhập tay. Tab bị khoá; `DongBoCs4.gs` ghi đè **toàn bộ** lead CS4 từ hệ thống (mọi tháng, kể cả lead cũ đã nạp), `Nguồn dòng` = `hệ thống`.
- `Báo cáo`: ô C3 là Tháng (yyyy-mm, trống = mọi tháng), ô C4 là Cơ sở (`Tất cả` hoặc một cơ sở). Tab ẩn `_GOP` gộp mọi tab cơ sở theo hai ô này; thẻ số, bảng, biểu đồ đọc `_GOP`.
- `_GOP`: script chỉ ghi công thức ô A1 (tràn ra A:AC, 29 cột). Giữ dòng có SĐT (cột I) **hoặc** có mã lead (cột A), nên lead không có SĐT vẫn được đếm; cột AD, AE, AF đếm theo mã **hoặc** SĐT. Cột **AD** (số giai đoạn), **AE** (nguồn), **AF** (người phụ trách) ngay sau đó là công thức của tab Báo cáo: `Cập nhật báo cáo` **không xoá, không chèn, không xoá cột** ở `_GOP`.
- Cột **Z «Cảnh báo»**: công thức mảng ở ô Z3 của tab mẫu, Sheet tự tính. Không script nào ghi hay xoá cột Z (tạo tab, đổ chuyển đổi, đồng bộ CS4); tạo tab mới giữ nguyên công thức ở dòng 3.
- `DANH_MUC`: bảng gốc cột A–E (`loai`, `ten`, `cha`, `ma`, `dang_dung`) và cột danh sách H–O (công thức FILTER từ hàng 2): H Source, I Channel, J Medium, K Giai đoạn, L Nhóm con, M Cơ sở, N Người phụ trách, O Khối.

## Cài (chủ file, trên trình duyệt, đúng tài khoản Google sở hữu file)

1. Mở file Sheet → Tiện ích mở rộng → Apps Script. Xoá mã mẫu, dán `LeadMkt.gs`, `DongBoCs4.gs` và `HenTest.gs` (ba file trong cùng dự án), lưu.
2. (Nên làm) Dịch vụ → thêm **Google Sheets API** (dịch vụ nâng cao) để `Tạo tab cơ sở` tạo filter view «Theo Tháng». Không thêm thì script dùng bộ lọc thường của tab.
3. Tải lại file Sheet. Menu **HMT** hiện ra (do `onOpen`).
4. Bấm một mục trong menu HMT lần đầu: Google hỏi cấp quyền cho chính file này, chủ file đồng ý một lần. Danh sách phụ thuộc, tự điền Tháng và mã (`onEdit`) chạy được ngay, không cần cấp quyền.
5. Thuộc tính tập lệnh cho đồng bộ CS4 (anh Trường dán, không nằm trong mã): `SHEET_EXPORT_URL`, `SHEET_EXPORT_TOKEN`, `SHEET_EXPORT_CO_SO` (trống = CS4), `SHEET_EXPORT_TU_THANG` (tháng lead sớm nhất cần lấy, yyyy-mm, bắt buộc). Rồi chạy `caiLichDongBoCs4` một lần để đặt lịch mỗi giờ.
6. Không có khoá, mật khẩu hay id file nào trong mã.

## Menu HMT

- **Tạo tab cơ sở**: tab mẫu còn 26 cột thì tự thêm cột cho đủ 29. Tạo đủ các tab còn thiếu (mỗi cơ sở nhập tay một tab + `CS4 (tự động)`) từ tab mẫu, cột Tháng dạng chữ, bộ lọc theo Tháng. Tab đã có thì không tạo lại, không ghi đè. Xong thì gắn lại báo cáo.
- **Cập nhật danh mục**: gắn lại danh sách chọn cho mọi tab nhập tay theo các cột danh sách của `DANH_MUC`. Chạy sau khi sửa bảng gốc.
- **Cập nhật báo cáo**: gắn lại `_GOP` theo các tab cơ sở hiện có và danh sách chọn ô Cơ sở. Chạy sau khi thêm cơ sở.
- **Đồng bộ tab CS4**: chạy `dongBoCs4` ngay (không chờ lịch).
- **Hẹn test**: mở bảng «Hẹn test» bên phải Sheet (`HenTest.gs`, xem mục dưới).
- **Thu gọn cột** / **Hiện đủ cột**: ẨN (không xoá) các cột ít dùng ở tab mẫu, tab cơ sở, tab tự động (Mã lead, Cơ sở, Source, Năm sinh, Trường, Phường/xã, Liên hệ 1–3, ngày hẹn test, ngày test, ngày chốt, Tháng, Cần xem, Nguồn dòng); script, báo cáo, đồng bộ vẫn đọc theo số cột. Hiện đủ cột chỉ ở tab đang mở.
- **Cập nhật danh mục** cũng gắn danh sách Medium, Nhóm con theo mục cha của TỪNG dòng cho cả tab, và gắn ô tick cột G.

## Luật trong mã

- **Danh sách phụ thuộc:** chọn Source thì xoá Channel, Medium và gắn danh sách Channel theo Source. Chọn Channel thì gắn Medium và tự điền Source (cột ẩn) theo Channel (mỗi Channel thuộc một Source). Chọn Giai đoạn thì gắn Nhóm con. Mục cha không có tầng dưới (ví dụ Hotline) thì bỏ danh sách chọn. Chỉ lấy mục có `dang_dung = Có`.
- **Ngày tự điền:** nhập SĐT ở dòng chưa có `Ngày giờ nhận` thì ghi hôm nay; chọn giai đoạn L8 mà `Ngày chốt` (cột ẩn) trống thì ghi hôm nay. «Hôm nay» theo múi giờ của file.
- **Cột G «Hẹn test»** (chỗ cột Campaign cũ, không còn dùng): ô tick để mở bảng Hẹn test cho nhiều em. Chỉ gắn luật ô tick, không ghi FALSE. Ô tick trống vẫn đọc ra FALSE, nên `Đổ vào file 2027` (ChuyenDoiLeadCu.gs) và `Đồng bộ tab CS4` (DongBoCs4.gs) bỏ cột G khi dò dòng cuối, khi ghi và khi xoá, như cột Z.
- **Tháng:** sửa `Ngày giờ nhận` thì điền `Tháng` (yyyy-mm, dạng chữ). Đọc được ô ngày của Sheet, `dd/mm/yyyy[ hh:mm]` và `yyyy-mm-dd`.
- **Mã lead:** nhập số điện thoại ở dòng chưa có mã thì điền `MKT<yymm>-<4 chữ số>` theo **tháng của dòng** (`Ngày giờ nhận`; trống thì tháng hiện tại), không theo tab. Số lấy bằng số lớn nhất của tháng đó **trên toàn file** cộng 1, không lấp lỗ hổng. Dòng đã có mã thì không ghi đè. Cột `Cơ sở` trống thì điền tên tab.
- **Bỏ qua:** tab tự động, tab không phải tab cơ sở, dòng tiêu đề, và sửa nhiều ô cùng lúc (dán khối).
- **Đồng bộ CS4:** hệ thống trả mỗi lần một tháng, nên script gọi từng tháng từ `SHEET_EXPORT_TU_THANG` đến tháng hiện tại (giờ Việt Nam), gộp rồi ghi đè. Một tháng lỗi thì không ghi gì, giữ dữ liệu cũ.
- Chỉ báo bằng toast, không dùng hộp thoại `alert`, `confirm`, `prompt`. Danh mục không viết cứng trong mã: đọc từ tab `DANH_MUC`.
- Script chưa chuẩn hoá số điện thoại ở tab cơ sở: giữ nguyên chữ người nhập (bảng Hẹn test chuẩn hoá khi ghi sang tab `Hẹn test`, xem dưới).
- **Cấp mã trong khoá tài liệu:** `onEdit` cấp mã lead trong `LockService.getDocumentLock()`, cùng khoá bảng Hẹn test dùng khi cấp mã cho lead chưa có mã; hai người cùng lúc không nhận trùng mã. Không lấy được khoá sau 10 giây thì vẫn cấp như cũ.
- **Kiểm dữ liệu chặn** (SĐT 10 số, ngày, danh sách chọn) chỉ chặn người nhập tay. Khi script ghi (đổ chuyển đổi, đồng bộ CS4) thì cất luật kiểm của vùng, gỡ, ghi, rồi gắn lại đúng luật cũ: dòng có giá trị sai vẫn ghi được, ô sai hiện dấu đỏ của Sheet, lý do ở cột `Cần xem`. Không cần thêm quyền Google nào.

## Bảng «Hẹn test» (`HenTest.gs`, Q-213 anh chốt 28/12/2026)

Menu **HMT → Hẹn test** mở bảng bên phải. Tick ô «Hẹn test» (cột G) ở dòng khách của tab cơ sở (tick nhiều em thì bảng làm lần lượt, tối đa 30), chọn ngày giờ, hình thức, bấm «Hẹn test»; hẹn xong ô tự bỏ tick. Bảng có danh sách lịch test (lọc theo người phụ trách) để ghi kết quả: Đã test (kèm điểm hoặc chưa có điểm), Không đến, Hủy (kèm lý do), Dời lịch, Sửa lại. Tab `CS4 (tự động)` không dùng bảng này (CS4 hẹn test trên hệ thống).

- **Tab `Hẹn test`**: mỗi dòng là MỘT lượt hẹn (mã `HT<yymm>-<4 số>` theo tháng của ngày test). Dời lịch: dòng cũ thành «Dời lịch», thêm dòng mới, cột `Dời từ` giữ mã cũ. Tab do bảng ghi (khoá cảnh báo), không gõ tay. Tên cột khớp bộ nạp Phiếu Test của hệ thống (`PHIEU_TEST`, mig 151, 815; xem `HT.NAP`): Hình thức → `hinh_thuc_test` (Offline, Online đúng tên danh mục), Cấp độ đề → `cap_de` (Cơ bản, Nâng cao), GV chấm → `gv_cham`, Cơ sở test → `co_so_test` (bộ nạp hiện chưa đọc cột này). Dòng «Dời lịch» không nạp.
- **Tìm lead theo MÃ** ngay trước khi ghi (người khác có thể vừa sắp xếp, chèn dòng); lead chưa có mã thì phải đúng dòng và đúng SĐT lúc bấm, bảng cấp mã luôn. Dòng mới của tab `Hẹn test` nằm sau dòng cuối có chữ.
- **Hai người cùng lúc**: mọi lần ghi chạy trong khoá tài liệu (chờ tối đa 15 giây, không được thì báo bấm lại). Em đang có lịch thì không hẹn thêm, phải «Dời lịch»; lượt vừa được người khác cập nhật thì báo.
- Một lead chỉ một lịch «Đã hẹn» cùng lúc, kể cả khác môn (Chat chốt 28/12); «Không đến» giữ lead ở L5A để còn theo tiếp.
- **Giai đoạn lead chỉ đi tới**: hẹn → `L5A` (chỉ khi lead còn ≤ L5); Đã test → `L6A` (chưa điểm) hoặc `L6B` (có điểm); Hủy → nhóm con của lý do (chỉ khi ≤ L5); Sửa lại → `L5A`. Lead đã L7, L8 không bị đổi. Lead còn lượt khác **đã test** (ví dụ môn khác) thì Sửa lại hay «chưa có điểm» ở lượt này không đưa giai đoạn, ngày test của lead lùi về.
- **Ngày giờ**: theo múi giờ của file Sheet. Ngày test ghi ô ngày thật (dd/mm/yyyy); giờ dạng chữ `HH:MM`; năm học bắt đầu tháng 7 (gợi ý năm sinh theo khối).
- **SĐT**: bỏ dấu cách, chấm, gạch; `+84`/`84` đầu thành `0`; 9 số (Sheet làm rơi số 0) thêm `0`. Không đủ 10 số đầu 0 thì chặn lúc hẹn, sửa ở dòng lead trước (bộ nạp Phiếu Test đòi đúng dạng này).
- Danh mục giờ test, môn đọc từ `DANH_MUC` (loại `GIO_TEST`, `MON`), chưa có thì dùng mặc định trong mã; lý do huỷ là nhóm con `L5C`…`L5Z`. Không dùng hộp thoại `alert`, `confirm`, `prompt`.

## Kiểm thử

`npx vitest run scripts/apps-script/lead-mkt` dùng SpreadsheetApp, UrlFetchApp giả, dữ liệu giả: tab cơ sở, cột Tháng, mã lead toàn file (cấp trong khoá), danh sách phụ thuộc, công thức `_GOP`, đồng bộ CS4 nhiều tháng, đổ vào file 2027. `hen-test.test.ts` kiểm bảng Hẹn test không cần trình duyệt: hàm thuần (năm sinh, mã hẹn, điểm, ngày giờ, trạng thái phiếu, SĐT) và các hàm bảng gọi (tạo hẹn, cấp mã, tìm lead theo mã khi dòng bị đổi chỗ, dời lịch, chặn hẹn trùng, hủy, không đến, sửa lại, chờ chấm, không kéo lùi giai đoạn, online, CS4). Phần bấm trong bảng (giao diện) thử bằng Playwright ngoài repo.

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

## Đổ vào file 2027 (Q-115)

Menu **HMT → Đổ vào file 2027** chạy lại chuyển đổi rồi ghi dòng đã chuyển vào file «HMT · Lead MKT 2027»:

- File đích: khoá `file_2027` của `CAU_HINH` (id hay đường dẫn; chỉ điền ở file thật). Khoá `co_so_tu_dong` (trống = CS4): cơ sở có tab tự động.
- Mỗi dòng vào đúng tab cơ sở theo cột `Cơ sở` (lead ONLINE vào tab `ONLINE`). Dòng của cơ sở tự động **không** đổ (tab đó lấy từ hệ thống). Dòng thiếu cơ sở bỏ qua (đã có mục `Sửa` ở `CAN_NGUOI_XEM`). File đích chưa có tab của cơ sở thì báo, không tự tạo.
- Không ghi, không xoá cột Z `Cảnh báo` (công thức của tab); nội dung cảnh báo của dòng cũ nằm ở `Cần xem`. Cột ngày (`Ngày giờ nhận`, `Ngày hẹn test`, `Ngày test`, `Ngày chốt`) ghi là **ô ngày thật** (dd/mm/yyyy) để lọc, sắp xếp; cột khác dạng chữ (giữ số 0 đầu SĐT). Tab đích còn 26 cột thì tự thêm cột. Dòng cuối của tab tính theo các cột khác Z (công thức Cảnh báo tràn xuống không làm dòng mới bị nối xa).
- Thêm 3 cột: `Tháng` theo ngày nhận, `Cần xem` gộp các mục `CAN_NGUOI_XEM` của dòng cũ đó (mức: cột · lý do), `Nguồn dòng` = `chuyển đổi`.
- Chạy lại: chỉ thay các dòng `chuyển đổi` đã đổ lần trước, dùng lại đúng chỗ cũ; ít hơn thì xoá chữ chỗ thừa, nhiều hơn thì nối sau dòng cuối. Dòng nhân sự nhập (`Nguồn dòng` trống) không bị dời, không bị sửa.

Hàm làm sạch chép nguyên văn từ `../chuan-bi-nap/LamSach.gs` và `DocNguon.gs` (mỗi Sheet một dự án Apps Script nên không gọi chung được). `chuyen-doi-lead-cu.test.ts` bắt bản chép giống hệt bản gốc: sửa ở bản gốc rồi chép lại.
