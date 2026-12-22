# Bộ quy tắc rà soát UI/UX HMT

> Bản nháp 22/12/2026 (Code B soạn theo thư Chat 09:50, kế hoạch `bao-cao/2026-12-22-ke-hoach-ra-soat-ui-ux.md` mục 3). **Chờ Ra soát phản biện, Chat chốt.** Tài liệu này là thước đo khi rà màn, không thay luật: chỗ nào vênh `docs/spec/`, `docs/design/quyet-dinh-thiet-ke-13-10.md`, canvas anh Trường đã chốt hay `HOP-THU/QUYET-DINH-ANH.md` thì các nguồn đó thắng, ghi chỗ vênh vào phần «Câu hỏi mở» cuối file.

## 0. Cách dùng

- Rà một màn = đi qua checklist kiểu màn (mục 3), mỗi dòng trỏ về một luật `UX-xx` (mục 2). Gặp lệch thì ghi: mã luật, mức, ảnh, chỗ lệch, đề xuất sửa.
- Kết luận một màn theo L-11: chỉ **ĐÚNG / LỆCH / CHƯA KIỂM ĐƯỢC**. Một lệch mức nào cũng làm màn thành LỆCH; mức chỉ để xếp thứ tự sửa.
- Mở màn thật trên trình duyệt (staging) và artifact/canvas; đọc code không thay được. Kiểm ở thu phóng 80% và 100% (bố cục), và ở bề rộng 390px (cổng nào có bản điện thoại).
- Sau khi rà, chấm 1–5 cho bốn mặt (mục 4). Điểm không thay kết luận ĐÚNG/LỆCH; điểm dùng để so tiến bộ giữa các vòng.

### Mức lệch

| Mức | Nghĩa | Ví dụ | Xử lý |
|---|---|---|---|
| **Chặn** | Sai nghiệp vụ, lộ dữ liệu ngoài quyền, mất dữ liệu, không làm được việc chính của màn | Số doanh thu sai; nút Duyệt hiện cho người không có quyền; lỗi 500 làm trống màn | Không gộp, không deploy |
| **Cao** | Làm được nhưng dễ làm sai hoặc mất nhiều bước; vi phạm luật anh đã chốt | Chèn dòng chữ thông báo giữa màn; gộp cột thay vì cuộn ngang; 390px thiếu nội dung so bản máy tính | Sửa trong đợt |
| **Vừa** | Lệch khuôn, lệch nhất quán, khó đọc | Ngày `2026-12-22` lẫn `22/12/2026`; khoảng cách thẻ không đều | Sửa trong đợt hoặc đợt kế, có thẻ |
| **Thấp** | Thẩm mỹ, chữ chưa gọn, không cản việc | Nhãn dài xuống hai dòng; biểu tượng lệch 2px | Gom thành một PR dọn |

## 1. Nguồn tham khảo (đã tóm vào luật bên dưới, không cần đọc lại khi rà)

- Nielsen, 10 nguyên tắc khả dụng (trạng thái hệ thống, khớp đời thực, quyền kiểm soát, nhất quán, phòng lỗi, nhận ra hơn nhớ, linh hoạt, tối giản, giúp sửa lỗi, trợ giúp).
- Material Design 3 và Fluent 2: lưới 4/8px, thang chữ, trạng thái thành phần (hover, focus, disabled, loading), snackbar/toast, hộp thoại, độ tương phản.
- Hướng dẫn bảng dữ liệu (data table) của Material, Fluent, Carbon: căn số phải, cố định cột đầu, cuộn ngang, tiêu đề cột dính, trạng thái rỗng trong bảng.
- Khuôn Odoo cho danh sách: thanh **Filters / Group By / Favorites**, bộ lọc dạng chip trong ô tìm kiếm, Group By nhiều cấp có đếm.
- WCAG 2.2 mức AA: tương phản 4,5:1 (chữ thường), 3:1 (chữ lớn, viền ô, biểu tượng); vùng bấm tối thiểu 24×24px (mục 2.5.8); focus thấy được, không bị che (2.4.11); không chỉ dùng màu để truyền nghĩa (1.4.1); nhập lại không bắt buộc (3.3.7).
- Repo: `docs/design/luat-cho-thiet-ke.md`, `docs/design/quyet-dinh-thiet-ke-13-10.md` (màu, thuật ngữ, khuôn), `docs/design/nhan-tieng-anh-trong-man.md` + `config/nhan-tieng-anh-giu-nguyen.json` (nhãn tiếng Anh giữ nguyên), `docs/design/ban-do-man-hinh.md` (khuôn K01–K14), CLAUDE.md mục Giao diện và Hiệu năng, L-11 (bảy mục soi).

## 2. Luật theo 14 nhóm

Mỗi luật: mã · mức mặc định · nội dung · **ĐÚNG** / **SAI** bằng màn HMT. Mức có thể nâng khi lệch làm sai nghiệp vụ.

### A. Bố cục và phân cụm

- **UX-A01 · Cao.** Thứ tự khối theo việc người dùng làm: điều cần quyết trước ở trên/trái, chi tiết ở dưới/phải. Thứ tự khối phải khớp artifact/canvas đã chốt.
  ĐÚNG: Tổng quan công ty BC-11 đi Kết quả → Tuyển sinh → Tái tục & quy mô → Lớp như artifact. SAI: phần Lớp lên trước Kết quả vì «dễ dựng».
- **UX-A02 · Vừa.** Một khối một ý; tiêu đề khối nói kết luận, không chỉ tên số.
  ĐÚNG: «CS2 đông học sinh nhất (494 lượt); CS5 lấp đầy thấp nhất (51%)». SAI: «Quy mô lớp» rồi để người đọc tự so.
- **UX-A03 · Vừa.** Các thứ liên quan đứng gần nhau, các nhóm khác nhau cách xa hơn (khoảng cách trong nhóm < giữa nhóm).
  ĐÚNG: K06 bản ghi Cơ hội gom «Phụ huynh, SĐT, Email» một nhóm. SAI: SĐT phụ huynh nằm ở nhóm «Nguồn».
- **UX-A04 · Cao.** Bản ghi (K06) giữ cấu trúc: thanh trạng thái + nút hành động trên cùng, smart button có số đếm, tiêu đề + mã, tab nội dung, cột phải «Ghi chú & hoạt động».
  SAI: đặt nút Duyệt ở cuối tab thứ ba.
- **UX-A05 · Vừa.** Nền trắng/khung nội dung kéo tới đáy màn kể cả khi ít dữ liệu (L-11 mục 7c); không để khối cụt lủn giữa màn.
- **UX-A06 · Vừa.** Màn rộng hoặc thu phóng 80% không sinh lề thừa hai bên (L-11 mục 7a); nội dung giãn theo bề rộng, bảng dùng chỗ trống thêm cho cột.
  SAI: khung báo cáo giới hạn bề rộng tối đa, lề hai bên ~158px ở 80% (đã sửa #1584).

### B. Khoảng cách và lưới

- **UX-B01 · Vừa.** Mọi khoảng cách, đệm là bội của 4px (ưu tiên 8, 12, 16, 24, 32). Không số lẻ tự đặt (13px, 18px).
- **UX-B02 · Vừa.** Thẻ, ô số, biểu đồ cùng một hàng cao bằng nhau, đầu và đáy thẳng hàng (L-11 mục 7b).
  SAI: thẻ «Tỉ lệ dừng học» thấp hơn hai thẻ bên cạnh 20px.
- **UX-B03 · Vừa.** Lề trong thẻ đồng đều giữa các thẻ cùng loại trên một màn và giữa các màn cùng khuôn.
- **UX-B04 · Thấp.** Căn lề: chữ căn trái, số căn phải, cột trạng thái/chip căn trái; tiêu đề cột căn theo nội dung cột.
- **UX-B05 · Vừa.** Lưới cột thống nhất: biểu mẫu K07 một hoặc hai cột trường, nhãn cùng bề rộng; không trộn ba cách xếp nhãn trên một biểu mẫu.

### C. Chữ và định dạng

- **UX-C01 · Cao.** Chữ giao diện tiếng Việt có dấu, đúng chính tả; không lộ mã kỹ thuật, tên bảng, mã luật, mã màn, khoá JSON (`M10_TAI_TUC`, `DA_DUYET`, `R-CRM-13`).
  SAI: dòng tóm tắt hiện «M10_TAI_TUC». ĐÚNG: «Tái tục 33%».
- **UX-C02 · Cao.** Nhãn tiếng Anh chỉ dùng đúng danh sách giữ nguyên (`config/nhan-tieng-anh-giu-nguyen.json`): Filters, Group By, Favorites, Save to Favorites, Stage, Sub-stage, Source, Sub-source, Source type, Medium, Assign, Campaign, Time Table, Done. Không dịch các nhãn này; không thêm nhãn tiếng Anh khác.
  SAI: «Bộ lọc / Nhóm theo / Yêu thích» trên thanh K03. SAI: «Status» thay «Trạng thái».
- **UX-C03 · Vừa.** Ngày `dd/mm/yyyy` (trong năm hiện tại được rút `dd/mm` nếu artifact rút), giờ 24h `hh:mm`, múi giờ Việt Nam. Khoảng ngày `01/11–30/11/2026`.
- **UX-C04 · Vừa.** Tiền: dấu chấm phân nghìn, đơn vị «đ» (`5.300.000 đ`); rút gọn chỉ ở thẻ/biểu đồ theo artifact («5,3 tr», «4,14 tỷ»). Không trộn «tr» và «triệu» trên một màn.
- **UX-C05 · Vừa.** Phần trăm: dấu phẩy thập phân (`90,5%`), số chữ số lẻ thống nhất trong một khối. Giờ học: `numeric` hiện tối đa 2 số lẻ, bỏ số 0 thừa (`1,5 h`, không `1,50 h`).
- **UX-C06 · Thấp.** Viết hoa chữ đầu câu/nhãn, không VIẾT HOA cả nhãn trừ nhãn vùng nhỏ có trong artifact. Nút là động từ: «Lưu», «Duyệt», «Tạo phiếu», không «OK».
- **UX-C07 · Vừa.** Ví dụ, chữ gợi ý, dữ liệu minh hoạ dùng **môn Toán** (luật anh chốt), tên lớp kiểu `TOAN-K08-CB-A-001`; không dùng tên, SĐT người thật.
- **UX-C08 · Vừa.** Thuật ngữ thống nhất toàn hệ thống: một khái niệm một từ (Học sinh, không lẫn «Học viên»; Ghi danh, không lẫn «Đăng ký học»; Trưởng cơ sở theo tên vai trò hiện hành).

### D. Thông báo và phản hồi

- **UX-D01 · Cao (luật anh chốt).** **Không chèn dòng chữ thông báo vào giữa giao diện** (băng vàng, đoạn chữ đẩy nội dung xuống). Dùng: toast cho kết quả thao tác; hộp thoại (K08) cho xác nhận và lỗi chặn; gợi ý tại ô cho lỗi nhập; trạng thái rỗng trong chính khối.
  ĐÚNG: Lưu phiếu xong hiện toast «Đã lưu phiếu TT000123». SAI: dòng «Đã lưu thành công» chèn trên đầu biểu mẫu và ở đó mãi. SAI: đoạn «Lưu ý: số liệu tính đến…» chèn giữa hai khối báo cáo (đưa vào chú thích nhỏ của thẻ hoặc biểu tượng ⓘ).
- **UX-D02 · Cao.** Lỗi từ DB hiện câu tiếng Việt của mã lỗi (`HMT_…`), nói chuyện gì sai và làm gì tiếp; không hiện chữ lỗi gốc của Postgres/PostgREST.
  SAI: toast «duplicate key value violates unique constraint». ĐÚNG: «Em này đã có trong lớp TOAN-K08-CB-A-001».
- **UX-D03 · Vừa.** Toast: kết quả thành công tự ẩn (~4 giây); lỗi không tự ẩn, có nút đóng. Không chồng quá 3 toast.
- **UX-D04 · Cao.** Lỗi nhập hiện tại ô (viền đỏ + câu dưới ô), giữ nguyên dữ liệu đã gõ; bấm Lưu khi có lỗi thì cuộn tới ô lỗi đầu tiên.
- **UX-D05 · Cao.** Không dùng `alert`, `confirm`, `prompt` của trình duyệt (CLAUDE.md). Rời màn khi chưa lưu: hộp thoại của ứng dụng (QĐ-Đ18).
- **UX-D06 · Vừa.** Thao tác hàng loạt báo số làm được, số bị bỏ và lý do từng nhóm (QĐ-Đ33); không im lặng bỏ dòng.

### E. Danh sách và cột

- **UX-E01 · Cao (luật anh chốt).** Bảng nhiều cột dùng **thanh cuộn ngang**; **không gộp cột** để «vừa màn» (không ghép SĐT vào cột Tên, không ghép Cơ sở · Lớp vào một ô). Cột đầu (mã/tên) cố định khi cuộn ngang; tiêu đề cột dính khi cuộn dọc.
  SAI: danh sách Ghi danh gộp «Lớp / Giờ còn lại» thành một cột hai dòng. ĐÚNG: hai cột riêng, bảng cuộn ngang.
- **UX-E02 · Chặn.** Phân trang ở máy chủ, mặc định 50 dòng, tối đa 100; lọc, sắp xếp, tìm ở DB (CLAUDE.md Hiệu năng). Không tải cả bảng về trình duyệt.
- **UX-E03 · Vừa.** Cột số căn phải, cùng số chữ số lẻ; cột tiền có đơn vị ở tiêu đề hoặc mỗi ô theo artifact; tổng (nếu có) ở dòng chân, cùng định dạng.
- **UX-E04 · Vừa.** Nút «Cột» cho bật/tắt cột; mặc định đúng bộ cột canvas; người dùng chọn thì nhớ theo người dùng.
- **UX-E05 · Vừa.** Bấm dòng mở bản ghi; ô có liên kết riêng (mã phụ huynh, mã lớp) mở đúng bản ghi đó; có trạng thái hover cho dòng.
- **UX-E06 · Thấp.** Chữ dài cắt bằng «…» một dòng, rê chuột hiện đủ (như mã lớp rút gọn ở Lịch dạy GV); không để dòng cao thấp lộn xộn.

### F. Filters / Group By / Favorites

- **UX-F01 · Cao.** Danh sách K03 có thanh **Filters / Group By / Favorites** đúng nhãn tiếng Anh, bộ lọc đang áp hiện thành chip trong ô tìm kiếm, bỏ từng chip được. Ngoại lệ có quyết định: K12 biểu mẫu (QĐ-Đ12, Đ17), Lịch và Kanban (QUYET-DINH-ANH Q3).
- **UX-F02 · Cao.** Bộ lọc có số đếm khớp danh sách; Group By hiện số dòng mỗi nhóm, mở/thu được, tối đa hai cấp trừ khi màn quy định khác.
  SAI: Filters không có «Cơ sở» ở màn Ghi danh nên không tách được theo cơ sở (16.5).
- **UX-F03 · Vừa.** Lọc mặc định theo vai trò và cơ sở của người xem (Trưởng cơ sở thấy cơ sở mình); bộ lọc mặc định hiện thành chip, bỏ được.
- **UX-F04 · Vừa.** Favorites lưu bộ lọc + Group By + cột; tên do người dùng đặt; «Save to Favorites» giữ chữ tiếng Anh.
- **UX-F05 · Vừa.** Đổi bộ lọc chỉ tải lại phần danh sách, giữ vị trí cuộn ngang/cột đã chọn; URL giữ trạng thái lọc để chia sẻ được (không chứa dữ liệu cá nhân).

### G. Thao tác

- **UX-G01 · Cao.** Mỗi màn một nút chính (nền #CB4D0E, chữ trắng); nút phụ dạng viền. Huỷ, Từ chối, Xoá dạng viền, không nền đỏ đặc cạnh nút cam (QĐ 13/10 mục 6).
- **UX-G02 · Chặn.** Nút chỉ hiện (hoặc chỉ bật) khi người dùng có quyền và trạng thái cho phép; luật kiểm lại ở DB. Nút tắt có lý do khi rê chuột.
  SAI: Trưởng cơ sở thấy nút «Duyệt phiếu thu» (Trưởng cơ sở không duyệt tiền).
- **UX-G03 · Cao.** Khoá nút khi đang lưu, hiện đang xử lý trên chính nút; không cho bấm hai lần tạo hai bản ghi.
- **UX-G04 · Cao.** Thao tác không hoàn tác được (Duyệt, Huỷ, Chốt, Đóng lớp) qua hộp thoại K08: tóm tắt việc sắp làm, trường bắt buộc (lý do), cảnh báo không chặn, lỗi chặn kèm danh sách lý do.
- **UX-G05 · Vừa.** Bấm Tạo mở thẳng khuôn Chi tiết trạng thái trống (QĐ 13/10 mục 4); không có biểu mẫu tạo riêng khác khuôn.
- **UX-G06 · Vừa.** Giáo viên: bấm Lưu, không tự lưu (QĐ-Đ18); bàn phím đi được (Tab, phím số ở K14).

### H. Liên kết và điều hướng

- **UX-H01 · Cao.** Mọi mã bản ghi nhắc trên màn (mã phụ huynh, mã lớp, mã phiếu) bấm được, mở đúng bản ghi; quay lại về đúng chỗ (giữ bộ lọc, trang, vị trí cuộn).
- **UX-H02 · Vừa.** Breadcrumb/tiêu đề cho biết đang ở đâu; menu trái đánh dấu mục đang mở; mục menu chỉ hiện khi vai trò được dùng.
- **UX-H03 · Chặn.** Mở link ngoài quyền: màn «Không có quyền», không lộ dữ liệu, không lộ số đếm.
- **UX-H04 · Vừa.** Smart button có số đếm khớp danh sách mở ra.
- **UX-H05 · Thấp.** Liên kết chữ dùng #AB420F; có gạch chân khi rê chuột; mở cửa sổ mới chỉ khi ra ngoài hệ thống.

### I. Trạng thái màn

- **UX-I01 · Cao.** Mỗi khối có đủ bốn trạng thái: **đang tải** (khung xương đúng hình khối), **rỗng** (câu nói vì sao rỗng và việc tiếp theo), **lỗi** (câu tiếng Việt + nút Thử lại, chỉ khối đó), **không quyền**.
  ĐÚNG: khối lỗi hiện «Chưa tải được số liệu» + Thử lại, các khối khác vẫn hiện. SAI: một khối 500 làm trắng cả màn.
- **UX-I02 · Vừa.** Rỗng khác 0: «Chưa có dữ liệu» khác «0 học sinh»; ô số chưa tính hiện «—», không hiện 0 giả.
  SAI: CS9 không có dữ liệu chuyên cần mà hiện 0,0%.
- **UX-I03 · Vừa.** Biểu đồ: trục số đếm bắt đầu từ 0, không âm (#1587); nhãn cuối đường không chồng nhau; chú giải màu khớp đường.
- **UX-I04 · Vừa.** Dữ liệu cũ/đang tính có dấu thời điểm («Số liệu tới 09:33 22/12») và nút làm mới, không chèn đoạn chữ giữa màn (UX-D01).

### J. Nhất quán

- **UX-J01 · Cao.** Dựng từ khuôn chung (K01–K14); không tự chế hộp thoại, bảng, thẻ mới. Thiếu khuôn: dừng màn đó, báo anh (CLAUDE.md «Khi thiếu khuôn»).
- **UX-J02 · Vừa.** Màu theo hệ thiết kế: cam logo #EF6926 cho điểm nhấn/Stage đang chọn, nút chính #CB4D0E, chữ link #AB420F, viền ô #8A8076, kẻ bảng #E3DDD5. Không mã màu tự đặt.
- **UX-J03 · Vừa.** Cùng một trạng thái cùng một màu chip trên mọi màn (Đang học, Bảo lưu, Dừng…); màu cơ sở trên biểu đồ giống nhau ở mọi báo cáo.
- **UX-J04 · Vừa.** Font Inter cho giao diện và số, Be Vietnam Pro cho tiêu đề; biểu tượng Lucide nét 1,5px; không trộn bộ biểu tượng.
- **UX-J05 · Vừa.** Cùng một số hiện ở hai nơi phải bằng nhau (tiêu đề «877 học sinh đang học» = tổng cột theo cơ sở); không làm tròn khác nhau.

### K. Quyền

- **UX-K01 · Chặn.** Dữ liệu ngoài phạm vi cơ sở không hiện ở bất kỳ đâu: danh sách, số đếm, gợi ý tìm kiếm, biểu đồ, xuất file.
- **UX-K02 · Cao.** Ô chọn cơ sở trên thanh trên chỉ cho Admin, Kế toán (và vai trò được cấp); đổi cơ sở thì mọi khối đổi theo.
- **UX-K03 · Cao.** Trường không được sửa hiện dạng chỉ đọc (không phải ô nhập bị tắt trông như lỗi); có lý do khi rê chuột nếu do trạng thái.
- **UX-K04 · Chặn.** Không hiện dữ liệu nhạy cảm ngoài nhu cầu màn (SĐT đầy đủ, CCCD) ở danh sách; xuất file ghi nhật ký (QĐ-Đ45).

### L. Hiệu năng cảm nhận

- **UX-L01 · Cao.** Danh sách mở dưới ~1 giây, lưu một thao tác dưới ~1 giây (mục tiêu tham chiếu CLAUDE.md); báo cáo mỗi khối dưới ~1,5 giây trên dữ liệu thật.
- **UX-L02 · Chặn.** Không lỗi 400/500 trong console/mạng khi mở màn và thao tác chính (L-11 mục 6). Hết thời gian 8 giây của DB là Chặn.
- **UX-L03 · Vừa.** Khối tải độc lập, khối nhanh hiện trước; không chặn cả màn chờ khối chậm nhất.
- **UX-L04 · Vừa.** Chỉ tải lại phần thay đổi; lưu xong không tải lại cả trang; lỗi mạng có Thử lại.

### M. Điện thoại 390px

- **UX-M01 · Cao (luật anh chốt).** Ở bề rộng 390px, màn có **đúng nội dung của bản máy tính**: cùng khối, cùng trường, cùng nút, cùng số; chỉ đổi cách xếp (xếp dọc, thẻ thay bảng dưới 640px theo K03). Không ẩn khối, cột hay nút để cho gọn.
  SAI: bản điện thoại danh sách Ghi danh bỏ cột «Giờ còn lại». ĐÚNG: thẻ ghi danh có đủ các trường của cột.
- **UX-M02 · Cao.** Không cuộn ngang cả trang ở 390px; bảng nhiều cột được cuộn ngang trong khung bảng (UX-E01).
- **UX-M03 · Vừa.** Vùng bấm tối thiểu 44×44px trên điện thoại (WCAG tối thiểu 24×24px); nút chính trong tầm ngón cái (đáy màn) với K12.
- **UX-M04 · Vừa.** Chữ không nhỏ hơn 14px ở nội dung, 12px ở chú thích; ô nhập 16px trở lên để iPhone không tự phóng to.
- **UX-M05 · Vừa.** Thanh Filters/Group By/Favorites vẫn có trên điện thoại (gom vào một nút mở ngăn kéo được), giữ nhãn tiếng Anh.

### N. Thẩm mỹ

- **UX-N01 · Thấp.** Chỉ giao diện sáng; nền trung tính ấm, không xám lạnh lẫn vào.
- **UX-N02 · Thấp.** Thứ bậc chữ rõ: một cỡ tiêu đề màn, một cỡ tiêu đề khối, một cỡ nội dung; không quá 4 cỡ chữ trên một màn.
- **UX-N03 · Thấp.** Không trang trí thừa: không bóng đổ đậm, không viền kép, không biểu tượng không có nghĩa.
- **UX-N04 · Vừa.** Tương phản đạt WCAG 2.2 AA (chữ 4,5:1; chữ lớn, viền ô, biểu tượng 3:1); không chỉ dùng màu để phân biệt (thêm chữ/hình: chip có chữ, đường có nhãn cuối).
- **UX-N05 · Thấp.** Biểu đồ: không quá 6 màu một biểu đồ, lưới nhạt, không hiệu ứng 3D, nhãn trực tiếp trên đường thay chú giải xa.

## 3. Checklist theo kiểu màn

Đánh dấu từng dòng ĐÚNG / LỆCH (ghi mã luật) / CHƯA KIỂM ĐƯỢC. Mọi kiểu màn đều qua thêm 7 mục L-11 (khối và thứ tự; chữ; màu, cỡ, căn, khoảng; trạng thái; số và định dạng; console 400/500; bố cục 80%/100%).

### 3.1 Danh sách (K03)
- [ ] Thanh Filters / Group By / Favorites đúng nhãn, chip bộ lọc bỏ được (F01, C02)
- [ ] Bộ cột mặc định đúng canvas; không gộp cột; cuộn ngang trong bảng; cột đầu cố định, tiêu đề dính (E01, E04)
- [ ] Phân trang máy chủ 50/100; tổng số dòng đúng; đổi trang không tải lại cả màn (E02, L04)
- [ ] Số căn phải, ngày/tiền/% đúng định dạng (E03, C03–C05)
- [ ] Group By có đếm, hai cấp; lọc theo cơ sở/vai trò mặc định đúng (F02, F03)
- [ ] Bấm dòng mở bản ghi; quay lại giữ bộ lọc và vị trí (E05, H01)
- [ ] Chọn nhiều + thao tác hàng loạt báo số làm được/bị bỏ (D06)
- [ ] Rỗng, đang tải, lỗi, không quyền (I01, I02, H03)
- [ ] Không thấy dữ liệu ngoài cơ sở; xuất file đúng quyền (K01, K04)

### 3.2 Chi tiết / biểu mẫu (K06, K07)
- [ ] Thanh trạng thái + nút hành động trên cùng; một nút chính; smart button có đếm khớp (A04, G01, H04)
- [ ] Nhóm trường hợp lý, nhãn cùng cột, khoảng cách bội 4 (A03, B01, B05)
- [ ] Lỗi tại ô, giữ dữ liệu, cuộn tới ô lỗi; lỗi DB thành câu tiếng Việt (D04, D02)
- [ ] Khoá nút khi lưu; lưu xong toast, không chèn dòng chữ (G03, D01, D03)
- [ ] Trường chỉ đọc theo quyền/trạng thái rõ ràng (K03)
- [ ] Rời màn khi chưa lưu: hộp thoại ứng dụng (D05)
- [ ] Mã liên quan bấm được (H01); cột phải «Ghi chú & hoạt động» (A04)

### 3.3 Hộp thoại (K08)
- [ ] Tiêu đề là việc sắp làm; tóm tắt đối tượng bị tác động (G04)
- [ ] Trường bắt buộc (lý do) có kiểm tại ô (D04)
- [ ] Cảnh báo không chặn khác lỗi chặn; lỗi chặn kèm danh sách lý do (G04)
- [ ] Nút chính là động từ đúng việc («Huỷ phiếu», không «OK»); nút thoát dạng viền (C06, G01)
- [ ] Esc/nút đóng không làm mất dữ liệu đã gõ khi chưa xác nhận; focus vào ô đầu, giữ focus trong hộp (N04, WCAG 2.4.11)
- [ ] Ở 390px hộp thoại thành trang/ngăn kéo đủ nội dung (M01)

### 3.4 Dashboard / báo cáo (K09)
- [ ] Bộ lọc kỳ + so với + cơ sở; đổi thì mọi khối đổi (K02)
- [ ] Thứ tự khối khớp artifact; tiêu đề khối nói kết luận (A01, A02)
- [ ] Thẻ cùng hàng cao bằng nhau; không lề thừa ở 80%; nền tới đáy (B02, A05, A06)
- [ ] Số khớp chéo giữa các khối và với màn chi tiết (J05)
- [ ] Trục bắt đầu 0, không âm; nhãn không chồng; màu cơ sở thống nhất (I03, J03, N05)
- [ ] Mỗi khối tự tải, tự báo lỗi + Thử lại; dưới ~1,5 giây; không 500 (I01, L01–L03)
- [ ] Rỗng/«—» khác 0 (I02); dấu thời điểm số liệu (I04)

### 3.5 Điện thoại 390px
- [ ] Đủ khối, trường, nút, số như bản máy tính (M01)
- [ ] Không cuộn ngang cả trang; bảng cuộn trong khung hoặc thành thẻ dưới 640px (M02, E01)
- [ ] Vùng bấm ≥ 44px, nút chính trong tầm ngón cái (M03)
- [ ] Chữ ≥ 14px, ô nhập ≥ 16px (M04)
- [ ] Filters/Group By/Favorites vẫn dùng được (M05)
- [ ] Bàn phím ảo không che ô đang nhập và nút Lưu

## 4. Chấm điểm 1–5 cho bốn mặt

| Điểm | Đúng nghiệp vụ | Dễ dùng | Nhất quán | Thẩm mỹ |
|---|---|---|---|---|
| 5 | Mọi số, luật, quyền khớp spec; không lệch nào | Việc chính ≤ 3 bước, không cần hỏi; lỗi tự giải thích | Đúng khuôn, màu, chữ, định dạng như mọi màn cùng loại | Gọn, thứ bậc rõ, khớp artifact |
| 4 | Chỉ lệch chữ/nhãn không đổi nghĩa | Làm được một mình, 1 chỗ phải đoán | 1–2 lệch Vừa/Thấp | 1–2 lệch Thấp |
| 3 | Có lệch Cao nhưng số vẫn đúng | Phải thử vài lần hoặc thiếu phản hồi | Nhiều lệch Vừa, vẫn nhận ra khuôn | Lệch khoảng cách/cỡ chữ thấy rõ |
| 2 | Có số sai hoặc luật sai ở việc phụ | Dễ thao tác nhầm, thiếu trạng thái | Tự chế kiểu riêng một phần | Lộn xộn, thụt thò |
| 1 | Sai việc chính, lộ quyền, mất dữ liệu (Chặn) | Không làm được việc chính | Không theo khuôn | Không dùng được để trình bày |

Ghi điểm theo dạng `Đúng 4 · Dễ 3 · Nhất quán 4 · Thẩm mỹ 3` kèm mã luật lệch giải thích mỗi điểm dưới 5.

## 5. Mẫu ghi kết quả rà một màn

```
Màn: BC-11 Tổng quan công ty · staging <sha> · <tài khoản thử> · 100% / 80% / 390px
Kết luận: LỆCH
Lệch:
- UX-I03 · Vừa · biểu đồ «Học sinh đang học 12 tháng» trục xuống −200 · ảnh … · đề xuất đặt đáy 0
- UX-D01 · Cao · …
Điểm: Đúng 5 · Dễ 4 · Nhất quán 4 · Thẩm mỹ 3
```

## 6. Câu hỏi mở cho Ra soát / Chat

1. K03 trong `ban-do-man-hinh.md` ghi «phân trang 25», CLAUDE.md ghi mặc định 50, tối đa 100. Bộ quy tắc đang theo CLAUDE.md (UX-E02); cần chốt sửa bản đồ màn hình.
2. Vùng bấm điện thoại: WCAG 2.2 AA chỉ đòi 24×24px; UX-M03 đề xuất 44×44px theo hướng dẫn iOS/Material. Chat chốt mức (đề xuất Vừa).
3. UX-D01 «không chèn dòng chữ»: chú thích nhỏ cố định dưới thẻ báo cáo (ví dụ «Không tính học sinh hết gói không tái tục») có tính là dòng chữ chèn không? Bộ quy tắc đang coi chú thích thuộc thẻ (có trong artifact) là được, câu thông báo trạng thái/kết quả là không được.
4. Định dạng ngày trong năm hiện tại có rút `dd/mm` không: cần chốt một cách cho mọi màn (UX-C03).
