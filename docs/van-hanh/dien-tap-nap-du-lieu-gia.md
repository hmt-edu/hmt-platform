# Diễn tập nạp dữ liệu bằng file GIẢ cỡ một cơ sở (KHO 3.9)

Hai file trong `docs/van-hanh/mau/`, sinh bằng `node scripts/nap-du-lieu/sinh-file-gia.ts`:
- `HMT5_DIEN_TAP_CS5_LAN1_SACH.xlsx`: bản sạch. **Nạp thật** đúng thứ tự phải ra **0 Lỗi, 0 Hoãn**; tab `DOI_SOAT` khớp hết. Ở bước **Xem trước** của Nạp cả bộ, mỗi tab chạy độc lập và không ghi gì, nên tab sau không thấy tab trước: 05_COHOI ra Lỗi `HMT_NGUOI_PHU_TRACH_SAI` (người dùng chưa có), 02, 04, 09, 06 ra Hoãn, 03 cảnh báo chưa ghép giáo viên. Đó là đúng, không phải lỗi file.
- `HMT5_DIEN_TAP_CS5_LAN1_BAN.xlsx`: bản sạch + 48 dòng lỗi cố ý ở cuối các tab (mỗi dòng MỘT lỗi) và dòng phụ thuộc ra Hoãn. Tab `KET_QUA_DU_KIEN` ghi kết quả hàm nạp phải báo cho từng dòng bẩn (Hợp lệ, Trùng, Lỗi, Hoãn, mã lỗi) và số đối soát dự kiến (file, hệ thống, chênh).

Toàn bộ là dữ liệu giả: tên dạng `HD1 …`, SĐT dải `09001xxxxx`, email `@example.test`. Số trong file là số minh hoạ.

## Cỡ bản sạch (một cơ sở)
18 người dùng (1 Trưởng cơ sở, 3 tư vấn, 1 CSKH, 1 kế toán, 10 giáo viên, 2 trợ giảng) · 25 lớp (2 lớp riêng, 2 lớp sắp khai giảng, 1/3 lớp hai buổi mỗi tuần, có lớp Online) · 300 phụ huynh (50 có hai con, 1/6 có SĐT thứ hai) · 350 học sinh (vài em chỉ có năm sinh) · 400 ghi danh (Đang học, Đã xếp lớp, Chờ xếp lớp, Bảo lưu; 3 em hai ghi danh cùng lớp; có ghi danh hết giờ) · 100 dòng số dư (60 công nợ, 40 thu thừa) · 200 cơ hội L1–L8 (50 SĐT mới chưa là phụ huynh) · 150 phiếu test (Hoàn thành có điểm, Chờ GV chấm, Nháp, Huỷ) · 07, 08 vài dòng để đối chiếu.

Khuôn cột theo hàm nạp sau migration 811–817 (xem `docs/nghiep-vu/nap-du-lieu.md`), gồm cột mới: `hinh_thuc`, `so_buoi_da_hoc`, `tong_so_buoi` (Lớp); `email` (Phụ huynh); `ma_ghi_danh_cu`, `hoc_phi_con_du_dong` (bắt buộc), `bao_luu_tu`, `bao_luu_den` (Ghi danh); `nam_sinh` (Cơ hội); `hinh_thuc_test`, `cap_de`, `gv_cham` (Phiếu test). Giáo viên ghép theo `ma_nv` = `ma_gv`. Lịch các lớp của một giáo viên không chồng giờ (luật chặn trùng giờ người dạy, mig 808). Lớp khối từ 7 dùng Đại số/Hình học nên qua được cả khi bật luật môn theo khối.

## Trước khi nạp (trên staging)
1. Cơ sở nạp (mặc định CS5) đã bật **Vận hành lớp**.
2. Đặt `opening_balance_date` của cơ sở = **2026-11-17**, đúng ngày chốt của file giả (hằng `NGAY_CHOT_GIA` trong `scripts/nap-du-lieu/du-lieu-gia.ts`; ngày vào lớp, bảo lưu, ngày tạo cơ hội, ngày test trong file dựng quanh ngày này). Muốn ngày chốt khác thì sửa hằng đó rồi sinh lại file (script chưa có tham số dòng lệnh cho ngày chốt); tham số khung chương trình bắt buộc (`class_curriculum_required_enabled`) đang **tắt**.
3. Đối soát cộng dồn mọi bản ghi có mã cũ của cơ sở: cơ sở đã có dữ liệu nạp từ trước thì tab `DOI_SOAT` sẽ Lệch đúng bằng phần cũ.
4. Bản bẩn chứa nguyên bản sạch: nạp bản bẩn trên cơ sở/lần CHƯA nạp bản sạch. Muốn diễn tập lại trên cùng staging thì sinh lần khác: `node scripts/nap-du-lieu/sinh-file-gia.ts --lan 2` (đổi tiền tố `HD2`, dải SĐT `09002…`, không đụng lần 1). Đổi cơ sở: `--co-so CS4`. Ghi ra thư mục khác: `--ra <thư mục>`.

## Lưu ý khi đọc kết quả bản bẩn
- (Q-127: «Đóng» trên Sheet là ngừng tuyển, file nạp ghi «Đang chạy»; «đã đóng» dưới đây là lớp hết thật.) Dòng ghi danh vào lớp **đã đóng** chỉ ra Hợp lệ (Chờ xếp lớp) khi tab Lớp đã nạp THẬT trước đó (hệ thống tra lần nạp Lớp gần nhất).
- Lý do Hoãn trỏ dòng gốc chỉ có khi tab gốc đã nạp thật (xem trước không ghi kết quả dòng).
- Dòng bẩn `03_LOP` trùng giờ giáo viên (`HMT_TRUNG_GIO_NGUOI_DAY`) chỉ ra Lỗi khi nạp thật (Xem trước không sinh buổi của lớp trước). Dòng năm học 2526 ra `HMT_DANH_MUC_KHONG_CO` nếu staging chưa ai thêm năm học này.
- Cần gộp đủ #1220 (cột `hoc_phi_con_du_dong`), #1215 (`so_buoi_da_hoc`, `tong_so_buoi`), #1216 (`hinh_thuc_test`, `cap_de`, `gv_cham`) trước khi diễn tập; thiếu PR nào thì cột đó bị màn Nhập bỏ qua.
- Tab Người dùng nạp qua Edge Function: kết quả dòng Lỗi chỉ có câu, không có mã.

## Kiểm thử
`scripts/nap-du-lieu/du-lieu-gia.test.ts` (Vitest): đúng cỡ, chạy lại ra cùng dữ liệu, chỉ SĐT/tên giả, không chồng giờ giáo viên, giờ ghi danh khớp, phiếu test gắn được cơ hội và học sinh, bản bẩn có đủ bốn loại kết quả và vị trí dòng đúng.
