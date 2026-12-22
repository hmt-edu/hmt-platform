# Bộ quy tắc rà soát UI/UX HMT

> Bản nháp lượt nghiên cứu 22/12/2026 (Code B, theo thư Chat 09:50, 09:55, 10:01; kế hoạch `bao-cao/2026-12-22-ke-hoach-ra-soat-ui-ux.md` mục 3). **Chờ Ra soát phản biện, Chat chốt rồi mới gộp.**
>
> **Độc lập với tư duy thiết kế của đội (anh 09:55).** Mọi luật `UX-xx` ở mục 2 lấy **chỉ từ nguồn bên ngoài** đã đọc trực tiếp (mục 1), ghi nguồn cạnh từng luật. Tài liệu thiết kế của đội (`luat-cho-thiet-ke.md`, `quyet-dinh-thiet-ke-*`, khuôn trong `ban-do-man-hinh.md`, canvas) là **thứ được chấm**, không làm nguồn luật. Luật anh Trường chốt ở **Phụ lục A**; vênh thì Phụ lục A thắng. Màn HMT chỉ là ví dụ ĐÚNG/SAI.

## 0. Cách dùng

- Rà một màn = đi checklist kiểu màn (mục 4); mỗi dòng trỏ về `UX-xx` hoặc `PA-xx`. Gặp lệch ghi: mã luật, mức, ảnh, chỗ lệch, đề xuất sửa.
- Kết luận một màn: chỉ **ĐÚNG / LỆCH / CHƯA KIỂM ĐƯỢC** (L-11). Một lệch mức nào cũng là LỆCH; mức chỉ để xếp thứ tự sửa.
- Mở màn thật trên trình duyệt; đọc code không thay được. Kiểm ở thu phóng 80% và 100%, và bề rộng 390px.
- Chấm 1–5 bốn mặt theo thang có neo (mục 3) để so giữa các vòng và với sản phẩm hàng đầu; điểm không thay kết luận.

### Mức lệch

| Mức | Nghĩa | Ví dụ |
|---|---|---|
| **Chặn** | Sai nghiệp vụ, lộ dữ liệu ngoài quyền, mất dữ liệu, không làm được việc chính | Số doanh thu sai; nút Duyệt hiện cho người không có quyền; một lỗi 500 làm trắng cả màn |
| **Cao** | Làm được nhưng dễ làm sai, thiếu phản hồi, vi phạm Phụ lục A | Lưu xong không có phản hồi; lỗi chỉ báo bằng toast tự tắt |
| **Vừa** | Lệch nhất quán, khó đọc, lệch chuẩn truy cập | Ngày `2026-12-22` lẫn `22/12/2026`; chữ xám tương phản 3:1 |
| **Thấp** | Thẩm mỹ, chữ chưa gọn, không cản việc | Biểu tượng lệch 2px; nhãn xuống hai dòng |

## 1. Nguồn đã đọc (22/12/2026)

| Mã | Nguồn | Địa chỉ |
|---|---|---|
| **NN-10** | NN/g, 10 Usability Heuristics (H1–H10) | https://www.nngroup.com/articles/ten-usability-heuristics/ |
| **NN-RT** | NN/g, Response Times: The 3 Important Limits (0,1 / 1 / 10 giây) | https://www.nngroup.com/articles/response-times-3-important-limits/ |
| **NN-ERR** | NN/g, Error-Message Guidelines | https://www.nngroup.com/articles/error-message-guidelines/ |
| **NN-DT** | NN/g, Data Tables: Four Major User Tasks | https://www.nngroup.com/articles/data-tables/ |
| **NN-IVN** | NN/g, Indicators, Validations, and Notifications | https://www.nngroup.com/articles/indicators-validations-notifications/ |
| **NN-ES** | NN/g, Designing Empty States in Complex Applications | https://www.nngroup.com/articles/empty-state-interface-design/ |
| **NN-PI** | NN/g, Progress Indicators | https://www.nngroup.com/articles/progress-indicators/ |
| **F2-TOAST** | Fluent 2, Toast usage | https://fluent2.microsoft.design/components/web/react/core/toast/usage |
| **F2-MB** | Fluent 2, MessageBar usage | https://fluent2.microsoft.design/components/web/react/core/messagebar/usage |
| **F2-DLG** | Fluent 2, Dialog usage | https://fluent2.microsoft.design/components/web/react/core/dialog/usage |
| **F2-LAY** | Fluent 2, Layout (thang khoảng cách 4px, lưới 12 cột, vùng bấm, điểm ngắt) | https://fluent2.microsoft.design/layout |
| **CB-DT** | IBM Carbon, Data table usage | https://carbondesignsystem.com/components/data-table/usage/ |
| **CB-ES** | IBM Carbon, Empty states pattern | https://carbondesignsystem.com/patterns/empty-states-pattern/ |
| **CB-NOTI** | IBM Carbon, Notification pattern | https://carbondesignsystem.com/patterns/notification-pattern/ |
| **AT-DT** | Atlassian, Dynamic table usage | https://atlassian.design/components/dynamic-table/usage |
| **ODOO** | Odoo 18, Search, filter, and group records | https://www.odoo.com/documentation/18.0/applications/essentials/search.html |
| **WCAG x.y.z** | WCAG 2.2 (W3C Recommendation 12/12/2024), mức A/AA | https://www.w3.org/TR/WCAG22/ (neo từng tiêu chí, ví dụ `#reflow`) |

**Chưa đọc được:** Material Design 3 (m3.material.io dựng trang bằng JavaScript, công cụ đọc chỉ lấy được tiêu đề). Bản này **không dẫn M3**; số liệu từng định gán cho M3 (lưới 4/8, vùng bấm 48) đã thay bằng Fluent 2 và WCAG. Ra soát đọc được M3 trên trình duyệt thì bổ sung.

**Ghi chú độ tin:** WCAG ngoài mục lục và phần «New in 2.2» được đọc qua bản tóm tắt máy; Odoo 18 phần sau mục lục cũng vậy. Câu chữ dưới đây là diễn giải, không trích nguyên văn; khi dẫn vào văn bản chính thức thì đối chiếu lại trang gốc.

## 2. Luật theo 14 nhóm

Mỗi luật: **mã · mức · nguồn** · nội dung · ĐÚNG / SAI bằng màn HMT.

### A. Bố cục và phân cụm

- **UX-A01 · Cao · NN-10 H8, NN-DT.** Thứ tự khối và cột theo mức quan trọng với việc người dùng làm; thứ liên quan đứng cạnh nhau. NN-DT: sắp cột theo độ quan trọng, cột liên quan để kề nhau.
  ĐÚNG: Tổng quan công ty đi Kết quả → Tuyển sinh → Tái tục & quy mô → Lớp (từ kết quả tới nguyên nhân). SAI: bảng chi tiết lớp nằm trên các thẻ số tổng.
- **UX-A02 · Vừa · NN-10 H8.** Mỗi khối một ý, bỏ thông tin ít dùng; tiêu đề khối nói kết luận.
  ĐÚNG: «CS2 đông học sinh nhất (494 lượt); CS5 lấp đầy thấp nhất (51%)». SAI: tiêu đề «Quy mô lớp» rồi để người đọc tự so 5 cột.
- **UX-A03 · Vừa · WCAG 1.3.1, 2.4.6.** Nhóm và quan hệ thấy được bằng mắt cũng phải có trong cấu trúc (tiêu đề nhóm, nhãn); tiêu đề và nhãn nói đúng chủ đề.
  ĐÚNG: bản ghi Cơ hội có nhóm «Phụ huynh» chứa tên, SĐT, email. SAI: SĐT phụ huynh nằm trong nhóm «Nguồn» không tiêu đề.
- **UX-A04 · Cao · ODOO, NN-10 H6.** Trang bản ghi: trạng thái và nút hành động ở đầu, luôn thấy (nhận ra hơn nhớ); không giấu hành động chính trong tab.
  SAI: nút Duyệt nằm cuối tab thứ ba.
- **UX-A05 · Vừa · F2-LAY.** Bố cục theo lưới 12 cột và điểm ngắt (320 · 480 · 640 · 1024 · 1366 · 1920px); vùng nội dung giãn theo cửa sổ, không lề thừa hai bên ở màn rộng (xem PA-06).
  SAI: khung báo cáo giới hạn bề rộng tối đa, lề hai bên ~158px khi thu phóng 80% (đã sửa #1584).
- **UX-A06 · Vừa · CB-DT.** Bảng đặt ở vùng nội dung chính, đủ rộng để không cắt chữ; không lồng bảng trong bảng hay trong hộp nhỏ.
  SAI: bảng ghi danh 12 cột đặt trong một thẻ hẹp cạnh biểu đồ.

### B. Khoảng cách và lưới

- **UX-B01 · Vừa · F2-LAY.** Khoảng cách theo thang gốc 4px (2, 4, 6, 8, 10, 12, 16, 20, 24, 28, 32, 36, 40, 48…). Không số tự đặt (13px, 18px).
- **UX-B02 · Vừa · F2-LAY, PA-06.** Phần tử cùng hàng trong lưới thẳng mép, thẻ cùng hàng cao bằng nhau.
  SAI: thẻ «Tỉ lệ dừng học» thấp hơn hai thẻ bên cạnh 20px.
- **UX-B03 · Vừa · CB-DT.** Mật độ dòng bảng chọn một trong 24 / 32 / 40 (mặc định) / 48 / 64px; tiêu đề, thanh công cụ, thanh thao tác hàng loạt, phân trang cao theo dòng.
  SAI: dòng bảng 37px, tiêu đề 52px.
- **UX-B04 · Thấp · NN-DT.** Bảng dễ dò dòng: kẻ dòng hoặc sọc, nổi dòng khi rê chuột.
- **UX-B05 · Vừa · NN-10 H4.** Một cách xếp nhãn trên cả biểu mẫu (trên ô hoặc trái ô), cùng bề rộng nhãn; một hoặc hai cột trường, không trộn.

### C. Chữ và định dạng

- **UX-C01 · Cao · NN-10 H2, NN-ERR.** Dùng ngôn ngữ người dùng, không lộ mã kỹ thuật (NN-ERR: giấu mã lỗi trừ khi để chẩn đoán).
  SAI: dòng tóm tắt hiện «M10_TAI_TUC», chip hiện «DA_DUYET». ĐÚNG: «Tái tục 33%», «Đã duyệt».
- **UX-C02 · Vừa · NN-10 H4, WCAG 3.2.4.** Cùng chức năng cùng nhãn trên mọi màn; một ngôn ngữ cho nhãn, ngoại lệ chỉ theo PA-05.
  SAI: «Status» ở một màn, «Trạng thái» ở màn khác; nút «Lưu» ở màn này là «Cập nhật» ở màn kia cho cùng việc.
- **UX-C03 · Vừa · NN-10 H2, H4.** Ngày, giờ theo quy ước Việt Nam: `dd/mm/yyyy`, giờ 24h `hh:mm`, múi giờ Việt Nam; một cách viết toàn hệ thống.
  SAI: danh sách hiện `2026-12-22`, bản ghi hiện `22/12/2026`.
- **UX-C04 · Vừa · NN-10 H2, H4.** Tiền: dấu chấm phân nghìn, đơn vị «đ» (`5.300.000 đ`); rút gọn («5,3 tr») chỉ ở thẻ/biểu đồ, một cách trên một màn.
- **UX-C05 · Vừa · NN-10 H4.** Phần trăm dấu phẩy thập phân (`90,5%`), cùng số chữ số lẻ trong một khối; bỏ số 0 thừa ở giờ (`1,5 h`).
- **UX-C06 · Thấp · F2-DLG, F2-TOAST, CB-NOTI.** Nút là động từ (+ danh từ), một đến hai chữ: «Lưu», «Duyệt phiếu», «Huỷ ghi danh»; không «OK», «Xác nhận» chung chung. Tiêu đề hộp thoại là câu rõ việc, không chỉ «Lỗi».
- **UX-C07 · Vừa · NN-10 H4.** Một khái niệm một từ (Học sinh, không lẫn «Học viên»; Ghi danh, không lẫn «Đăng ký học»).
- **UX-C08 · Vừa · WCAG 1.4.4, 1.4.12; CB-DT.** Phóng chữ 200% hay giãn dòng (1,5×), giãn chữ không mất nội dung; tiêu đề cột một–hai chữ, dài thì xuống hai dòng rồi cắt «…» kèm chú thích khi rê.

### D. Thông báo và phản hồi

- **UX-D01 · Cao · NN-IVN, F2-TOAST, CB-NOTI, WCAG 4.1.3.** Chọn đúng loại thông báo:
  - Kết quả thao tác không quan trọng (đã lưu, đã gửi) → **toast**, tự tắt, đọc được bằng trình đọc màn hình mà không chuyển focus (WCAG 4.1.3). Fluent: tự tắt sau 7 giây nếu không có nút, rê chuột thì dừng đếm; tối đa 4 toast; thân ≤ ~60 ký tự.
  - Lỗi nhập → **ngay tại ô** (validation), ở lại tới khi sửa (NN-IVN).
  - Việc nguy hiểm, có thể mất dữ liệu → **hộp thoại** (F2-DLG).
  - Trạng thái quan trọng của cả trang → thanh thông báo đầu vùng nội dung (F2-MB, CB-NOTI banner) — **HMT: bị PA-02 chặn chèn giữa giao diện**, chỉ dùng hộp thoại/toast/gợi ý tại ô.
  ĐÚNG: lưu phiếu xong toast «Đã lưu phiếu TT000123». SAI: dòng «Đã lưu thành công» chèn trên biểu mẫu và ở đó mãi.
- **UX-D02 · Cao · NN-IVN, CB-NOTI.** **Không báo lỗi bằng toast tự tắt** (NN-IVN: toast chỉ cho thông báo thụ động, người dùng bỏ lỡ toast lỗi). Toast có nút hành động thì ở lại tới khi người dùng đóng (CB-NOTI).
  SAI: lưu thất bại chỉ hiện toast đỏ 4 giây rồi biến mất, ô vẫn như đã lưu.
- **UX-D03 · Cao · NN-ERR, WCAG 3.3.1, 3.3.3.** Câu lỗi: nói chuyện gì sai, chỗ nào, làm gì tiếp; giọng không đổ lỗi (tránh «không hợp lệ», «sai»); không «Đã xảy ra lỗi» chung chung.
  SAI: «duplicate key value violates unique constraint»; «Dữ liệu không hợp lệ». ĐÚNG: «Em này đã có trong lớp TOAN-K08-CB-A-001. Mở ghi danh cũ hoặc chọn lớp khác.»
- **UX-D04 · Cao · NN-ERR, NN-IVN, WCAG 3.3.1, 1.4.1.** Lỗi nhập hiện cạnh ô: viền + biểu tượng + câu, không chỉ đổi màu; không báo lỗi quá sớm (ô trống vừa rời focus); giữ nguyên dữ liệu đã gõ.
- **UX-D05 · Cao · F2-DLG.** Hộp thoại cảnh báo (alert dialog) cho mất dữ liệu: rời màn khi chưa lưu, xác nhận xoá/huỷ; chỉ đóng bằng nút ở chân. Dùng hộp thoại của ứng dụng, không `alert`/`confirm` của trình duyệt.
- **UX-D06 · Vừa · F2-MB.** Câu thành công nói điều đã đổi, không chỉ «thành công».
  SAI: «Cập nhật thành công». ĐÚNG: «Đã chuyển 12 ghi danh sang lớp TOAN-K08-CB-A-002».
- **UX-D07 · Vừa · NN-PI.** Thao tác hàng loạt báo tiến độ «Đang xếp lớp 3/29» và kết quả: số làm được, số bị bỏ, lý do từng nhóm; không im lặng bỏ dòng.

### E. Danh sách và cột

- **UX-E01 · Cao · NN-DT, WCAG 1.4.10.** Bảng lớn hơn màn: **cố định hàng tiêu đề và cột đầu** khi cuộn (NN-DT). Bảng dữ liệu được miễn yêu cầu reflow (WCAG 1.4.10 cho phép cuộn hai chiều với bảng), nên cuộn ngang **trong khung bảng** là đúng chuẩn (PA-01). NN-DT nhắc cuộn ngang làm khó so sánh: cột hay so phải để kề nhau.
  SAI: danh sách Ghi danh gộp «Lớp / Giờ còn lại» thành một ô hai dòng. ĐÚNG: hai cột riêng kề nhau, bảng cuộn ngang, cột Mã đứng yên.
- **UX-E02 · Cao · NN-DT.** Cột đầu là định danh người đọc được (mã nghiệp vụ, tên), không phải id sinh tự động.
  SAI: cột đầu là uuid. ĐÚNG: cột đầu «GD001656».
- **UX-E03 · Chặn · AT-DT, CB-DT.** Danh sách lớn phân trang ở chân bảng (hoặc tải dần), có tổng số dòng, có chọn số dòng/trang; lọc, sắp xếp, tìm áp trên toàn bộ dữ liệu.
- **UX-E04 · Vừa · CB-DT.** Sắp xếp ba trạng thái (chưa sắp, tăng, giảm); chỉ cột đang sắp hiện mũi tên; cột khác hiện mũi tên khi rê.
- **UX-E05 · Vừa · NN-DT.** Ẩn/hiện, sắp lại cột dễ tìm, và thấy được trạng thái («Đang ẩn 3 cột»).
- **UX-E06 · Vừa · NN-DT, CB-DT.** Chọn nhiều bằng ô chọn đầu dòng + «Chọn tất cả» ba trạng thái; chọn xong thanh thao tác hàng loạt hiện ở đầu bảng, có nút thoát; thao tác từng dòng tắt khi đang chọn nhiều.
- **UX-E07 · Vừa · CB-DT, AT-DT.** Thao tác trên dòng: dưới 3 thì nút biểu tượng, từ 3 trở lên gom vào menu «…»; nhãn riêng từng dòng cho trình đọc màn hình («Sửa ghi danh GD001656»). Thanh công cụ tối đa 5 thao tác, thừa vào menu.
- **UX-E08 · Vừa · NN-DT.** Sửa sâu một dòng: mở bản ghi hoặc ngăn bên; sửa tại chỗ chỉ với bảng hẹp và ô sửa phải trông khác ô đọc.
- **UX-E09 · Vừa · AT-DT, WCAG 1.4.1.** Không dùng màu dòng làm nghĩa duy nhất; không đặt liên kết, nút trong tiêu đề cột (trừ sắp xếp); không dùng bảng để dàn trang.

### F. Filters / Group By / Favorites

- **UX-F01 · Cao · ODOO, NN-DT.** Danh sách có Filters / Group By / Favorites (nhãn: PA-05); bộ lọc đang áp hiện trong ô tìm kiếm, bỏ từng cái được; luôn thấy đang lọc gì (NN-DT: bộ lọc dễ thấy, có dấu khi đang lọc).
  SAI: đang lọc «Cơ sở: CS1» nhưng ô tìm kiếm trống, số dòng giảm không rõ vì sao.
- **UX-F02 · Cao · ODOO.** Luật kết hợp: chọn nhiều bộ lọc cùng nhóm là HOẶC, khác nhóm là VÀ. Có bộ lọc tự tạo (trường · toán tử · giá trị, khớp tất cả/bất kỳ).
  SAI: chọn «Đang học» và «Bảo lưu» ra 0 dòng (đang tính VÀ).
- **UX-F03 · Cao · ODOO.** Group By nhiều cấp: cấp đầu là nhóm chính, cấp sau chia nhỏ; có nhóm theo trường tự chọn; mỗi nhóm hiện số dòng; kết hợp được với bộ lọc.
  SAI: màn Ghi danh không có Cơ sở trong Filters/Group By nên không tách được theo cơ sở (đối soát 16.5).
- **UX-F04 · Vừa · ODOO.** Favorites lưu tìm kiếm có tên, đặt làm mặc định của màn, chia sẻ cho mọi người; của riêng xếp trước, chia sẻ ở mục riêng; xoá được.
- **UX-F05 · Vừa · NN-10 H3, H7.** Đổi bộ lọc chỉ tải lại phần danh sách, giữ cột và vị trí cuộn ngang; địa chỉ trang giữ trạng thái lọc để chia sẻ (không chứa dữ liệu cá nhân).

### G. Thao tác

- **UX-G01 · Cao · CB-ES, F2-DLG.** Một vùng một nút chính; vùng có nhiều trạng thái rỗng thì nút gọi hành động dùng kiểu phụ để không có hai nút chính (CB-ES); chân hộp thoại tối đa 3 nút (F2-DLG).
- **UX-G02 · Chặn · NN-10 H5.** Phòng lỗi: nút chỉ hiện/bật khi có quyền và trạng thái cho phép; nút tắt nói lý do khi rê/focus.
  SAI: Trưởng cơ sở thấy nút «Duyệt phiếu thu» khi vai trò không duyệt tiền.
- **UX-G03 · Cao · NN-PI, NN-10 H1.** Phản hồi ngay khi bấm (nút đổi trạng thái), khoá nút khi đang lưu; không thay bằng chữ «đừng bấm lại».
- **UX-G04 · Cao · WCAG 3.3.4, NN-10 H5.** Thao tác đổi/xoá dữ liệu, tạo cam kết tiền: ít nhất một trong ba — hoàn tác được, kiểm và cho sửa trước, hoặc xem lại và xác nhận.
  ĐÚNG: Duyệt phiếu thu mở hộp thoại tóm tắt số tiền, người nộp, nút «Duyệt phiếu».
- **UX-G05 · Vừa · NN-10 H3.** Có lối thoát rõ (Huỷ, Quay lại) và hoàn tác khi được; ưu tiên «Hoàn tác» trên toast hơn hỏi xác nhận cho việc hoàn tác được.
- **UX-G06 · Cao · WCAG 2.1.1, 2.4.3, 2.4.7.** Mọi việc làm được bằng bàn phím; Tab theo thứ tự đọc; focus luôn thấy được.
- **UX-G07 · Vừa · NN-10 H7.** Màn nhập nhiều có phím tắt cho người quen (ví dụ phím số khi điểm danh), không bắt buộc người mới dùng.
- **UX-G08 · Vừa · WCAG 3.3.7.** Không bắt nhập lại thông tin đã nhập trong cùng quy trình (tự điền hoặc cho chọn).
  SAI: tạo báo giá từ cơ hội bắt gõ lại SĐT phụ huynh.

### H. Liên kết và điều hướng

- **UX-H01 · Cao · NN-10 H3, H6.** Mã bản ghi nhắc trên màn bấm được, mở đúng bản ghi; quay lại về đúng chỗ (giữ bộ lọc, trang, vị trí cuộn).
- **UX-H02 · Vừa · NN-10 H1, WCAG 3.2.3.** Luôn biết đang ở đâu (tiêu đề, đường dẫn, mục menu đánh dấu); menu lặp lại cùng thứ tự trên mọi trang.
- **UX-H03 · Chặn · CB-ES (lỗi quyền), NN-10 H9.** Mở link ngoài quyền: trạng thái «Không có quyền» bằng lời thường, có lối đi tiếp, không lộ dữ liệu hay số đếm.
- **UX-H04 · Vừa · ODOO.** Liên kết sang bản ghi liên quan có số đếm khớp danh sách mở ra.
- **UX-H05 · Thấp · WCAG 1.4.1.** Liên kết trong câu phân biệt không chỉ bằng màu (gạch chân, hoặc tương phản 3:1 với chữ thường + gạch chân khi rê).

### I. Trạng thái màn

- **UX-I01 · Cao · NN-ES, CB-ES.** Không để khung trống. Rỗng phải có: tiêu đề ngắn, câu giải thích vì sao và bước tiếp, một hành động (nút/liên kết). Ba loại: chưa có dữ liệu lần đầu; rỗng do người dùng (lọc không ra); lỗi (quyền, hệ thống, cấu hình). Bảng rỗng thay bằng trạng thái rỗng, không giữ tiêu đề cột trống.
  ĐÚNG: «Chưa có ghi danh nào trong kỳ đã chọn. Đổi kỳ hoặc bỏ bộ lọc Cơ sở.» SAI: bảng chỉ có hàng tiêu đề.
- **UX-I02 · Cao · NN-ES.** Không hiện «Không có dữ liệu» khi dữ liệu còn đang tải.
- **UX-I03 · Vừa · CB-DT, NN-RT, NN-PI.** Đang tải: bảng/thẻ dùng khung xương (skeleton) thay vòng xoay (CB-DT); dưới 1 giây không cần chỉ báo; 2–10 giây vòng xoay kèm chữ; trên 10 giây thanh phần trăm hoặc «bước X/N» và cho dừng (NN-PI).
- **UX-I04 · Cao · NN-10 H9, CB-ES.** Lỗi tải một khối: câu thường + Thử lại, chỉ khối đó; các khối khác vẫn hiện.
  ĐÚNG: «Chưa tải được số liệu» + Thử lại ở phần Lớp, phần Kết quả vẫn hiện. SAI: một khối 500 làm trắng cả màn.
- **UX-I05 · Vừa · NN-10 H2.** Không có dữ liệu khác 0: hiện «—» hoặc câu rỗng, không hiện 0 giả.
  SAI: CS9 không có buổi điểm danh mà chuyên cần hiện 0,0%.
- **UX-I06 · Vừa · NN-10 H2, H8.** Biểu đồ số đếm: trục bắt đầu từ 0, không âm; nhãn không chồng; chú giải khớp màu.
  SAI: trục «Học sinh đang học 12 tháng» xuống −200 (đã sửa #1587).
- **UX-I07 · Vừa · NN-10 H1.** Số liệu có thời điểm cập nhật và cách làm mới.

### J. Nhất quán

- **UX-J01 · Cao · NN-10 H4, WCAG 3.2.4.** Cùng loại thành phần (bảng, thẻ, hộp thoại, chip) trông và chạy giống nhau trên mọi màn.
- **UX-J02 · Vừa · F2-LAY, NN-10 H4.** Khoảng cách, màu, cỡ chữ lấy từ bảng giá trị chung (token); không giá trị đặt tay trong từng màn.
- **UX-J03 · Vừa · CB-NOTI, NN-10 H4.** Bốn trạng thái thông báo (thông tin, thành công, cảnh báo, lỗi) mỗi loại một màu + một biểu tượng cố định; cùng trạng thái nghiệp vụ cùng màu chip; cùng cơ sở cùng màu trên mọi biểu đồ.
- **UX-J04 · Cao · NN-10 H4.** Cùng một số ở hai nơi phải bằng nhau, cùng làm tròn.
  ĐÚNG: tiêu đề «877 học sinh đang học» = 244 + 396 + 146 + 82 + 9 của cột theo cơ sở.
- **UX-J05 · Vừa · NN-10 H4.** Thông báo đặt cùng một chỗ (toast cùng góc màn), hộp thoại cùng bố cục chân nút.

### K. Quyền

- **UX-K01 · Chặn · NN-10 H5.** Dữ liệu ngoài phạm vi người xem không hiện ở đâu: danh sách, số đếm, gợi ý tìm kiếm, biểu đồ, file xuất.
- **UX-K02 · Cao · NN-10 H1.** Phạm vi đang xem (cơ sở, kỳ) luôn hiện; đổi phạm vi thì mọi khối đổi theo.
- **UX-K03 · Cao · NN-DT, WCAG 1.4.3 (ngoại lệ thành phần tắt).** Trường không được sửa hiện dạng đọc (chữ thường đủ tương phản), không phải ô nhập xám mờ khó đọc; có lý do khi do trạng thái.
- **UX-K04 · Chặn · NN-10 H8.** Không hiện dữ liệu nhạy cảm quá nhu cầu màn (SĐT đầy đủ, CCCD) ở danh sách.

### L. Hiệu năng cảm nhận

- **UX-L01 · Cao · NN-RT.** 0,1 giây: chọn, sắp xếp cột phải thấy như tức thì. 1 giây: mở danh sách, lưu một thao tác không làm đứt mạch; quá 1 giây phải có chỉ báo bận. 10 giây: giới hạn giữ chú ý; quá thì phần trăm hoàn thành và cho ngắt.
- **UX-L02 · Chặn · NN-10 H9.** Không lỗi 400/500 khi mở màn và làm việc chính; hết thời gian 8 giây của DB là Chặn.
- **UX-L03 · Vừa · NN-10 H1, NN-PI.** Khối tải độc lập, khối nhanh hiện trước; không bắt cả màn chờ khối chậm nhất.
- **UX-L04 · Vừa · WCAG 3.3.7, NN-ERR.** Lưu xong chỉ tải lại phần đổi; lỗi mạng có Thử lại và giữ dữ liệu đã gõ.

### M. Điện thoại 390px

- **UX-M01 · Cao · WCAG 1.4.10, PA-03.** Ở bề rộng 320px trở lên nội dung xếp lại không mất thông tin và không cuộn ngang cả trang; riêng bảng dữ liệu được cuộn hai chiều trong khung bảng (ngoại lệ của 1.4.10).
  SAI: bản điện thoại danh sách Ghi danh bỏ cột «Giờ còn lại» (vi phạm PA-03). SAI: cả trang trượt ngang vì thanh bộ lọc rộng 600px.
- **UX-M02 · Vừa · WCAG 2.5.8, F2-LAY.** Vùng bấm tối thiểu 24×24px (WCAG AA, có ngoại lệ khoảng cách, chữ trong câu); trên điện thoại chừa đủ 44×44px (iOS/Web) theo F2-LAY.
- **UX-M03 · Vừa · WCAG 1.4.4.** Phóng chữ 200% không mất nội dung; ô nhập chữ ≥ 16px để iPhone không tự phóng.
- **UX-M04 · Vừa · ODOO.** Lọc, nhóm, tìm, Favorites vẫn dùng được trên điện thoại (gom trong một nút mở ngăn).
- **UX-M05 · Vừa · WCAG 2.4.11.** Phần tử đang focus không bị che hết bởi bàn phím ảo, thanh dính, toast.

### N. Thẩm mỹ

- **UX-N01 · Vừa · WCAG 1.4.3, 1.4.11.** Chữ tương phản ≥ 4,5:1 (chữ lớn 3:1); viền ô nhập, biểu tượng có nghĩa, đường biểu đồ ≥ 3:1 với nền.
- **UX-N02 · Vừa · WCAG 1.4.1, NN-ERR.** Không chỉ dùng màu để truyền nghĩa: chip có chữ, đường biểu đồ có nhãn, lỗi có câu và biểu tượng.
- **UX-N03 · Thấp · NN-10 H8.** Tối giản: bỏ trang trí không mang thông tin (bóng đậm, viền kép, biểu tượng vô nghĩa, 3D).
- **UX-N04 · Thấp · CB-ES.** Hình minh hoạ chỉ để trang trí (ẩn với trình đọc màn hình), không thay chữ.
- **UX-N05 · Vừa · WCAG 1.4.13.** Nội dung hiện khi rê/focus (chú thích, gợi ý) đóng được không cần dời chuột, rê vào được, không tự biến mất khi đang đọc.

## 3. Thang chấm có neo

Chấm bốn mặt, mỗi mặt 1–5. Mô tả **1, 3, 5 là neo**; 2 và 4 nằm giữa. **Neo 5 so với sản phẩm hàng đầu cùng loại**, không so với bản trước của HMT. Mỗi điểm dưới 5 ghi kèm mã luật.

Sản phẩm neo (người chấm mở song song khi chấm): danh sách — **Odoo 18** list view (CRM, Sales), **Linear** (danh sách issue), **Airtable**; bản ghi/biểu mẫu — **Odoo 18** form view, **Stripe Dashboard** (trang khách hàng); báo cáo — **Stripe Dashboard** Home, **Google Analytics 4** Reports snapshot, **Metabase** dashboard; điện thoại — ứng dụng **Odoo** trên điện thoại.

### Đúng nghiệp vụ
| Điểm | Neo |
|---|---|
| **5** | Mọi số, luật, quyền khớp spec và dữ liệu nguồn; số khớp chéo giữa khối và màn; biên (rỗng, âm, huỷ, bảo lưu) đúng. Như Stripe: số ở Home bằng tổng danh sách thanh toán cùng kỳ, bấm vào ra đúng các dòng tạo nên số. |
| **3** | Việc chính đúng; còn lệch ở việc phụ hoặc biên (một ô rỗng hiện 0, một nhãn sai nghĩa) nhưng không làm người dùng quyết sai. |
| **1** | Có lệch Chặn: số chính sai, lộ dữ liệu ngoài quyền, cho làm việc luật cấm, mất dữ liệu. |

### Dễ dùng
| Điểm | Neo |
|---|---|
| **5** | Người mới làm xong việc chính không hỏi ai, ≤ 3 bước; phản hồi ≤ 0,1 giây cho chọn/sắp, ≤ 1 giây cho mở/lưu; lỗi tại chỗ, nói cách sửa; đủ bàn phím. Như Linear: tạo, lọc, đổi trạng thái không rời danh sách, có phím tắt. |
| **3** | Làm được một mình nhưng 1–2 chỗ phải đoán hoặc thử lại; có thao tác thiếu phản hồi hoặc phải tải lại trang; vài lỗi chỉ báo chung chung. |
| **1** | Không làm được việc chính nếu không có người chỉ; thao tác dễ nhầm không hoàn tác; lỗi không nói làm gì tiếp; chờ > 10 giây không chỉ báo. |

### Nhất quán
| Điểm | Neo |
|---|---|
| **5** | Mọi thành phần cùng loại giống nhau trên mọi màn; ngày, tiền, %, nhãn thống nhất; màu theo token. Như Odoo: mọi danh sách cùng thanh Filters/Group By/Favorites, cùng cách chọn nhiều, cùng vị trí nút. |
| **3** | Nhận ra mẫu chung nhưng vài lệch Vừa (một bảng căn số trái, hai cách viết ngày, một hộp thoại tự chế). |
| **1** | Mỗi màn một kiểu; cùng việc làm khác cách ở hai màn; nhiều màu, cỡ chữ đặt tay. |

### Thẩm mỹ
| Điểm | Neo |
|---|---|
| **5** | Gọn, thứ bậc chữ rõ, khoảng cách theo thang 4px, thẳng hàng, thẻ cùng hàng cao bằng nhau, tương phản đạt AA; trình chiếu được ngay. Như Stripe Dashboard, Linear. |
| **3** | Sạch, đọc được, nhưng lệch khoảng cách/cỡ chữ thấy bằng mắt, thẻ thụt thò, lề thừa ở màn rộng. |
| **1** | Lộn xộn, chồng chữ, lệch hàng, tương phản kém; không trình bày được. |

Ghi dạng `Đúng 4 · Dễ 3 · Nhất quán 4 · Thẩm mỹ 3 (Dễ: UX-L01; Nhất quán: UX-C03; Thẩm mỹ: UX-B02, UX-I06)`.

## 4. Checklist theo kiểu màn

Đánh dấu ĐÚNG / LỆCH (ghi mã luật) / CHƯA KIỂM ĐƯỢC. Mọi kiểu màn qua thêm 7 mục L-11 (khối và thứ tự; chữ; màu, cỡ, căn, khoảng; trạng thái; số và định dạng; console 400/500; bố cục 80%/100%).

### 4.1 Danh sách
- [ ] Filters / Group By / Favorites; bộ lọc đang áp thấy và bỏ được; HOẶC trong nhóm, VÀ giữa nhóm (F01, F02, PA-05)
- [ ] Group By nhiều cấp có đếm (F03)
- [ ] Không gộp cột; tiêu đề và cột đầu cố định; cuộn ngang trong khung; cột hay so để kề nhau (E01, PA-01)
- [ ] Cột đầu là mã/tên người đọc được (E02)
- [ ] Phân trang ở chân, có tổng dòng, chọn số dòng/trang (E03)
- [ ] Sắp xếp ba trạng thái (E04); ẩn/hiện cột thấy trạng thái (E05)
- [ ] Chọn nhiều + thanh hàng loạt + báo kết quả từng nhóm (E06, D07)
- [ ] Mật độ dòng theo thang, hover dòng (B03, B04)
- [ ] Rỗng có câu + hành động; không «không có dữ liệu» khi đang tải; skeleton (I01–I03)
- [ ] Không thấy dữ liệu ngoài phạm vi (K01, K04)

### 4.2 Chi tiết / biểu mẫu
- [ ] Trạng thái + nút hành động ở đầu; một nút chính (A04, G01)
- [ ] Nhóm có tiêu đề; một cách xếp nhãn; khoảng cách thang 4px (A03, B05, B01)
- [ ] Lỗi tại ô (viền + biểu tượng + câu), không báo sớm, giữ dữ liệu (D04)
- [ ] Lỗi máy chủ thành câu thường có cách sửa; không toast tự tắt cho lỗi (D03, D02)
- [ ] Khoá nút khi lưu; lưu xong toast nói điều đã đổi (G03, D01, D06)
- [ ] Không bắt nhập lại (G08); trường chỉ đọc rõ ràng (K03)
- [ ] Rời màn chưa lưu → hộp thoại cảnh báo (D05)
- [ ] Bàn phím đủ, focus thấy được (G06)

### 4.3 Hộp thoại
- [ ] Chỉ dùng cho việc quan trọng/nguy hiểm; tin thường dùng toast (D01)
- [ ] Tiêu đề là câu rõ việc, không chỉ «Lỗi» (C06)
- [ ] Tóm tắt đối tượng bị tác động; cho xem lại trước khi xác nhận (G04)
- [ ] Chân ≤ 3 nút; nút là động từ đúng việc (G01, C06)
- [ ] Mở thì focus vào phần tử đầu, đóng thì trả focus về nút gọi; Esc đóng (trừ hộp cảnh báo); không lồng hộp thoại (F2-DLG, G06)
- [ ] Ở 390px đủ nội dung (PA-03)

### 4.4 Dashboard / báo cáo
- [ ] Phạm vi (kỳ, so với, cơ sở) luôn hiện; đổi thì mọi khối đổi (K02)
- [ ] Thứ tự khối theo mức quan trọng; tiêu đề khối nói kết luận (A01, A02)
- [ ] Lưới thẳng, thẻ cùng hàng cao bằng nhau, không lề thừa (A05, B02, PA-06)
- [ ] Số khớp chéo giữa khối và với màn chi tiết (J04)
- [ ] Trục từ 0, nhãn không chồng, màu thống nhất, không chỉ dùng màu (I06, J03, N02)
- [ ] Mỗi khối tự tải (skeleton), tự báo lỗi + Thử lại; ≤ 1 giây hoặc có chỉ báo; không 500 (I03, I04, L01–L03)
- [ ] «—» khác 0; thời điểm số liệu (I05, I07)

### 4.5 Điện thoại 390px
- [ ] Đủ khối, trường, nút, số như bản máy tính (PA-03)
- [ ] Không cuộn ngang cả trang; bảng cuộn trong khung (M01)
- [ ] Vùng bấm ≥ 24px (AA), chừa 44px (M02)
- [ ] Phóng chữ 200% không vỡ; ô nhập ≥ 16px (M03)
- [ ] Lọc, nhóm, tìm, Favorites dùng được (M04)
- [ ] Focus không bị bàn phím ảo/thanh dính che (M05)

## 5. Mẫu ghi kết quả rà một màn

```
Màn: BC-11 Tổng quan công ty · staging <sha> · <tài khoản thử> · 100% / 80% / 390px
Kết luận: LỆCH
Lệch:
- UX-I06 · Vừa · biểu đồ «Học sinh đang học 12 tháng» trục xuống −200 · ảnh … · đề xuất đặt đáy 0
- PA-02 · Cao · …
Điểm: Đúng 5 · Dễ 4 · Nhất quán 4 · Thẩm mỹ 3 (Dễ: UX-L01; Nhất quán: UX-C04; Thẩm mỹ: UX-B02, UX-I06)
```

## Phụ lục A. Luật anh Trường đã chốt

Mức **Cao** trừ khi ghi khác; thắng mọi luật UX-xx khi vênh. Không suy rộng ra ngoài chữ anh chốt.

- **PA-01 · Bảng nhiều cột dùng thanh cuộn ngang, không gộp cột.** Không ghép hai trường vào một ô để «vừa màn». Phù hợp WCAG 1.4.10 (bảng được miễn reflow) và NN-DT (cố định tiêu đề, cột đầu).
- **PA-02 · Không chèn dòng chữ thông báo vào giữa giao diện.** Dùng toast, hộp thoại hoặc gợi ý tại ô. Chặt hơn chuẩn ngoài (Fluent MessageBar, Carbon inline/banner vẫn cho băng thông báo): ở HMT không dùng băng chữ chèn giữa các khối.
  SAI: đoạn «Lưu ý: số liệu tính đến…» chèn giữa hai khối báo cáo.
- **PA-03 · Bản 390px đúng nội dung bản máy tính.** Cùng khối, trường, nút, số; chỉ đổi cách xếp. Không ẩn khối, cột hay nút cho gọn.
- **PA-04 · Ví dụ, chữ gợi ý, dữ liệu minh hoạ dùng môn Toán** (lớp kiểu `TOAN-K08-CB-A-001`); không tên, SĐT người thật.
- **PA-05 · Nhãn tiếng Anh giữ nguyên, không dịch:** Filters, Group By, Favorites, Save to Favorites; Stage, Sub-stage, Source, Sub-source, Source type, Medium, Assign, Campaign, Time Table, Done (danh sách chính thức `config/nhan-tieng-anh-giu-nguyen.json`). Thêm nhãn cần anh chốt.
  SAI: «Bộ lọc / Nhóm theo / Yêu thích» trên thanh danh sách.
- **PA-06 · Bố cục ở thu phóng 80% và 100% (L-11 mục 7):** không lề thừa hai bên; thẻ, ô số, biểu đồ cùng hàng cao bằng nhau; nền trắng kéo tới đáy màn.

## Câu hỏi mở cho Ra soát / Chat

1. **Toast cho lỗi:** NN-IVN nói không dùng toast cho lỗi; NN-ERR cho phép toast/banner với lỗi nhỏ. Bản này theo NN-IVN (UX-D02: không toast tự tắt cho lỗi; lỗi nhỏ không gắn ô thì toast KHÔNG tự tắt). Ra soát xem có chặt quá không.
2. **PA-02 và trạng thái quan trọng của cả trang** (mất kết nối, phiên sắp hết): chuẩn ngoài dùng banner đầu trang; PA-02 cấm chèn chữ. Đề xuất: dùng toast không tự tắt. Cần Chat/anh chốt.
3. **Chú thích cố định trong thẻ** (ví dụ «Không tính học sinh hết gói không tái tục» dưới biểu đồ) có tính là dòng chữ chèn (PA-02) không? Bản này coi chú thích TRONG thẻ là được.
4. **Material 3** chưa đọc được bằng công cụ; Ra soát đọc trên trình duyệt thì bổ sung nguồn cho A05, B01, M02.
5. Sản phẩm neo ở mục 3: anh/Chat có muốn thay bằng sản phẩm đội dùng hằng ngày không.
