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
