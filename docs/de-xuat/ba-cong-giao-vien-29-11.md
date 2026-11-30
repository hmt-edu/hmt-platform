# BA Cổng Giáo viên HMT (bản 1) — anh Trường OK 29/11/2026 21:25

> Bản chép vào repo ngày 29/11/2026 từ BA anh Trường OK 21:25 (đã bỏ đường dẫn bản gốc và tên riêng của giáo viên vì repo công khai). Là **tài liệu đề xuất**: luật chính thức ở `docs/spec/04-luat-nghiep-vu.md` (R-GV-15 đến R-GV-24); vênh thì luật thắng.

## Đã chốt (29/11 21:25)
1. Làm đủ 5 nhóm: Trang chủ, Lịch dạy, Lớp học, Hỗ trợ, Báo cáo. Màn Buổi dạy là màn chi tiết, không nằm trên menu.
2. Giữ bộ 9 tiêu chí hiện tại (R-GV-01). Mẫu HTML anh gửi (Toán 9) chỉ tham khảo bố cục, KHÔNG lấy màu, font, bo góc.
3. Xuất phiếu ẢNH (PNG 1080px) và PDF; giáo viên là người gửi phụ huynh (Zalo).
4. Trạng thái buổi giữ y như CRM; trễ/đúng hạn/còn thiếu là NHÃN, không thêm trạng thái.
5. SLA tách theo việc; MỌI con số là tham số ở QT-09 Cài đặt tham số (CRM), có ghi đè theo cơ sở, sửa có nhật ký.
6. Laptop làm trước, điện thoại sau. Cổng Giáo viên đổi sang laptop-first, được dùng bảng.
7. Điểm danh mặc định để trống + nút «Cả lớp có mặt».
8. Thêm ô «Nhận xét chung cả lớp» (không bắt buộc).
9. (30/11 anh chốt) Báo cáo lớp gửi nhóm Zalo là một ảnh dài, có nhận xét chung cả lớp, nhận xét và điểm chi tiết từng em (mục 7.5).
10. Sửa nhận xét sau Done: giáo viên gửi ticket, quản lý đào tạo duyệt.
11. Danh mục nhóm ticket giáo viên theo mục 9.2 (duyệt R-V2-28).
12. Hạn hoàn tất: tạm giữ 8 giờ (`teacher_session_complete_hours`); anh có thể đổi kiểu "trước 12:00 trưa hôm sau" (chờ anh).
Thứ tự: (1) PR tài liệu đưa luật vào spec → (2) Design vẽ laptop: Buổi dạy, Lịch dạy, Trang chủ, Lớp học, Hỗ trợ, Báo cáo, mẫu phiếu → (3) Code theo thứ tự đó, hàm tính nhãn dùng chung CRM + GV → (4) CRM: smart button Nhận xét buổi, cột Nhãn, cột Báo cáo lớp → (5) điện thoại.

## 1. Mục tiêu
- Người dùng: 50–60 giáo viên + trợ giảng, 4 cơ sở, 3–6 lớp/người; chấm trên laptop sau giờ dạy, điểm danh trên điện thoại trong lớp.
- Chỉ số: số lần bấm nhận xét cả lớp 8 em từ 27–31 xuống ≤ 12; 30–45 giây/em; ≥ 90% buổi đúng hạn; menu 5 mục.
- Nguyên tắc: không đổi nghiệp vụ lõi (trạng thái buổi, 9 tiêu chí, trừ giờ, Done); một việc làm ở một chỗ; giáo viên không thấy tiền, công nợ, SĐT phụ huynh (R-GV-13); CRM và cổng GV đọc cùng bản ghi, không chép dữ liệu.
- Ngoài phạm vi: nộp bài trên app (LMS), màn cấu hình bộ tiêu chí (CH-07), tính lương tự động.

## 2. Trạng thái buổi và nhãn
Trạng thái (y như CRM, R-V2-17): Nháp `NHAP` (xem, nhập trước nội dung; chưa thấy học sinh, R-GIO-08) · Đã chốt `DA_CHOT` (điểm danh, nội dung, nhận xét, chấm BTVN) · Done `DONE` (xem, xuất phiếu, sửa theo 7.6) · Huỷ `HUY_CO_PHI`/`HUY_KHONG_PHI` (GV thấy chung chữ "Huỷ").

Nhãn (MỘT hàm tính dùng chung CRM và cổng GV):
| Nhãn | Điều kiện | Token |
| --- | --- | --- |
| Đang diễn ra | Đã chốt, trong giờ học | info |
| Còn thiếu: … | Đã chốt, hết giờ, thiếu việc, chưa quá hạn; ghi rõ ("Nhận xét 6/8") | warning |
| Quá hạn | Đã chốt, quá hạn hoàn tất | danger |
| Đúng hạn / Trễ hạn Xh | Done, theo dấu R-GV-05 | success / danger |
| Thiếu nhận xét | Done hàng loạt khi còn thiếu (R-GIO-12) | warning |
| Lệch điểm danh | hai cột GV/vận hành khác (R-DD-06) | warning |
| Đã xuất báo cáo lớp | buổi đã có cờ buổi: ai xuất, lúc nào (30/11 anh chốt) | trung tính |
| Chưa chốt danh sách | tới giờ học mà buổi vẫn Nháp | danger |
| Chưa điểm danh | quá hạn điểm danh (mục 3) | danger |
| Dạy thay | giáo viên của buổi khác giáo viên của khung giờ lớp (30/11 Chat chốt) | trung tính |
| BTVN treo | bài Nộp sau chưa cập nhật khi quá hạn (mục 3), không chặn Done; nhãn chưa chạy, làm ở PR sau (30/11 Chat chốt) | chưa định |
Buổi Đã chốt chưa tới giờ: KHÔNG có nhãn (bỏ lỗi hiện tại gắn vàng "Cần hoàn tất" cho buổi tương lai).

Hoàn tất: bỏ nút cam "Hoàn tất" khi chưa bấm được; thay bằng thẻ tiến độ ("Còn thiếu: nhận xét 2 em. Tự hoàn tất sau 19:30 khi đủ"). Tự Done giữ như mã hiện có (migration 624 + lịch). Done tay R-GIO-09 là nút phụ "Kiểm và hoàn tất", chỉ hiện sau giờ kết thúc; chưa đủ thì liệt kê việc thiếu, bấm nhảy tới. Done hàng loạt, nhập thay vẫn ở CRM.

Danh sách học sinh (mã đang chạy): giáo viên/trợ giảng có trên buổi từ khi sinh lịch (Nháp, chép từ khung giờ lớp, R-LOP-10); đổi GV một buổi sửa trên buổi (R-LOP-11); danh sách học sinh chỉ dựng lúc tự chốt (mỗi 30 phút, chốt buổi bắt đầu trong 2 giờ tới; R-GIO-02/03/05); sau chốt ghi danh mới không tự vào.
Điều chỉnh cổng GV: buổi Nháp mở được, nhập trước nội dung + BTVN, chỗ bảng ghi "Danh sách chốt tự động khoảng 30 phút–2 giờ trước giờ học" + link "Xem học sinh của lớp" (không hiện danh sách tạm); tới giờ mà vẫn Nháp → nhãn "Chưa chốt danh sách" + nút "Báo vận hành" (tạo ticket), vận hành thấy ở Việc của tôi, hạn điểm danh tính từ lúc chốt nếu chốt muộn; nút "Học sinh không có trong danh sách" dưới bảng tạo ticket điền sẵn (GV không tự thêm dòng, R-GV-08); Lịch dạy lấy theo giáo viên của BUỔI; giáo viên gốc thấy buổi dạy thay mờ "[tên] dạy thay", chỉ xem; Kanban mặc định 7 ngày tới.

## 3. SLA
Luật đang có: R-GV-05 (hạn = kết thúc + 8 giờ, đóng dấu Đúng/Trễ một lần, ghi giờ trễ), R-GV-10 (BTVN buổi N chấm ở N+1 trong hạn của N+1), R-GV-06 (chỉ ghi + báo cáo tháng), R-GIO-10 (quá hạn hiện ở Việc của tôi của quản lý cơ sở; chưa làm trong mã), R-CS-08 (SLA ticket).
| Việc | Hạn | Nhắc GV | Quá hạn thì | Mới/có sẵn |
| --- | --- | --- | --- | --- |
| Điểm danh | 15 phút sau giờ bắt đầu | phút 10 | nhãn "Chưa điểm danh"; vận hành thấy để gọi PH em vắng | Mới |
| Nội dung buổi | trong hạn hoàn tất (8 giờ) | cùng nhắc hoàn tất | tính vào Trễ hạn | Có sẵn |
| Nhận xét 9 tiêu chí | trong hạn hoàn tất | 2 giờ trước hạn | Trễ hạn + báo quản lý cơ sở | hạn có sẵn, nhắc mới |
| Chấm BTVN buổi trước | trong hạn hoàn tất của buổi kế (R-GV-10) | 2 giờ trước hạn | Trễ hạn | Có sẵn |
| Cập nhật bài Nộp sau | trước hạn hoàn tất của buổi kế tiếp | trên Trang chủ | nhãn "BTVN treo", không chặn Done | Mới |
| Xuất báo cáo lớp | 12 giờ sau giờ kết thúc, tính theo cờ buổi (30/11 anh chốt) | khi buổi vừa Done | chưa xuất thì nhãn "Chưa xuất báo cáo lớp"; CSKH thấy | Mới |
Đo: vẫn MỘT dấu Đúng/Trễ hạn mỗi buổi; thêm ghi giờ xong từng việc (điểm danh, nhận xét, BTVN, xuất báo cáo lớp) để báo cáo tháng tách khâu.
Tham số mới (QT-09): `teacher_attendance_due_minutes` 15, `teacher_attendance_remind_minutes` 10, `teacher_complete_remind_hours` 2, `teacher_parent_send_due_hours` 12, `teacher_late_homework_due` (buổi kế). Giữ `teacher_session_complete_hours` 8. Buổi Done giữ hạn đã chụp; đổi tham số không tính lại buổi cũ.

## 4. Menu
1. Trang chủ `/gv` · 2. Lịch dạy `/gv/lich` → Buổi dạy `/gv/buoi/:id` · 3. Lớp học `/gv/lop` → `/gv/lop/:id` → `/gv/lop/:id/hoc-sinh/:hs` · 4. Hỗ trợ `/gv/ho-tro` → `/gv/ho-tro/:id` · 5. Báo cáo `/gv/bao-cao`.
Tài khoản trong menu ảnh đại diện góc phải (như CRM). Bỏ mục "Cần làm".
Laptop (≥1024): thanh bên trái thu gọn được như CRM; breadcrumb bấm được mọi mẩu; nội dung tối đa 1440px, 2 cột khi cần; hành động chính góc trên phải. Điện thoại: thanh dưới 5 mục; nút Quay lại; 1 cột thẻ; hành động chính dính đáy trên thanh menu, đệm cuối ≥ 140px.
Thanh trên: tìm nhanh (lớp, học sinh, buổi), chuông, ảnh đại diện. Chuông: nhắc điểm danh, nhắc hạn, ticket có trả lời, đổi lịch/phòng. Không Zalo/email ở bản 1.

## 5. Trang chủ
Laptop: cột trái 2/3 (buổi hôm nay, việc cần làm), cột phải 1/3 (tuần này, học sinh cần chú ý, yêu cầu, thông báo).
- Buổi tiếp theo: "Toán K08 · Buổi 2" + mã lớp nhỏ; giờ, phòng, sĩ số, đếm ngược, tiến độ, nút chính "Vào buổi".
- Hôm nay: các buổi trong ngày kèm trạng thái + nhãn.
- Việc cần làm: số đếm theo loại (chưa điểm danh, còn thiếu nhận xét, BTVN chưa chấm, BTVN treo, "Chưa xuất báo cáo lớp" theo cờ buổi (30/11 anh chốt), lệch điểm danh, quá hạn; quá hạn xếp đầu) → Lịch dạy danh sách lọc sẵn.
- Tuần này: buổi đã dạy/tổng, giờ dạy, tỷ lệ đúng hạn → Báo cáo.
- Học sinh cần chú ý: vắng 2 buổi liên tiếp; Không làm BTVN 2 lần; điểm nhận xét TB giảm ≥ 1 mức so 4 buổi trước; tối đa 5 em + "Xem tất cả"; nút "Nhờ CSKH liên hệ". Ngưỡng là tham số.
- Yêu cầu của tôi; Thông báo cơ sở (vận hành đăng từ CRM).
Rỗng: không có buổi hôm nay → buổi gần nhất 7 ngày tới; hết việc → một dòng "Đã xong hết việc".

## 6. Lịch dạy
Ba kiểu, chung thanh lọc với CRM (khuôn K03); mặc định kiểu Lịch, tuần này, không lọc.
- Lịch: ngày/tuần/tháng; ô ghi giờ, tên lớp dễ đọc, phòng; viền trái theo màu nhãn; tháng quá 3 buổi hiện "+2 buổi".
- Danh sách: bảng, cột tuỳ chọn.
- Kanban: cột theo TRẠNG THÁI: Nháp · Đã chốt · Done · Huỷ (thu gọn). Không kéo thả (R-GV-08). Trong Đã chốt xếp Quá hạn → Còn thiếu → Đang diễn ra → Sắp tới. Thẻ có dòng "ĐD ✓ · ND ✓ · NX 6/8 · BTVN –".
- Tìm: tên/mã lớp, tên học sinh. Lọc: ngày, lớp, môn, khối, cơ sở, phòng, loại buổi (Chính, Củng cố, Bổ trợ, Học bù, Kiểm tra), trạng thái, nhãn, vai của tôi. Nhóm: ngày, lớp, trạng thái, nhãn, loại buổi. Cột: Ngày, Giờ, Lớp, Buổi số, Loại, Phòng, Sĩ số, Có mặt, Nhận xét x/y, BTVN đã chấm x/y, Báo cáo lớp (Đã xuất lúc … / Chưa xuất · hạn …; 30/11 anh chốt), Hạn hoàn tất, Trạng thái, Nhãn. Góc nhìn lưu sẵn: "Tuần này", "Việc còn nợ", "Chưa xuất báo cáo lớp"; GV tự lưu thêm. Lọc nâng cao gập mặc định; quay lại từ Buổi dạy giữ kiểu xem, bộ lọc, vị trí cuộn.
- Bấm buổi → Buổi dạy cùng tab; laptop có xem nhanh khi rê chuột.

## 7. Màn Buổi dạy
Một màn: thiết lập chung ở trên, bảng học sinh ở giữa, ngăn kéo nhận xét từng em bên phải.
7.1 Đầu màn: tiêu đề "Toán K08 · Buổi 2" + ngày, giờ, phòng, GV, trợ giảng, mã lớp; trạng thái + nhãn; thẻ tiến độ (Điểm danh 8/8 · Nội dung ✓ · Nhận xét 6/8 · BTVN buổi trước 7/8 · Báo cáo lớp: Đã xuất lúc … / Chưa xuất · hạn … (30/11 anh chốt); bấm nhảy tới em thiếu); nút "Xuất báo cáo lớp" (chính khi đủ việc), "Hướng dẫn", "Tiêu chí" (phụ); "Kiểm và hoàn tất" sau giờ kết thúc.
7.2 Thiết lập chung: Nội dung buổi (danh sách dòng, ≥1 dòng với buổi thường, R-GV-07, nhập được từ Nháp) · BTVN giao mới (tuỳ GV, trống = không giao, R-V2-35) · Nhận xét chung cả lớp (MỚI, không bắt buộc, dùng cho báo cáo lớp).
7.3 Bảng học sinh (laptop): STT, Họ tên (nhãn "Học thử") · Điểm danh nút phân đoạn Có mặt · Đi muộn · Vắng có phép · Vắng không phép (icon + chữ; Có mặt→Vắng khi đã chấm thì hỏi lại R-V2-36; thanh trên "Cả lớp có mặt") · Vận hành (chỉ xem R-DD-05; lệch tô cảnh báo) · BTVN buổi trước chọn ngay trên dòng: Đã chấm (1–5) · Làm chưa xong (1–5) · Không làm · Nộp sau · Không áp dụng (R-GV-11; ẩn nếu buổi trước không giao) · Nhận xét "9/9 · TB 4,1" / "Chưa nhận xét" / em vắng "Không cần" · Đã xuất phiếu ✓ (cột tuỳ chọn, chỉ theo dõi, không tính hạn; 30/11 anh chốt) · Thao tác "Nhận xét"/"Sửa", "Xuất phiếu".
Công tắc "Chấm theo cột": lưới 9 tiêu chí × học sinh, gõ 1–5, Tab sang ô kế; tiêu đề cột "Cả lớp mức N" chỉ điền ô trống, không ghi đè, không chạm em vắng (KHÔNG dùng app.set_review_all_class).
7.4 Ngăn kéo nhận xét một em: "Em trước · [3/8] Tên · Em sau", điểm danh; 3 nhóm 9 tiêu chí (Thái độ: Tập trung, Chủ động, Tự giác; Tiếp thu kiến thức 3 theo môn; Năng lực vận dụng 3 theo môn); mỗi tiêu chí 5 nút 1–5 (≥44px) + mô tả mức hiện ngay dưới; nút phụ "Chưa đủ căn cứ"; tiêu chí tắt cả buổi hiện "Không áp dụng"; lời nhắn PH tự soạn từ điểm (R-V2-39), GV sửa được, ghi chú riêng không bắt buộc (R-GV-04), có mẫu câu; BTVN buổi trước (cùng dữ liệu cột bảng); cột phải radar 3 trục so TB 4 buổi trước; chân "Đóng" · "Lưu" (viền) · "Lưu & sang em tiếp" (chính); thiếu ô tô viền lỗi và cuộn tới ô đầu; không alert, toast không che thanh nút; GV + trợ giảng cùng sửa: hộp "Có ô vừa được [tên] sửa" (R-GV-09).
7.5 Xuất: Phiếu từng em (cho PH em đó; logo HMT, tên, lớp, buổi, ngày, GV, điểm danh, radar, 9 tiêu chí + mô tả mức, BTVN buổi trước, lời nhắn, BTVN mới; PNG 1080px + PDF A4) · Báo cáo lớp (nhóm Zalo; 30/11 anh chốt: MỘT ảnh dài và PDF, theo thứ tự: logo, thông tin buổi, nội dung buổi, sĩ số có mặt, nhận xét chung cả lớp, NHẬN XÉT VÀ ĐIỂM CHI TIẾT TỪNG EM (tên, điểm danh, lời nhắn phụ huynh, 3 thanh mức theo 3 nhóm tiêu chí, Điểm TB nhận xét; em vắng chỉ ghi trạng thái; chốt 30/11 02:02), BTVN mới + hạn; phụ huynh trong nhóm sẽ thấy nhận xét của các em khác, anh đã chấp nhận). 30/11 anh chốt: mọi phiếu và báo cáo xuất (ảnh, PDF) có logo Hòa Ma Toán (design/hmt-platform/assets/hmt-logo-cropped.svg). 30/11 anh chốt: xuất Báo cáo lớp (PNG hoặc PDF) ghi cờ buổi "Đã xuất báo cáo lớp" (ai, lúc nào), nhãn và hạn tính theo cờ này; xuất Phiếu từng em chỉ bật cờ của em đó (R-V2-38) để theo dõi, không tính hạn; "Xuất tất cả" ra một tệp nén ảnh; điện thoại mở bảng chia sẻ của máy.
7.6 Sửa sau Done: Điểm danh: quản lý cơ sở/Admin có lý do (R-GIO-07), GV gửi ticket · BTVN Nộp sau: GV sửa thẳng · Nhận xét: GV gửi ticket, quản lý đào tạo duyệt (MỚI) · Điểm kiểm tra: quản lý đào tạo (có sẵn).
7.7 Buổi Kiểm tra: cùng màn, form điểm (Điểm tổng hoặc Theo 3 nhóm, R-V2-20), không đòi nội dung.
7.8 Điện thoại (làm sau): từng bước, từng em (R-GV-13).

## 8. Lớp học
Chi tiết lớp cùng khung với Chi tiết lớp CRM.
- Danh sách: bảng/thẻ; cột Tên, Mã, Môn, Khối, Cơ sở, Lịch cố định (tách dòng "T2 19:45–21:15"), Buổi x/y, Sĩ số, Chuyên cần, Vai của tôi, Trạng thái lớp; mặc định ẩn lớp đã kết thúc.
- Chi tiết: đầu trang (tên, mã, môn, khối, cơ sở, phòng, lịch, giáo trình, "Buổi 8/30", GV, trợ giảng, nút "Tạo yêu cầu"); smart button Buổi học (→ Lịch dạy danh sách lọc lớp, tương lai/đã qua tách nhóm, tương lai không nhãn) · Học sinh (tên, chuyên cần, tỷ lệ làm BTVN, điểm BTVN TB, điểm NX TB, xu hướng ↑↓→) · BTVN (theo buổi, tỷ lệ, TB, số Nộp sau treo; R-GV-12) · Nhận xét (đường điểm 3 nhóm cả lớp) · Yêu cầu (ticket gắn lớp, AS-09).
- Hồ sơ học sinh rút gọn: chuyên cần, radar + đường điểm 9 tiêu chí, BTVN, lời nhắn đã gửi; nút "Nhờ CSKH liên hệ", "Tạo yêu cầu về em này".
  - 30/11 anh chốt: có thứ hạng bài kiểm tra trong lớp (cột Xếp hạng, thẻ Xếp hạng bài gần nhất), không thấy tên em khác (R-GV-13); chuyên cần theo R-GV-26. Giao Code **hai đợt**: đợt 1 Tổng quan, Chuyên cần, Lời nhắn; đợt 2 Nhận xét, BTVN, Bài kiểm tra.
- GV KHÔNG thấy: học phí, công nợ, giờ còn, SĐT/thông tin PH, lịch sử bán hàng, ghi chú nội bộ CSKH.

## 9. Hỗ trợ = Ticket giáo viên (lõi Aftersale, R-V2-23, AS-05)
- Tạo: chọn nhóm → nhóm con; tính chất (Cần hỗ trợ/Phản ánh) + mức độ gắn sẵn theo nhóm con (AS-05, AS-08); ô tiêu đề, mô tả, lớp, buổi, học sinh (bắt buộc với "học kém", "nghỉ nhiều"), ảnh; tạo từ Lớp/Hồ sơ HS/Buổi dạy/Trang chủ thì điền sẵn.
- Danh mục đề xuất (Admin sửa được): Buổi học (xin củng cố · bổ trợ · học bù · nhờ dạy thay/đổi GV một buổi · xin nghỉ · đổi giờ, đổi phòng) Cần hỗ trợ · Sửa sau Done (sửa điểm danh · sửa nhận xét) Cần hỗ trợ · Học sinh (nhờ liên hệ PH · học kém · nghỉ nhiều · đề nghị chuyển lớp/trình độ · an toàn, sức khoẻ = Khẩn) Phản ánh · Cơ sở vật chất, học liệu (phòng, máy chiếu, mạng · tài liệu, đề) Phản ánh · Công việc của tôi (giờ dạy, thù lao giờ · tài khoản · khác) Cần hỗ trợ.
- Nhóm con có nghiệp vụ thật chạy theo R-V2-24. "Yêu cầu buổi" và "Đổi giáo viên một buổi" cũ gộp vào đây.
- Theo dõi: bảng + Kanban 7 trạng thái AS-02; luồng trao đổi; hạn R-V2-26 (<25% vàng "Sắp quá hạn", quá đỏ); GV không thấy ghi chú nội bộ; GV xác nhận "Đã ổn" để người phụ trách đóng (R-V2-27).
- Tài liệu: Hướng dẫn nhận xét, Bộ tiêu chí (mô tả 5 mức theo môn), Nội quy SLA, FAQ.

## 10. Báo cáo (chỉ của mình; tổng hợp vẫn Looker Studio, R-BC-01)
Giờ dạy (R-GV-14; gồm cả buổi Kiểm tra, tính như buổi thường, 30/11 anh chốt) · Đúng hạn (số buổi đúng/trễ, giờ trễ, tách khâu) · Lớp học (chuyên cần; tỷ lệ làm BTVN + điểm BTVN TB riêng, R-GV-12; điểm NX TB 3 nhóm) · Học sinh (tiến bộ, cần chú ý) · Xuất báo cáo lớp (tỷ lệ buổi đã xuất; tên tab là «Xuất báo cáo», không dùng «Xuất PH»; 30/11 anh chốt). Lọc tháng, lớp, môn; xuất Excel/PDF.

## 11. Đồng bộ CRM
Cùng bản ghi, không có bước đồng bộ. Thêm phía CRM: Chi tiết buổi học → smart button "Nhận xét buổi (6/8)" mở màn Buổi dạy chỉ đọc, xuất được phiếu · Danh sách buổi học → cột Nhãn (cùng hàm), cột «Báo cáo lớp», giá trị Đã xuất / Chưa xuất (30/11), lọc theo nhãn · Hồ sơ 360° → tab Học tập (đường điểm, BTVN, lời nhắn) · Ticket GV vào hàng đợi Aftersale · Việc của tôi → quá hạn (R-GIO-10), lệch điểm danh (R-DD-06), "Chưa xuất báo cáo lớp" (buổi chưa xuất báo cáo lớp quá 12 giờ sau giờ kết thúc).
Luật ghi: CSKH không sửa nhận xét (gửi ticket cho GV); CSKH xuất thay được, cờ (buổi và từng em) ghi tên người xuất; điểm danh hai cột (R-DD-02..06); nhập thay R-GIO-11 hiện "Nhập thay bởi [tên]"; mọi sửa sau Done ghi nhật ký (ai, lúc nào, cũ/mới, lý do).

## 12. Quyền
GV + trợ giảng: xem buổi/lớp/HS của mình (HS khi Đã chốt) · điểm danh, nhận xét, chấm BTVN, nội dung trước Done · Done tay khi đủ (R-GIO-09) · KHÔNG đổi trạng thái, huỷ, tạo dòng điểm danh (R-GV-08, R-BUOI-09) · xuất phiếu · tạo ticket (thấy ticket mình tạo + gắn lớp mình) · xem giờ dạy/báo cáo của mình. Phiếu xuất không chứa mã nội bộ ngoài mã lớp.

## 13. Quy tắc thiết kế (theo design/hmt-platform/HMT_DESIGN_SYSTEM_SPEC.md 1.0)
- Chỉ dùng token, không viết cứng màu/cỡ/khoảng cách (`check:hardcode`).
- `action` #B54515: chỉ MỘT nút chính mỗi vùng, link, mục đang chọn; nút khác là viền/chữ. `brand` #EF6926: chỉ mảng nhận diện (đăng nhập, logo, đầu phiếu). Cam không bao giờ là trạng thái.
- Trạng thái/nhãn = icon + chữ + màu (badge `-subtle`). Focus xanh 2px cách 2px. Nút nguy hiểm: viền danger; nút đặc chỉ trong hộp xác nhận, động từ rõ.
- Font Inter (giao diện, số) + Be Vietnam Pro (tiêu đề; phương án C, OPEN). H1 24 · H2 20 · H3 16 · Body 16 · Label 13 · Caption 12; tối đa 3 cấp chữ/thẻ. Cột số `tabular`, canh phải; `29/11/2026`, `19:45`, `4,1`.
- Bước 4px; Teacher: control 48px, hàng 56px, thẻ padding 16, bo 12; vùng bấm ≥ 44×44, cách ≥ 8px. Thẻ có viền, không bóng; bóng chỉ dropdown/toast/ngăn kéo/modal; không gradient, không emoji.
- Component dùng chung CRM (không tự dựng): thanh lọc/tìm/nhóm/cột, bảng (header dính, giữ cuộn), lịch, Kanban, smart button, breadcrumb, badge, ngăn kéo phải, hộp xác nhận, toast, trạng thái rỗng, skeleton, thanh nút dính đáy. Component mới của GV (nút phân đoạn điểm danh, nút mức 1–5, thẻ tiến độ, radar 3 trục, mẫu phiếu) phải vào HMT_COMPONENT_SPEC.md trước khi code.
- Chữ: tên người đọc trước, mã máy sau và nhỏ; nút là động từ cụ thể; lỗi nói chỗ sai + cách sửa dưới ô; không alert/confirm/prompt; nút chưa bấm được thì mờ + lý do; viết tắt (ĐD, ND, NX) có chú giải; "TB 4,0" ghi đủ "Điểm TB nhận xét 4,0".
- Bố cục: laptop trước, tối đa 1440px, bảng + 2 cột khi cần (THAY mục 8.2 hệ thiết kế: cần cập nhật spec + HMT_DECISION_LOG.md); điện thoại 1 cột thẻ, đệm cuối ≥ 140px; màn chi tiết cùng khung CRM: breadcrumb → đầu trang → smart button → tab/nội dung.
- Cổng kiểm trước gộp: không viết cứng · mỗi vùng tối đa một nút cam · trạng thái có icon + chữ · chụp 1280, 1470, 390×844 không tràn/che · Tab qua hết, focus rõ, WCAG 2.2 AA · so canvas đã duyệt, lệch ghi lý do trong PR.
