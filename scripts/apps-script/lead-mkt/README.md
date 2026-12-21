# Khuôn file Lead MKT 2027 (Apps Script)

Việc 15.3 (Q-92, Q-94 anh Trường chốt 21/12/2026). Script gắn vào file Google Sheet theo dõi lead marketing: tạo tab tháng mới, gắn danh sách chọn theo tab `DANH_MUC`, danh sách phụ thuộc và tự điền mã lead. File trong repo là nguồn chính: sửa ở đây, rồi dán lại vào file.

## Tab của file

- `MẪU Lead MKT (chuẩn)`: khuôn 26 cột (dòng 1 nhóm cột, dòng 2 tiêu đề, dữ liệu từ dòng 3). Mọi tab tháng nhân bản từ tab này.
- `Lead MKT Tmm-yyyy`: các cơ sở nhập tay.
- `Lead MKT Tmm-yyyy · CS4 (tự động)`: CS4 không nhập tay. Tab bị khoá; script đồng bộ từ hệ thống **chưa nối** (việc 15.4).
- `Báo cáo tháng`: ô C3 là tháng đang xem.
- `DANH_MUC`: bảng gốc cột A–E (`loai`, `ten`, `cha`, `ma`, `dang_dung`) và cột danh sách H–O (công thức FILTER từ hàng 2): H Source, I Channel, J Medium, K Giai đoạn, L Nhóm con, M Cơ sở, N Người phụ trách, O Khối.

## Cài (chủ file, trên trình duyệt, đúng tài khoản Google sở hữu file)

1. Mở file Sheet → Tiện ích mở rộng → Apps Script. Xoá mã mẫu, dán nguyên `LeadMkt.gs`, lưu.
2. Tải lại file Sheet. Menu **HMT** hiện ra (do `onOpen`).
3. Bấm một mục trong menu HMT lần đầu: Google hỏi cấp quyền cho chính file này, chủ file đồng ý một lần. Danh sách phụ thuộc và tự điền mã (`onEdit`) chạy được ngay, không cần cấp quyền.
4. Không có khoá, mật khẩu hay id file nào trong mã. Khi nối đồng bộ CS4 (15.4), khoá đặt ở Script Properties của file thật, không dán vào mã.

## Menu HMT

- **Tạo tab tháng mới**: tạo cặp tab (nhập tay, CS4 tự động) cho tháng kế tiếp tháng mới nhất đang có. Chưa có tab tháng nào thì lấy tháng hiện tại. Tab đã có thì không tạo lại, không ghi đè. Ô C3 của `Báo cáo tháng` chuyển sang tháng mới.
- **Cập nhật danh mục**: gắn lại danh sách chọn cho mọi tab nhập tay theo các cột danh sách của `DANH_MUC`. Chạy sau khi sửa bảng gốc.
- **Đồng bộ tab CS4**: chưa nối hệ thống, chỉ báo một dòng.

## Luật trong mã

- **Danh sách phụ thuộc:** chọn Source thì xoá Channel, Medium và gắn danh sách Channel theo Source. Chọn Channel thì gắn Medium. Chọn Giai đoạn thì gắn Nhóm con. Mục cha không có tầng dưới (ví dụ Hotline) thì bỏ danh sách chọn. Chỉ lấy mục có `dang_dung = Có`.
- **Mã lead:** nhập số điện thoại ở dòng chưa có mã thì điền `MKT<yymm>-<4 chữ số>` theo tháng của tab. Số lấy bằng số lớn nhất đang có cộng 1, không lấp lỗ hổng. Dòng đã có mã thì không ghi đè.
- **Bỏ qua:** tab CS4 tự động, dòng tiêu đề, và sửa nhiều ô cùng lúc (dán khối).
- Chỉ báo bằng toast, không dùng hộp thoại `alert`, `confirm`, `prompt`. Danh mục không viết cứng trong mã: đọc từ tab `DANH_MUC`.
- Script chưa chuẩn hoá số điện thoại: giữ nguyên chữ người nhập.

## Kiểm thử

`npx vitest run scripts/apps-script/lead-mkt` dùng SpreadsheetApp giả, dữ liệu giả. Bài kiểm có tên tab, tháng kế tiếp, mã lead, danh sách phụ thuộc và các ca bỏ qua.

# Chuyển đổi Lead MKT cũ (`ChuyenDoiLeadCu.gs`)

Việc 15.5 (Q-94 anh Trường chốt 21/12/2026). Script gắn vào **một file chuyển đổi riêng**, không gắn vào file Lead MKT 2027. Nó CHỈ ĐỌC các tab `Lead MKT Tx` kiểu cũ (cột lệch giữa các tháng, Tình trạng gõ tay, Nguồn một tầng, tên gọi người phụ trách) rồi ghi ra khuôn 2027 (26 cột như tab mẫu của `LeadMkt.gs`) cộng 3 cột truy vết `Tab cũ`, `Dòng cũ`, `Đã có trên hệ thống`. Tab nguồn không bị sửa.

## Cài

1. Tạo file Sheet chuyển đổi, mở Tiện ích mở rộng → Apps Script, dán nguyên `ChuyenDoiLeadCu.gs`, lưu, tải lại file. Menu **HMT → Chuyển đổi tab cũ sang khuôn 2027**.
2. Điền các tab cấu hình (dòng 1 là tiêu đề):
   - `CAU_HINH` (`khoa`, `gia_tri`): `tab_nguon` (mẫu tên tab, `*` thay mọi chữ, nhiều mẫu cách `;`, mặc định `Lead MKT T*`), `file_nguon` (đường dẫn hay id file cũ; trống thì đọc chính file này), `dong_tieu_de`.
   - `COT_NGUON` (`khoa`, `tieu_de`, `gop`, `bat_buoc`): các tên cột có thể gặp, cách `;`. `gop = Có` thì nối mọi cột khớp.
   - `QUY_DOI` (`muc`, `gia_tri_cu`, `gia_tri_moi`): `CO_SO`, `NGUON` (`Source|Channel|Medium`), `TINH_TRANG` (`Giai đoạn|Nhóm con`, đúng chữ `DANH_MUC`), `NHAN_VIEN` (tên gọi → tên đăng nhập).
   - `DA_CO_TREN_HE_THONG`: cột A là SĐT đã có cơ hội trên hệ thống.
3. Id hay đường dẫn file thật chỉ điền vào ô `file_nguon` của file chuyển đổi, không đưa vào repo.

## Kết quả

Mỗi lần chạy ghi đè ba tab của file chuyển đổi: `KET_QUA_CHUYEN_DOI` (dòng đã chuyển), `CAN_NGUOI_XEM` (mức `Sửa` hay `Lưu ý`, tab, dòng, cột, giá trị cũ, lý do), `TONG_KET` (số dòng đọc, bỏ, xuất, trùng, đã có).

- Bỏ dòng trống và dòng `Valid = FALSE` (ghi Lưu ý). Giá trị chưa có quy đổi thì để trống và ghi `Sửa`.
- Trùng SĐT giữa các tháng, hay đã có trên hệ thống, chỉ đánh dấu, không bỏ.
- L8 thiếu ngày chốt ghi `Sửa`; từ L5 nhắc tên và năm sinh học sinh.
- Chỉ báo bằng toast. Danh mục và quy đổi đọc từ tab, không viết cứng.

Hàm làm sạch chép nguyên văn từ `../chuan-bi-nap/LamSach.gs` và `DocNguon.gs` (mỗi Sheet một dự án Apps Script nên không gọi chung được). `chuyen-doi-lead-cu.test.ts` bắt bản chép giống hệt bản gốc: sửa ở bản gốc rồi chép lại.
