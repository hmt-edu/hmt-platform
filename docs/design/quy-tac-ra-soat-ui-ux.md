# Bộ quy tắc rà soát UI/UX HMT

> Bản nháp 22/12/2026 (Code B soạn theo thư Chat 09:50 và 09:55, kế hoạch `bao-cao/2026-12-22-ke-hoach-ra-soat-ui-ux.md` mục 3). **Chờ Ra soát phản biện, Chat chốt.**
>
> **Độc lập với tư duy thiết kế của đội (anh chốt 09:55).** Luật `UX-xx` ở mục 2 lấy **chỉ từ chuẩn bên ngoài** (mục 1). Tài liệu thiết kế của đội (`luat-cho-thiet-ke.md`, `quyet-dinh-thiet-ke-*`, khuôn trong `ban-do-man-hinh.md`, canvas) là **thứ được chấm**, không phải nguồn luật. Luật anh Trường đã chốt nằm riêng ở **Phụ lục A**; chỗ một luật UX-xx vênh Phụ lục A thì Phụ lục A thắng. Màn HMT chỉ dùng làm ví dụ ĐÚNG/SAI.

## 0. Cách dùng

- Rà một màn = đi qua checklist kiểu màn (mục 4), mỗi dòng trỏ về một luật `UX-xx` hoặc `PA-xx` (Phụ lục A). Gặp lệch thì ghi: mã luật, mức, ảnh, chỗ lệch, đề xuất sửa.
- Kết luận một màn: chỉ **ĐÚNG / LỆCH / CHƯA KIỂM ĐƯỢC** (L-11). Một lệch mức nào cũng làm màn thành LỆCH; mức chỉ để xếp thứ tự sửa.
- Mở màn thật trên trình duyệt; đọc code không thay được. Kiểm ở thu phóng 80% và 100%, và ở bề rộng 390px.
- Sau khi rà, chấm 1–5 cho bốn mặt theo thang có neo (mục 3). Điểm không thay kết luận; điểm dùng để so giữa các vòng và với sản phẩm hàng đầu.

### Mức lệch

| Mức | Nghĩa | Ví dụ |
|---|---|---|
| **Chặn** | Sai nghiệp vụ, lộ dữ liệu ngoài quyền, mất dữ liệu, không làm được việc chính | Số doanh thu sai; nút Duyệt hiện cho người không có quyền; một lỗi 500 làm trắng cả màn |
| **Cao** | Làm được nhưng dễ làm sai, thiếu phản hồi, vi phạm Phụ lục A | Lưu xong không có phản hồi; gộp cột thay vì cuộn ngang |
| **Vừa** | Lệch nhất quán, khó đọc, lệch chuẩn truy cập | Ngày `2026-12-22` lẫn `22/12/2026`; chữ xám tương phản 3:1 |
| **Thấp** | Thẩm mỹ, chữ chưa gọn, không cản việc | Biểu tượng lệch 2px; nhãn xuống hai dòng |

## 1. Nguồn luật (chỉ chuẩn bên ngoài)

| Mã nguồn | Nguồn | Lấy gì |
|---|---|---|
| **NN** | Jakob Nielsen, 10 nguyên tắc khả dụng (NN/g) | N1 trạng thái hệ thống · N2 khớp đời thực · N3 quyền kiểm soát, hoàn tác · N4 nhất quán, chuẩn · N5 phòng lỗi · N6 nhận ra hơn nhớ · N7 linh hoạt, tăng tốc · N8 tối giản · N9 giúp nhận ra và sửa lỗi · N10 trợ giúp |
| **M3** | Google Material Design 3 | Lưới 4/8dp, thang chữ, trạng thái thành phần, snackbar, hộp thoại, nút (filled/outlined/text), vùng bấm 48dp, bố cục thích ứng |
| **F2** | Microsoft Fluent 2 | Lưới 4px, thứ bậc nút (một nút chính), MessageBar/Toast, Dialog, trạng thái rỗng, tiêu đề trang |
| **BDL** | Hướng dẫn bảng dữ liệu: Material data table, Fluent DataGrid, IBM Carbon data table, Atlassian dynamic table | Căn số phải, tiêu đề dính, cột đầu cố định, cuộn ngang, mật độ dòng, chọn nhiều + thao tác hàng loạt, phân trang, rỗng trong bảng |
| **ODO** | Odoo 17 (list/form view) | Thanh Filters / Group By / Favorites, bộ lọc dạng chip trong ô tìm kiếm, Group By nhiều cấp có đếm, form có thanh trạng thái + nút ở đầu, smart button có số, chatter bên phải |
| **WCAG** | WCAG 2.2 mức AA | 1.3.1 thông tin và quan hệ · 1.4.1 không chỉ dùng màu · 1.4.3 tương phản 4,5:1 · 1.4.10 reflow 320px · 1.4.11 tương phản thành phần 3:1 · 1.4.12 giãn chữ · 2.1.1 bàn phím · 2.4.3 thứ tự focus · 2.4.7, 2.4.11 focus thấy được, không bị che · 2.5.8 vùng bấm 24×24px · 3.3.1 nhận diện lỗi · 3.3.3 gợi ý sửa · 3.3.7 không nhập lại · 4.1.3 thông báo trạng thái |

## 2. Luật theo 14 nhóm

Mỗi luật: mã · mức mặc định · nguồn · nội dung · **ĐÚNG** / **SAI** bằng màn HMT. Mức có thể nâng khi lệch làm sai nghiệp vụ.

### A. Bố cục và phân cụm

- **UX-A01 · Cao · N8, F2.** Thứ tự khối theo việc người dùng làm: điều cần quyết trước ở trên/trái, chi tiết ở dưới/phải.
  ĐÚNG: Tổng quan công ty đi Kết quả → Tuyển sinh → Tái tục & quy mô → Lớp. SAI: bảng chi tiết lớp nằm trên các thẻ số tổng.
- **UX-A02 · Vừa · N8.** Một khối một ý; tiêu đề khối nói kết luận, không chỉ tên số.
  ĐÚNG: «CS2 đông học sinh nhất (494 lượt); CS5 lấp đầy thấp nhất (51%)». SAI: «Quy mô lớp» rồi để người đọc tự so.
- **UX-A03 · Vừa · M3 (gần nhau = liên quan).** Thứ liên quan đứng gần nhau; khoảng cách trong nhóm nhỏ hơn giữa các nhóm.
  ĐÚNG: bản ghi Cơ hội gom «Phụ huynh, SĐT, Email» một nhóm. SAI: SĐT phụ huynh nằm ở nhóm «Nguồn».
- **UX-A04 · Cao · ODO, F2.** Trang bản ghi: thanh trạng thái và nút hành động ở đầu trang, tiêu đề + mã nổi bật, liên kết tới bản ghi liên quan có số đếm, lịch sử trao đổi tách cột/khối riêng.
  SAI: nút Duyệt nằm cuối tab thứ ba.
- **UX-A05 · Vừa · M3 (bố cục thích ứng).** Vùng nội dung giãn theo bề rộng cửa sổ; không có lề trống thừa hai bên ở màn rộng hay thu phóng 80%; nền khung nội dung kéo tới đáy màn khi ít dữ liệu.
  SAI: khung báo cáo giới hạn bề rộng tối đa, lề hai bên ~158px ở 80% (đã sửa #1584).
- **UX-A06 · Vừa · N8.** Không khối trống, không khối chỉ có một số lẻ loi chiếm cả hàng; khối hiếm dùng thu gọn hoặc chuyển xuống dưới.

### B. Khoảng cách và lưới

- **UX-B01 · Vừa · M3, F2.** Mọi khoảng cách, đệm là bội của 4px (ưu tiên 8, 12, 16, 24, 32). Không số lẻ tự đặt (13px, 18px).
- **UX-B02 · Vừa · M3.** Thẻ, ô số, biểu đồ cùng một hàng cao bằng nhau, mép trên và mép dưới thẳng hàng.
  SAI: thẻ «Tỉ lệ dừng học» thấp hơn hai thẻ bên cạnh 20px.
- **UX-B03 · Vừa · N4.** Đệm trong thẻ đồng đều giữa các thẻ cùng loại trên một màn và giữa các màn cùng kiểu.
- **UX-B04 · Thấp · BDL.** Chữ căn trái, số căn phải, chip trạng thái căn trái; tiêu đề cột căn theo nội dung cột.
- **UX-B05 · Vừa · M3, F2.** Biểu mẫu dùng một cách xếp nhãn (trên ô hoặc trái ô) cho cả biểu mẫu; nhãn cùng bề rộng; một hoặc hai cột trường, không trộn.

### C. Chữ và định dạng

- **UX-C01 · Cao · N2.** Dùng ngôn ngữ người dùng: tiếng Việt có dấu, đúng chính tả; không lộ mã kỹ thuật, tên bảng, mã luật, khoá dữ liệu (`M10_TAI_TUC`, `DA_DUYET`).
  SAI: dòng tóm tắt hiện «M10_TAI_TUC». ĐÚNG: «Tái tục 33%».
- **UX-C02 · Vừa · N4.** Một ngôn ngữ thống nhất cho nhãn; ngoại lệ chỉ theo danh sách anh chốt (PA-05).
  SAI: «Status» ở một màn, «Trạng thái» ở màn khác.
- **UX-C03 · Vừa · N2, N4.** Ngày theo thói quen Việt Nam `dd/mm/yyyy`, giờ 24h `hh:mm`, múi giờ Việt Nam; một cách viết trên toàn hệ thống.
- **UX-C04 · Vừa · N2, N4.** Tiền: dấu chấm phân nghìn, đơn vị «đ» (`5.300.000 đ`); rút gọn («5,3 tr», «4,14 tỷ») chỉ ở thẻ/biểu đồ, cùng một cách trên một màn.
- **UX-C05 · Vừa · N4.** Phần trăm dấu phẩy thập phân (`90,5%`), số chữ số lẻ thống nhất trong một khối; bỏ số 0 thừa ở số giờ (`1,5 h`).
- **UX-C06 · Thấp · M3, F2.** Viết hoa chữ đầu câu, không viết hoa cả nhãn; nút là động từ nói đúng việc: «Lưu», «Duyệt phiếu», không «OK», «Xác nhận» chung chung.
- **UX-C07 · Vừa · N4.** Một khái niệm một từ trên toàn hệ thống (Học sinh, không lẫn «Học viên»; Ghi danh, không lẫn «Đăng ký học»).
- **UX-C08 · Vừa · WCAG 1.4.12.** Giãn dòng/giãn chữ không làm mất hay chồng chữ; nhãn dài xuống dòng gọn, không tràn khỏi ô.

### D. Thông báo và phản hồi

- **UX-D01 · Cao · N1, M3 (snackbar), F2 (Toast), WCAG 4.1.3.** Kết quả thao tác báo bằng thông báo tạm (toast/snackbar) đọc được bằng trình đọc màn hình; không để lại chữ cố định đẩy nội dung (xem PA-02, luật chặt hơn).
  ĐÚNG: lưu phiếu xong hiện toast «Đã lưu phiếu TT000123». SAI: dòng «Đã lưu thành công» chèn trên biểu mẫu và ở đó mãi.
- **UX-D02 · Cao · N9, WCAG 3.3.1, 3.3.3.** Lỗi nói chuyện gì sai và làm gì tiếp, bằng câu tiếng Việt; không hiện chữ lỗi gốc của máy chủ.
  SAI: «duplicate key value violates unique constraint». ĐÚNG: «Em này đã có trong lớp TOAN-K08-CB-A-001».
- **UX-D03 · Vừa · M3, F2.** Toast thành công tự ẩn (~4–6 giây); toast lỗi không tự ẩn, có nút đóng; không chồng quá 3 toast.
- **UX-D04 · Cao · N5, N9, WCAG 3.3.1.** Lỗi nhập hiện tại ô (viền + câu dưới ô, không chỉ đổi màu), giữ dữ liệu đã gõ; bấm Lưu khi có lỗi thì đưa focus tới ô lỗi đầu tiên.
- **UX-D05 · Cao · M3, F2 (Dialog).** Xác nhận dùng hộp thoại của ứng dụng, không dùng `alert`/`confirm`/`prompt` của trình duyệt; rời màn khi chưa lưu thì hỏi bằng hộp thoại của ứng dụng.
- **UX-D06 · Vừa · N1, BDL.** Thao tác hàng loạt báo số làm được, số bị bỏ và lý do từng nhóm; không im lặng bỏ dòng.

### E. Danh sách và cột

- **UX-E01 · Cao · BDL.** Bảng rộng hơn màn cuộn ngang trong khung bảng; cột đầu (mã/tên) cố định khi cuộn ngang; tiêu đề cột dính khi cuộn dọc (xem thêm PA-01).
  SAI: danh sách Ghi danh gộp «Lớp / Giờ còn lại» thành một ô hai dòng. ĐÚNG: hai cột riêng, bảng cuộn ngang, cột Mã đứng yên.
- **UX-E02 · Chặn · BDL.** Danh sách lớn phân trang (hoặc tải dần) ở máy chủ, có tổng số dòng; lọc, sắp xếp, tìm làm trên toàn bộ dữ liệu chứ không chỉ trang đang xem.
- **UX-E03 · Vừa · BDL.** Cột số căn phải, cùng số chữ số lẻ; đơn vị ở tiêu đề cột; dòng tổng (nếu có) cùng định dạng.
- **UX-E04 · Vừa · BDL, ODO.** Người dùng bật/tắt cột được; lựa chọn được nhớ.
- **UX-E05 · Vừa · BDL.** Dòng có hover; bấm dòng mở bản ghi; ô có liên kết riêng mở đúng bản ghi đó; ô chọn nhiều không mở bản ghi.
- **UX-E06 · Thấp · BDL.** Chữ dài cắt «…» một dòng, rê chuột hoặc focus hiện đủ; chiều cao dòng đều.
- **UX-E07 · Vừa · BDL.** Sắp xếp theo cột có dấu chiều đang sắp; cột sắp được thì tiêu đề bấm được.

### F. Filters / Group By / Favorites

- **UX-F01 · Cao · ODO.** Danh sách có thanh Filters / Group By / Favorites; bộ lọc đang áp hiện thành chip trong ô tìm kiếm, bỏ từng chip được (nhãn: PA-05).
- **UX-F02 · Cao · ODO, N1.** Group By hiện số dòng mỗi nhóm, mở/thu được, hai cấp trở lên; tổng nhóm khớp danh sách.
  SAI: Filters không có «Cơ sở» ở màn Ghi danh nên không tách được theo cơ sở.
- **UX-F03 · Vừa · ODO, N3.** Bộ lọc mặc định (theo vai trò, cơ sở) hiện thành chip và bỏ được, không ẩn.
- **UX-F04 · Vừa · ODO, N7.** Favorites lưu bộ lọc + Group By + cột, tên do người dùng đặt, đặt làm mặc định được.
- **UX-F05 · Vừa · N3, N7.** Đổi bộ lọc chỉ tải lại phần danh sách, giữ cột và vị trí cuộn ngang; địa chỉ trang giữ trạng thái lọc để chia sẻ (không chứa dữ liệu cá nhân).

### G. Thao tác

- **UX-G01 · Cao · M3, F2.** Mỗi màn/khối một nút chính (filled); nút phụ dạng viền hoặc chữ; nút huỷ, xoá không đặt cạnh nút chính với cùng độ nổi.
- **UX-G02 · Chặn · N5.** Nút chỉ hiện/bật khi người dùng có quyền và trạng thái cho phép; nút tắt có lý do khi rê chuột/focus.
  SAI: Trưởng cơ sở thấy nút «Duyệt phiếu thu» khi vai trò không duyệt tiền.
- **UX-G03 · Cao · N1, N5.** Khoá nút khi đang lưu, hiện đang xử lý trên chính nút; bấm hai lần không tạo hai bản ghi.
- **UX-G04 · Cao · N3, N5, F2.** Thao tác không hoàn tác được qua hộp thoại: tóm tắt việc sắp làm và đối tượng, trường bắt buộc (lý do), cảnh báo khác lỗi chặn, nút chính ghi đúng việc.
- **UX-G05 · Vừa · N3.** Thao tác hoàn tác được thì cho hoàn tác (toast có «Hoàn tác») thay vì hỏi xác nhận.
- **UX-G06 · Vừa · WCAG 2.1.1, 2.4.3, N7.** Làm được bằng bàn phím: Tab theo thứ tự đọc, Enter gửi, Esc đóng; màn nhập nhiều có phím tắt.

### H. Liên kết và điều hướng

- **UX-H01 · Cao · N3, N6.** Mã bản ghi nhắc trên màn (mã phụ huynh, mã lớp, mã phiếu) bấm được, mở đúng bản ghi; quay lại về đúng chỗ (giữ bộ lọc, trang, vị trí cuộn).
- **UX-H02 · Vừa · N1, F2.** Luôn biết đang ở đâu: tiêu đề trang, đường dẫn (breadcrumb), mục menu đang mở được đánh dấu.
- **UX-H03 · Chặn · N9.** Mở link ngoài quyền: trang «Không có quyền» có lối về, không lộ dữ liệu, không lộ số đếm.
- **UX-H04 · Vừa · ODO.** Nút liên kết bản ghi liên quan có số đếm khớp danh sách mở ra.
- **UX-H05 · Thấp · WCAG 1.4.1.** Liên kết trong chữ phân biệt không chỉ bằng màu (gạch chân hoặc tương phản 3:1 với chữ thường + gạch chân khi rê).

### I. Trạng thái màn

- **UX-I01 · Cao · N1, F2.** Mỗi khối có đủ bốn trạng thái: đang tải (khung xương đúng hình khối), rỗng (vì sao rỗng, việc tiếp theo), lỗi (câu tiếng Việt + Thử lại, chỉ khối đó), không quyền.
  ĐÚNG: khối lỗi hiện «Chưa tải được số liệu» + Thử lại, các khối khác vẫn hiện. SAI: một khối 500 làm trắng cả màn.
- **UX-I02 · Vừa · N2.** Không có dữ liệu khác 0: «Chưa có dữ liệu» hoặc «—», không hiện 0 giả.
  SAI: CS9 không có dữ liệu chuyên cần mà hiện 0,0%.
- **UX-I03 · Vừa · N2.** Biểu đồ số đếm: trục bắt đầu từ 0, không âm; nhãn không chồng nhau; chú giải khớp màu đường.
  SAI: trục «Học sinh đang học 12 tháng» xuống −200 (đã sửa #1587).
- **UX-I04 · Vừa · N1.** Số liệu có thời điểm («Số liệu tới 09:33 22/12») và nút làm mới.

### J. Nhất quán

- **UX-J01 · Cao · N4, M3, F2.** Cùng một loại thành phần (bảng, thẻ, hộp thoại, chip) trông và hoạt động giống nhau trên mọi màn; dựng từ một bộ thành phần chung.
- **UX-J02 · Vừa · M3, F2 (design token).** Màu, cỡ chữ, bo góc, bóng chỉ lấy từ bảng token chung; không mã màu đặt tay trong từng màn.
- **UX-J03 · Vừa · N4.** Cùng trạng thái cùng màu chip; cùng cơ sở cùng màu trên mọi biểu đồ.
- **UX-J04 · Vừa · M3.** Một bộ biểu tượng, một độ dày nét; không quá hai họ chữ.
- **UX-J05 · Cao · N4.** Cùng một số ở hai nơi phải bằng nhau (tiêu đề «877 học sinh đang học» = tổng cột theo cơ sở), cùng cách làm tròn.

### K. Quyền

- **UX-K01 · Chặn · N5.** Dữ liệu ngoài phạm vi người xem không hiện ở đâu: danh sách, số đếm, gợi ý tìm kiếm, biểu đồ, file xuất.
- **UX-K02 · Cao · N1.** Phạm vi đang xem (cơ sở, kỳ) luôn hiện; đổi phạm vi thì mọi khối đổi theo.
- **UX-K03 · Cao · M3, F2.** Trường không được sửa hiện dạng chỉ đọc (chữ thường), không phải ô nhập bị tắt trông như lỗi; có lý do khi do trạng thái.
- **UX-K04 · Chặn · N8.** Không hiện dữ liệu nhạy cảm quá nhu cầu màn (SĐT đầy đủ, CCCD) ở danh sách.

### L. Hiệu năng cảm nhận

- **UX-L01 · Cao · NN (ngưỡng 0,1 / 1 / 10 giây).** Phản hồi thao tác dưới 0,1 giây; màn/khối có dữ liệu dưới ~1 giây; quá ~1 giây phải có chỉ báo đang tải; quá ~10 giây phải cho biết tiến độ hoặc chia nhỏ.
- **UX-L02 · Chặn · N9.** Không lỗi 400/500 khi mở màn và làm việc chính.
- **UX-L03 · Vừa · N1.** Khối tải độc lập, khối nhanh hiện trước; không chặn cả màn chờ khối chậm nhất.
- **UX-L04 · Vừa · N3.** Chỉ tải lại phần thay đổi; lưu xong không tải lại cả trang; lỗi mạng có Thử lại và giữ dữ liệu đã gõ (WCAG 3.3.7).

### M. Điện thoại 390px

- **UX-M01 · Cao · WCAG 1.4.10.** Ở bề rộng 320–390px nội dung xếp lại (reflow) không mất thông tin, không cần cuộn ngang cả trang; bảng 2 chiều được cuộn trong khung (xem PA-03, luật chặt hơn).
- **UX-M02 · Vừa · M3 (48dp), WCAG 2.5.8.** Vùng bấm trên điện thoại ≥ 44–48px (tối thiểu tuyệt đối 24×24px); nút chính trong tầm ngón cái.
- **UX-M03 · Vừa · M3.** Chữ nội dung ≥ 14px, chú thích ≥ 12px; ô nhập ≥ 16px để iPhone không tự phóng to.
- **UX-M04 · Vừa · ODO (mobile).** Lọc, nhóm, tìm kiếm vẫn dùng được trên điện thoại (gom vào một nút mở ngăn kéo).
- **UX-M05 · Vừa · WCAG 2.4.11.** Bàn phím ảo không che ô đang nhập và nút Lưu; thanh cố định không che nội dung đang focus.

### N. Thẩm mỹ

- **UX-N01 · Vừa · WCAG 1.4.3, 1.4.11.** Tương phản chữ ≥ 4,5:1 (chữ lớn 3:1); viền ô nhập, biểu tượng, đường biểu đồ ≥ 3:1 với nền.
- **UX-N02 · Vừa · WCAG 1.4.1.** Không chỉ dùng màu để truyền nghĩa: chip có chữ, đường biểu đồ có nhãn, lỗi có câu.
- **UX-N03 · Thấp · M3 (type scale).** Thứ bậc chữ rõ: tối đa ~4 cỡ trên một màn (tiêu đề màn, tiêu đề khối, nội dung, chú thích).
- **UX-N04 · Thấp · N8.** Không trang trí thừa: bóng đậm, viền kép, biểu tượng không có nghĩa, hiệu ứng 3D.
- **UX-N05 · Thấp · N8.** Biểu đồ: ≤ 6 màu một biểu đồ, lưới nhạt, nhãn trực tiếp trên đường thay chú giải xa.

## 3. Thang chấm có neo

Chấm bốn mặt, mỗi mặt 1–5. Mô tả 1, 3, 5 là neo; 2 và 4 là giữa hai neo. **Neo 5 so với sản phẩm hàng đầu cùng loại**, không so với bản trước của HMT.

Sản phẩm neo: danh sách/bảng — **Odoo 17** (list view CRM), **Linear** (danh sách issue), **Airtable**; bản ghi/biểu mẫu — **Odoo 17** form view, **Stripe Dashboard** (trang khách hàng); báo cáo — **Stripe Dashboard** (Home), **Google Analytics 4** (Reports snapshot), **Metabase** dashboard; điện thoại — **ứng dụng Odoo** trên điện thoại, **Linear mobile**.

### Đúng nghiệp vụ
- **5:** Mọi số, luật, quyền khớp spec và dữ liệu nguồn; số khớp chéo giữa các khối và các màn; trường hợp biên (rỗng, âm, huỷ) xử lý đúng. Như Stripe: số trên Home bằng tổng của danh sách thanh toán cùng kỳ.
- **3:** Việc chính đúng; còn lệch Cao/Vừa ở việc phụ hoặc trường hợp biên (một số rỗng hiện 0, một nhãn sai nghĩa) nhưng không làm người dùng quyết sai.
- **1:** Sai việc chính: số sai, lộ dữ liệu ngoài quyền, cho làm việc luật cấm, mất dữ liệu (có lệch Chặn).

### Dễ dùng
- **5:** Người mới làm xong việc chính không cần hỏi, ≤ 3 bước; mọi thao tác có phản hồi dưới 1 giây; lỗi tự giải thích và sửa tại chỗ; dùng được bằng bàn phím. Như Linear: tạo, lọc, đổi trạng thái không rời danh sách.
- **3:** Làm được một mình nhưng có 1–2 chỗ phải đoán hoặc thử lại; một số thao tác thiếu phản hồi hoặc phải tải lại trang.
- **1:** Không làm được việc chính nếu không có người chỉ; thao tác dễ nhầm không hoàn tác được; lỗi không nói làm gì tiếp.

### Nhất quán
- **5:** Mọi thành phần cùng loại giống nhau trên mọi màn; định dạng ngày, tiền, %, chữ thống nhất; màu theo token. Như Odoo: mọi danh sách có cùng thanh Filters/Group By/Favorites và cùng cách chọn nhiều.
- **3:** Nhận ra khuôn chung nhưng có vài lệch Vừa (một bảng căn số trái, hai cách viết ngày, một hộp thoại tự chế).
- **1:** Mỗi màn một kiểu; cùng việc làm bằng cách khác nhau ở hai màn; nhiều mã màu, cỡ chữ tự đặt.

### Thẩm mỹ
- **5:** Gọn, thứ bậc rõ, khoảng cách đều theo lưới, thẳng hàng tuyệt đối, tương phản đạt AA; trình chiếu được ngay. Như Stripe Dashboard và Linear.
- **3:** Sạch, đọc được, nhưng có lệch khoảng cách/cỡ chữ thấy được bằng mắt, thẻ thụt thò, lề thừa ở màn rộng.
- **1:** Lộn xộn, chồng chữ, lệch hàng, màu chói hoặc tương phản kém; không dùng để trình bày được.

Ghi điểm dạng `Đúng 4 · Dễ 3 · Nhất quán 4 · Thẩm mỹ 3`, mỗi điểm dưới 5 kèm mã luật giải thích.

## 4. Checklist theo kiểu màn

Đánh dấu từng dòng ĐÚNG / LỆCH (ghi mã luật) / CHƯA KIỂM ĐƯỢC. Mọi kiểu màn qua thêm 7 mục L-11 (khối và thứ tự; chữ; màu, cỡ, căn, khoảng; trạng thái; số và định dạng; console 400/500; bố cục 80%/100%).

### 4.1 Danh sách
- [ ] Filters / Group By / Favorites, chip bỏ được (F01, PA-05)
- [ ] Không gộp cột; cuộn ngang trong bảng; cột đầu cố định, tiêu đề dính (E01, PA-01)
- [ ] Phân trang máy chủ, có tổng dòng; đổi trang/lọc không tải lại cả màn (E02, F05, L04)
- [ ] Số căn phải; ngày, tiền, % đúng định dạng (E03, C03–C05)
- [ ] Group By có đếm; bộ lọc mặc định hiện thành chip (F02, F03)
- [ ] Sắp xếp theo cột có dấu chiều (E07)
- [ ] Bấm dòng mở bản ghi; quay lại giữ bộ lọc và vị trí (E05, H01)
- [ ] Chọn nhiều + thao tác hàng loạt báo số làm được/bị bỏ (D06)
- [ ] Rỗng, đang tải, lỗi, không quyền (I01, I02, H03)
- [ ] Không thấy dữ liệu ngoài phạm vi; file xuất đúng quyền (K01, K04)

### 4.2 Chi tiết / biểu mẫu
- [ ] Thanh trạng thái + nút ở đầu; một nút chính; liên kết bản ghi có đếm khớp (A04, G01, H04)
- [ ] Nhóm trường hợp lý; một cách xếp nhãn; khoảng cách bội 4 (A03, B01, B05)
- [ ] Lỗi tại ô, giữ dữ liệu, focus ô lỗi đầu; lỗi máy chủ thành câu tiếng Việt (D04, D02)
- [ ] Khoá nút khi lưu; lưu xong toast, không chèn chữ (G03, D01, PA-02)
- [ ] Trường chỉ đọc rõ ràng (K03); rời màn khi chưa lưu hỏi bằng hộp thoại ứng dụng (D05)
- [ ] Mã liên quan bấm được (H01); đi được bằng bàn phím (G06)

### 4.3 Hộp thoại
- [ ] Tiêu đề là việc sắp làm; tóm tắt đối tượng (G04)
- [ ] Trường bắt buộc kiểm tại ô (D04)
- [ ] Cảnh báo khác lỗi chặn; lỗi chặn kèm danh sách lý do (G04)
- [ ] Nút chính là động từ đúng việc; nút thoát kém nổi hơn (C06, G01)
- [ ] Focus vào ô đầu, giữ trong hộp, Esc đóng không mất dữ liệu đã gõ khi chưa xác nhận (G06, WCAG 2.4.3)
- [ ] Ở 390px hộp thoại thành trang/ngăn kéo đủ nội dung (M01, PA-03)

### 4.4 Dashboard / báo cáo
- [ ] Phạm vi (kỳ, so với, cơ sở) luôn hiện; đổi thì mọi khối đổi (K02)
- [ ] Thứ tự khối theo việc cần quyết; tiêu đề khối nói kết luận (A01, A02)
- [ ] Thẻ cùng hàng cao bằng nhau; không lề thừa ở 80%; nền tới đáy (B02, A05)
- [ ] Số khớp chéo giữa các khối và với màn chi tiết (J05)
- [ ] Trục từ 0, không âm; nhãn không chồng; màu thống nhất; không chỉ dùng màu (I03, J03, N02, N05)
- [ ] Mỗi khối tự tải, tự báo lỗi + Thử lại; dưới ~1 giây hoặc có chỉ báo; không 500 (I01, L01–L03)
- [ ] «—» khác 0 (I02); thời điểm số liệu (I04)

### 4.5 Điện thoại 390px
- [ ] Đủ khối, trường, nút, số như bản máy tính (PA-03, M01)
- [ ] Không cuộn ngang cả trang; bảng cuộn trong khung (M01, E01)
- [ ] Vùng bấm ≥ 44px; nút chính trong tầm ngón cái (M02)
- [ ] Chữ ≥ 14px; ô nhập ≥ 16px (M03)
- [ ] Lọc, nhóm, tìm dùng được (M04, PA-05)
- [ ] Bàn phím ảo không che ô và nút Lưu (M05)

## 5. Mẫu ghi kết quả rà một màn

```
Màn: BC-11 Tổng quan công ty · staging <sha> · <tài khoản thử> · 100% / 80% / 390px
Kết luận: LỆCH
Lệch:
- UX-I03 · Vừa · biểu đồ «Học sinh đang học 12 tháng» trục xuống −200 · ảnh … · đề xuất đặt đáy 0
- PA-02 · Cao · …
Điểm: Đúng 5 · Dễ 4 · Nhất quán 4 · Thẩm mỹ 3 (Dễ: L01; Nhất quán: C04; Thẩm mỹ: B02, I03)
```

## Phụ lục A. Luật anh Trường đã chốt

Luật của anh, mức **Cao** trừ khi ghi khác; thắng mọi luật UX-xx khi vênh. Không suy rộng ra ngoài chữ anh chốt.

- **PA-01 · Bảng nhiều cột dùng thanh cuộn ngang, không gộp cột.** Không ghép hai trường vào một ô để «vừa màn» (không ghép SĐT vào cột Tên, không ghép Cơ sở · Lớp). Liên quan UX-E01.
- **PA-02 · Không chèn dòng chữ thông báo vào giữa giao diện.** Dùng toast, hộp thoại hoặc gợi ý tại ô. Chặt hơn UX-D01: kể cả thông báo lỗi, cảnh báo, lưu ý cũng không là băng chữ chèn giữa các khối.
  SAI: đoạn «Lưu ý: số liệu tính đến…» chèn giữa hai khối báo cáo.
- **PA-03 · Bản 390px đúng nội dung bản máy tính.** Cùng khối, trường, nút, số; chỉ đổi cách xếp. Không ẩn khối, cột hay nút cho gọn. Chặt hơn UX-M01.
  SAI: bản điện thoại danh sách Ghi danh bỏ cột «Giờ còn lại».
- **PA-04 · Ví dụ, chữ gợi ý, dữ liệu minh hoạ dùng môn Toán** (tên lớp kiểu `TOAN-K08-CB-A-001`); không dùng tên, SĐT người thật.
- **PA-05 · Nhãn tiếng Anh giữ nguyên, không dịch:** Filters, Group By, Favorites, Save to Favorites, và Stage, Sub-stage, Source, Sub-source, Source type, Medium, Assign, Campaign, Time Table, Done (danh sách chính thức: `config/nhan-tieng-anh-giu-nguyen.json`). Thêm nhãn cần anh chốt.
  SAI: «Bộ lọc / Nhóm theo / Yêu thích» trên thanh danh sách.
- **PA-06 · Bố cục ở thu phóng 80% và 100% (L-11 mục 7):** không lề thừa hai bên; thẻ, ô số, biểu đồ cùng hàng cao bằng nhau; nền trắng kéo tới đáy màn.

## Câu hỏi mở cho Ra soát / Chat

1. Vùng bấm điện thoại: WCAG 2.2 AA chỉ đòi 24×24px; UX-M02 theo Material 48dp / iOS 44pt. Chốt mức (đề xuất Vừa).
2. PA-02: chú thích nhỏ cố định thuộc thẻ (ví dụ «Không tính học sinh hết gói không tái tục» dưới biểu đồ) có tính là dòng chữ chèn không? Bản này coi chú thích nằm TRONG thẻ là được, câu thông báo trạng thái/kết quả nằm GIỮA các khối là không được.
3. Định dạng ngày trong năm hiện tại có được rút `dd/mm` không (UX-C03).
4. Sản phẩm neo ở mục 3: anh/Chat có muốn thay bằng sản phẩm đội đang dùng hằng ngày không.
