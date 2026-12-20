# HMT Platform: danh mục và tham số (chốt 12/10/2026)

> Ghi chú của repo: chép nguyên từ `HMT_DANH_MUC_VA_THAM_SO.md` của anh Trường. Tên tham số trong code (key): xem bảng ở `docs/spec/04-luat-nghiep-vu.md` mục 8. Chỗ khác với dữ liệu đã nạp: `docs/nghiep-vu/doi-chieu-luat-1210.md`.

Mọi danh mục lý do có "Khác"; chọn "Khác" thì bắt buộc ghi chú. Danh mục số 31, 32, 33, 34 xếp sau số 30 về nghĩa; thứ tự dòng trong bảng không quan trọng.

Dùng cho QT-07 (danh mục) và QT-09 (Cài đặt). Giá trị ở đây là dữ liệu thật để nạp sẵn, không phải dữ liệu mẫu.

## 1. Danh mục

**Loại khoá:**
- **Khoá:** mã dùng trong luật hoặc trong mã đối tượng, nên chỉ được đổi tên hiển thị. Không thêm, không ngừng.
- **Khoá mục cha:** mục cấp 1 khoá; mục con (cấp 2) thêm, đổi tên, ngừng được. **Ngoại lệ (R-V2-42, Q-122, 08/11), chỉ hai danh mục: dòng 10 Giai đoạn lead và dòng 11 Giai đoạn cơ hội: nhóm con chỉ đổi tên trên màn hình; thêm hoặc ngừng nhóm con chỉ làm bằng migration.** Dòng 12 (Giai đoạn phiếu tái tục) và dòng 19 (Nhóm, nhóm con đề nghị) không đổi.
- **Mở:** thêm, đổi tên, đổi thứ tự, ngừng được.

Không danh mục nào được xoá hay đổi mã.

| # | Danh mục | Cấp | Khoá | Giá trị nạp sẵn |
|---|---|---|---|---|
| 1 | Cơ sở | 1 | Khoá | CS1 Nguyễn Chí Thanh, CS2 Đỗ Quang, CS3 Hội sở, CS4 Hà Đông, CS5 Mỹ Đình. **(chốt 12/10)** Không thêm, không ngừng trên giao diện (mở cơ sở mới qua migration); sửa được tên hiển thị, địa chỉ, hotline |
| 2 | Phòng học | 1, theo cơ sở | Mở | Theo từng cơ sở (CS3 là cơ sở dạy học thường, có phòng: R-V2-10, sửa 08/11) |
| 3 | Môn | 1 | Khoá | TOAN, DAI, HINH, LY, HOA, VAN, ANH, KHTN, TRUNG, SAT |
| 4 | Khối | 1 | Khoá | K02–K12 |
| 5 | Phân loại lớp | 1 | Khoá | CB Cơ bản, NC Nâng cao, LR Lớp riêng |
| 6 | Trình độ | 1 | Khoá | S, A, B, C |
| 7 | Hình thức học | 1 | Khoá | Offline, Online |
| 8 | Loại gói | 1 | Khoá | LC Lớp chung, VIP VIP 1:1 và 1:2, VNN VIP nhóm nhỏ, KR Kèm riêng, DV Dịch vụ, TL Tài liệu |
| 9 | Nguồn lead | 3 (Source type → Source → Medium) | Mở | Xem 1.1 |
| 10 | Giai đoạn lead | 2 | Khoá mục cha; nhóm con chỉ đổi tên, thêm hoặc ngừng bằng migration (R-V2-42, 08/11); C4D khoá | Xem 1.2 |
| 11 | Giai đoạn cơ hội | 2 | Khoá mục cha; **nhóm con chỉ đổi tên, thêm hoặc ngừng bằng migration (R-V2-42, Q-122, 08/11)**; L5C–L5O và L5Q nối với lý do huỷ test (L5P không nối) | Xem 1.3 |
| 12 | Giai đoạn phiếu tái tục | 2 | Khoá mục cha | Xem 1.4 |
| 13 | Lý do huỷ test | 1 | Mở, mỗi lý do nối một nhóm con L5, trừ "Tạo phiếu sai". **(20/11, anh Trường duyệt, migration 594)** Thêm mục: ô «Nối nhóm con» bắt buộc chọn, có lựa chọn tường minh «Không nối nhóm con» (chỉ cho lý do không đổi giai đoạn); chỉ liệt kê L5C–L5O đang dùng (không L5A, L5B, L5P, L5Q); không sửa mục nối sau khi tạo | Như các nhóm con L5C–L5O ở 1.3; **(16/10 tối)** thêm "Trung tâm không xếp được lịch test" (nối L5Q) và "Tạo phiếu sai" (không nối). "Lên lịch sai" không phải lý do huỷ, dùng Đổi lịch trên phiếu |
| 14 | Hình thức test | 1 | Mở | Offline, Online |
| 15 | Cấp độ đề test | 1 | Mở | Cơ bản, Nâng cao |
| 16 | Loại hoạt động (lịch hẹn) | 1 | Mở | Gọi điện, Zalo, Email, Gặp trực tiếp, SMS, Nhắc thu tiền (**chốt 12/10**: giữ 6 mục đã nạp trong repo) |
| 17 | Lý do liên hệ khi điểm danh | 1 | Mở | Không nghe máy, Đã nhắc vào lớp, Đã vào lớp, Xin nghỉ học, Khác |
| 18 | Trạng thái BTVN | 1 | Khoá | Đã chấm, Làm chưa xong, Không làm, Nộp sau, Không áp dụng |
| 19 | Nhóm, nhóm con đề nghị | 2 | Khoá mục cha và các nhóm con gắn nghiệp vụ | Theo R-CS-03, thêm nhóm con "Dừng học" |
| 20 | Nhóm, nhóm con khiếu nại | 2 | Mở | Theo R-CS-04 |
| 21 | Mức độ khiếu nại | 1 | Khoá | Thấp, Trung bình, Cao, Nghiêm trọng |
| 22 | Kênh tiếp nhận ticket | 1 | Mở | Gọi điện, Zalo, Trực tiếp, Email, Giáo viên báo, Khác |
| 23 | Lý do huỷ buổi | 1 | Mở | Trung tâm: Nghỉ lễ đột xuất, Giáo viên nghỉ, Sự cố cơ sở vật chất, Thời tiết. Học sinh: Ốm, Việc gia đình, Thi ở trường, Khác |
| 24 | Lý do từ chối, có cột "Áp dụng cho" (báo giá, đơn, phiếu thu, lớp, ticket, yêu cầu buổi) | 1 | Mở | Thiếu thông tin, Sai số tiền, Sai chứng từ, Không đúng chính sách, Khác |
| 25 | Lý do điều chỉnh giờ | 1 | Mở | Sửa sai danh sách/điểm danh, Bù giờ do lỗi trung tâm, Tặng giờ chăm sóc (cần duyệt), Chuyển dữ liệu từ hệ thống cũ, Khác (bắt buộc ghi chú) |
| 26 | Hình thức thu tiền | 1 | Mở | Tiền mặt, Chuyển khoản, Quẹt thẻ |
| 27 | Tài khoản nhận tiền | 1, theo cơ sở | Mở | Do Kế toán khai |
| 28 | Lý do không tái tục | 1 | Mở | Học phí, Chất lượng, Lịch học, Chuyển nhà, Học nơi khác, Đủ mục tiêu, Khác. **(28/11)** Phiếu tái tục không còn bắt chọn danh mục này: giai đoạn con L5A đến L5G là lý do (1.4); danh mục giữ cho dữ liệu cũ |
| 31 | Lý do đảo khoản tiền | 1 | Mở | Nhập sai số tiền, Trùng phiếu, Sai đơn hoặc sai khách, Khác |
| 32 | Lý do khoá tài khoản | 1 | Mở | Nghỉ việc, Dừng học, Tạm nghỉ, Nghi lộ mật khẩu, Khác |
| 33 | Lý do bỏ qua test **(16/10)** | 1 | Mở, luôn có một mục "Lý do khác" (bắt buộc ghi chú) | **(04/11, T3)** BQ1 PH từ chối làm bài test · BQ2 Học sinh đã có kết quả đánh giá trước đó · BQ3 Đã đủ thông tin trình độ qua trao đổi · BQ4 Ghi danh nhanh theo chương trình khuyến mãi · BQ5 Lý do khác. Bốn giá trị cũ (16/10) chuyển Ngừng |
| 34 | Lý do huỷ lịch hẹn **(16/10 tối)** | 1 | Mở, luôn có "Khác" (bắt buộc ghi chú) | PH báo bận, Không liên lạc được, Tạo nhầm, Khác |
| 35 | Lý do đi muộn, vắng **(20/12, ĐỀ XUẤT, chờ Q-56)** | 1 | Mở, luôn có "Khác" (bắt buộc ghi chú) | Tan học muộn, Tắc đường, Ốm, Việc gia đình, Thi ở trường, Khác |
| 29 | Tỉnh, phường | 2 | **Chỉ xem** (Q-110, 08/11: nạp từ file chuẩn, màn Danh mục không thêm, đổi tên, ngừng; migration vẫn sửa được) | Nạp từ file seed (126 phường, xã của Hà Nội; **chốt 12/10**: lấy theo số đã nạp trong repo) |
| 30 | Tên hiển thị các bước trạng thái (lớp, buổi, ghi danh, đơn, phiếu thu, ticket…) | 1 | Khoá | Danh sách tên ở `docs/design/luat-cho-thiet-ke.md`; nạp dần theo từng giai đoạn có trạng thái đó |

### 1.1 Nguồn lead (Source → Channel → Medium → Campaign)

**(30/11, anh Trường chốt)** Cấu trúc nguồn là **Source > Channel > Medium > Campaign**. Source chỉ có 3: Marketing, Telemarketing, Event. «Ban Giám Đốc» là một Channel của Marketing, không có Medium (migration 759: chuyển mục, đổi lead và cơ hội cũ sang Source Marketing + Channel Ban Giám Đốc, Ngừng loại cũ, không xoá).

| Source | Channel | Medium |
|---|---|---|
| Marketing | Facebook Ads | Chat · Comment · Inbox · Lead Form |
| Marketing | Google Ads, Website, Hotline, Walk-in, Zalo | (không có Medium) |
| Marketing | Referral | By Customer · By HMT |
| Marketing | Upsale | Cross-Sale (bán thêm, không phải tái tục) |
| Marketing | Ban Giám Đốc | (không có Medium) |
| Marketing | Transfer | Sibling Transfer (khách «Chuyển ngang»: chuyển học phí cho anh chị em; không dùng Upsale hay Cross-Sale; anh chốt 14/12, migration 871) |
| Telemarketing | Cold Call | Buy · Crawl · Flyer |
| Event | Event | Indoor · Outdoor |

Ba nhãn trên màn là Source, Channel, Medium (nhãn tiếng Anh giữ nguyên). Ba ô phụ thuộc nhau: chọn Source thì Channel chỉ hiện mục thuộc Source đó; chọn Channel thì Medium chỉ hiện mục của Channel đó; Channel có Medium thì bắt buộc chọn, không có thì ô Medium khoá; đổi ô trên thì xoá ô dưới. Bỏ Medium Renew Lost và New Opp.

Tên trong DB giữ nguyên: Source = danh mục `SOURCE_TYPE` (cột `source_type_code`), Channel = `SOURCE` (`source_code`), Medium = `SOURCE_CHANNEL` (`channel_code`). Các đoạn cũ hơn trong tài liệu này viết «loại nguồn / nguồn / kênh» theo thứ tự đó.

**Ghi chú bảng nhập (08/11, Q-128, Q-137):** theo bảng trên bộ nguồn lead gồm **4 loại · 11 nguồn · 12 kênh** (nguồn: Facebook Ads, Google Ads, Website, Hotline, Walk-in, Zalo, Referral, Upsale dưới Marketing; Cold Call; Event; Ban Giám Đốc; kênh: Facebook Ads 4, Referral 2, Upsale 1, Cold Call 3, Event 2). Dữ liệu đã nạp từ 12/10 còn **6 loại · 11 nguồn · 14 kênh** (Referral, Upsale là loại riêng; còn kênh Renew Lost, New Opp). Anh chốt sửa bằng migration dữ liệu ở PR riêng (Q-137): chuyển Referral và Upsale thành nguồn dưới Marketing, đổi loại của lead và cơ hội cũ sang Marketing theo nguồn (nguồn và kênh giữ nguyên), Ngừng 2 kênh Renew Lost, New Opp và 2 loại cũ (không xoá); giữ nguyên mọi luật (`HMT_NGUON_SAI`).

### 1.2 Giai đoạn lead
| Mã | Tên | Nhóm con |
|---|---|---|
| C1 | Data mới | (không có) |
| C2 | Chưa liên hệ được | C2A Không nghe máy · C2B Không liên lạc được · C2C Bận gọi lại sau |
| C3 | Không có nhu cầu | C3A Không có nhu cầu · C3B Chưa có nhu cầu ở thời điểm hiện tại · C3C Đang học ở nơi khác · C3D Không phù hợp về sản phẩm · C3E Không phù hợp về giá · C3F Không phù hợp về độ tuổi · C3G Không phù hợp về địa điểm · C3H Không nghe máy nhiều lần |
| C4 | Khách hàng tiềm năng | C4A Cần gửi thêm thông tin · C4B Cần trao đổi thêm · C4C Đủ điều kiện tạo cơ hội · C4D Tạo cơ hội thành công (hệ thống tự gắn) |

Không có C3K.

### 1.3 Giai đoạn cơ hội (chỉ đi tới)

**Chốt 12/10:** tên giai đoạn con ở 1.2, 1.3 lấy theo tên đã nạp trong repo. Chỉ đổi hai chỗ ở bước 4: C4C, C4D dùng chữ "cơ hội" thay cho "opp" (bảng 1.2 đã ghi tên mới); L5B thành "Đã xếp lịch test" (bảng 1.3 đã ghi tên mới).
| Mã | Tên | Nhóm con |
|---|---|---|
| L1 | Khách hàng mới | (không có) |
| L2 | Chưa liên hệ được | L2A Không nghe máy · L2B Không liên lạc được · L2C Bận gọi lại sau |
| L3 | Không có nhu cầu | L3A Không có nhu cầu · L3B Chưa có nhu cầu ở thời điểm hiện tại · L3C Đang học ở nơi khác · L3D Không phù hợp về sản phẩm · L3E Không phù hợp về giá · L3F Không phù hợp về độ tuổi · L3G Không phù hợp về địa điểm · L3H Không nghe máy nhiều lần |
| L4 | Khách hàng tiềm năng | L4A Tiềm năng, cần gửi thêm thông tin · L4B Tiềm năng, cần tư vấn thêm · L4C Tiềm năng, cần tham khảo ý kiến · L4D Tiềm năng, cần gọi lại vào dịp khác · **(04/11)** L4E Tiềm năng, cần tư vấn thêm về chương trình · L4F Tiềm năng, cần trao đổi thêm về chi phí · L4G Tiềm năng, cần xử lý về địa điểm học · L4H Tiềm năng, cần trao đổi thêm về lịch học |
| L5 | Đồng ý tham gia test | L5A Đồng ý tham gia test · L5B Đồng ý tham gia test, đã xếp lớp thành công **(04/11, tên theo Config; nghĩa giữ: đã xếp lịch test)** · ~~L5P Đã làm bài, chờ giáo viên chấm~~ **(04/11: Ngừng, phiếu chờ chấm đưa cơ hội lên L6A)** · L5C Huỷ test, không liên hệ được · L5D Huỷ test, PH bận không đưa đón được · L5E Huỷ test, con bận không tham gia được · L5F Huỷ test, con không muốn tham gia · L5G Huỷ test, con đang ôn thi · L5H Huỷ test, con ốm · L5I Huỷ test, gia đình đi du lịch · L5K Huỷ test, thời tiết không thuận lợi · L5N Huỷ test, con đang ở quê · L5M Huỷ test, lý do khác · L5O Huỷ test nhiều lần · ~~L5Q Huỷ test, trung tâm không xếp được lịch~~ **(04/11: Ngừng; lý do huỷ "Trung tâm không xếp được lịch test" nối L5M)** |
| L6 | Đã tham gia test | **(04/11, theo Config mới; L6 chỉ do hệ thống chuyển, R-CRM-13)** L6A Đã tham gia test, chưa có kết quả test (hệ thống) · L6B Đã tham gia test, có kết quả test, cần phân loại (hệ thống) · L6C … học xuất sắc · L6D … học tốt · L6E … học khá · L6F … học trung bình · L6G … học yếu (L6C đến L6G chọn tay) |
| L7 | Tư vấn | L7A Cần đặt lịch tư vấn · L7B Đã tư vấn, khách hàng tiềm năng · L7C Đã tư vấn, dự thu · L7D Đã tư vấn, cần trao đổi thêm · L7E Đã tư vấn, PH cân nhắc học phí · L7F Đã tư vấn, PH cân nhắc chương trình học · L7G Đã tư vấn, PH cân nhắc thời gian học · L7H Đã tư vấn, PH cân nhắc địa điểm học · L7I Đã tư vấn, PH cân nhắc hình thức học · L7K Đã tư vấn, PH cần trao đổi với người thân · L7L Đã tư vấn, PH cần trao đổi với con · **(04/11)** L7M Đã tư vấn, PH từ chối về học phí · L7N … về chương trình học · L7O … về thời gian học · L7P … về hình thức học · L7Q … về địa điểm học · L7R Đã tư vấn, PH không có nhu cầu nữa · L7S Đã tư vấn, con không muốn học |
| L8 | Đăng ký học | L8A Chưa lên đơn · L8B Đã lên đơn, chờ duyệt · L8C Đơn đã duyệt. **(05/12, anh Trường chốt; migration 789)** Hệ thống đặt theo tiến độ đơn hàng, không chọn tay, không xét tiền (R-CRM-16, 17); thay nhãn cũ «PH đặt cọc / PH thanh toán chia để trả / PH hoàn thành 100% học phí». Danh mục tái tục (UPSALE_SUBSTAGE) không đổi |


### 1.4 Giai đoạn phiếu tái tục

**(28/11 và 29/11, anh Trường chốt theo bảng Config; thay bảng cũ; migration 713)** Mọi giai đoạn đều có giai đoạn con. Phiếu **kết thúc** khi ở L5 (mọi giai đoạn con) hoặc L8C; còn lại là đang mở.

| Mã | Tên | Giai đoạn con |
|---|---|---|
| L1 | Chờ tái tục | L1A Hệ thống sinh tự động · L1B Tạo thủ công · L1C Đã tiếp nhận, chờ xếp lịch gọi |
| L2 | Tổng hợp thông tin | L2A Chờ nhận xét của giáo viên · L2B Chờ kết quả kiểm tra định kỳ · L2C Chờ xác nhận lộ trình tiếp theo · L2D Đã đủ thông tin, sẵn sàng tư vấn |
| L3 | Chưa liên hệ được | L3A Không nghe máy · L3B Máy bận, hẹn gọi lại · L3C Sai số điện thoại · L3D Đã nhắn tin, chờ phản hồi · L3E Quá 3 lần không liên hệ được |
| L4 | Đang tư vấn | L4A Phụ huynh đang cân nhắc · L4B Chờ phụ huynh họp gia đình · L4C Đang thương lượng học phí · L4D Vướng lịch học, cần đổi khung giờ · L4E Hẹn gặp trực tiếp tại cơ sở |
| L5 | Không tái tục (kết thúc) | L5A Học phí vượt khả năng · L5B Không sắp xếp được lịch · L5C Chuyển nơi ở, chuyển trường · L5D Không hài lòng chất lượng · L5E Đã đạt mục tiêu, không học tiếp · L5F Chuyển sang trung tâm khác · L5G Lý do khác |
| L6 | Tiềm năng tái tục | L6A Đồng ý học tiếp, chưa chốt gói · L6B Muốn đổi môn hoặc đổi lớp · L6C Muốn học thêm bổ trợ · L6D Hẹn tái tục vào kỳ sau |
| L7 | Dự thu | L7A Đã gửi báo giá · L7B Đã chốt gói, hẹn ngày đóng · L7C Quá hẹn đóng, cần nhắc lại |
| L8 | Hoàn thành tái tục | **Hệ thống tự đặt theo tiến độ đơn:** L8A Chờ lên đơn · L8B Đã lên đơn, chờ duyệt · L8C Đơn đã duyệt (kết thúc) |

L8 của phiếu tái tục chỉ theo tiến độ đơn, không theo tiền; L8 của cơ hội (mục 1.3) giữ nguyên theo tiền.

## 2. Tham số Cài đặt

**Ghi đè theo cơ sở:**
- **Có:** cơ sở được đặt giá trị riêng; trống thì dùng giá trị chung.
- **Không:** một giá trị cho toàn hệ thống. Các tham số về tiền, giá, chiết khấu và đăng nhập luôn là "Không", vì giá và chính sách như nhau ở mọi cơ sở.

| Nhóm | Tham số | Mặc định | Khoảng cho phép | Ghi đè theo cơ sở |
|---|---|---|---|---|
| Bán hàng | Hạn hiệu lực báo giá | 14 ngày | 1–90 | Không |
| Bán hàng | Tiền cọc tối thiểu để ghi danh | 1.000.000 đ | 0–100.000.000 | Không |
| Bán hàng | Trần chiết khấu tổng (gồm giờ tặng) | 20% | 0–100% | Không |
| Bán hàng | Ưu đãi linh hoạt tối đa mỗi dòng | 5% | 0–20% | Không |
| Bán hàng | Phí xử lý hoàn phí | 10% | 0–100% | Không |
| Ghi danh | Thời hạn gói (chỉ dự báo) | 6 tháng | 1–24 | Không |
| Ghi danh | Bảo lưu tối đa mỗi lần | 6 tháng | 1–24 | Không |
| Ghi danh | Cho học trước tối đa | 2 buổi | 0–10 | Có |
| Ghi danh | Khối tách Đại, Hình | 7 | 2–12 | Không |
| Tái tục | Ngưỡng giờ còn | 10 giờ | 0–100 | Có |
| Tái tục | Ngưỡng ngày hết giờ dự kiến | 30 ngày | 0–180 | Có |
| Tái tục | Số buổi vắng gắn cờ rủi ro | 3 buổi | 1–20 | Có |
| Tái tục | Khoảng thời gian đếm buổi vắng (mới) | 30 ngày gần nhất | 7–180 | Có |
| Buổi học | Tự chốt danh sách: chu kỳ quét | 30 phút | 0–240 | Không |
| Buổi học | Tự chốt danh sách: các buổi bắt đầu trong | 2 giờ tới | 1–24 | Có |
| Buổi học | Học thử tối đa mỗi cơ hội (mới) | 2 buổi | 0–5 | Có |
| Lớp | Số tuần lặp tối đa của khung giờ (mới, 17/10) | 4 tuần | 1–8 | Không |
| Giáo viên | Hạn hoàn tất buổi | 8 giờ | 1–72 | Không |
| CSKH | SLA phản hồi, xử lý (từng loại, mức độ) | Theo R-CS-08 | Phản hồi 1–168 giờ; xử lý xong 1–30 ngày (hoàn tiền 1–60 ngày) | Không |
| CSKH | Mở lại khiếu nại trong | 7 ngày | 0–90 | Không |
| CSKH | Hạn phụ huynh xác nhận phương án (mới) | 3 ngày | 1–14 | Không |
| Đăng nhập | Số lần sai trước khi tạm khoá | 10 lần | 3–50 | Không |
| Đăng nhập | Thời gian tạm khoá | 15 phút | 1–1.440 | Không |
| Đăng nhập | Tự đăng xuất nhân viên | 60 phút | 5–1.440 | Không |
| Đăng nhập | Tự đăng xuất giáo viên, trợ giảng | 7 ngày | 5 phút–14 ngày (lưu bằng phút: 5–20.160; màn Cài đặt hiện theo ngày) | Không |
| Đăng nhập | Tự đăng xuất học sinh | 7 ngày | 5 phút–14 ngày (lưu bằng phút: 5–20.160; màn Cài đặt hiện theo ngày) | Không |

**Chốt 12/10:** khoảng cho phép lấy theo cơ sở dữ liệu đã có (bảng trên đã sửa cho khớp); ba tham số "(mới)" dùng khoảng ghi ở đây. Cột "Ghi đè theo cơ sở" theo bảng này, cơ sở dữ liệu sửa theo ở bước 4. "Tự chốt danh sách: chu kỳ quét" là tham số `session_autoclose_before_minutes`: tên hiển thị và mô tả trong cơ sở dữ liệu đang ghi "trước giờ học", sửa cho đúng nghĩa ở bước 4.


## 3. Danh mục và tham số theo quyết định 04/11/2026 (Đ286; luật ở `04` mục 14)

Thêm vào các mục trên khi viết migration; chỗ [CHỜ] chưa làm.

| Loại | Mục | Chi tiết | Trạng thái |
|---|---|---|---|
| Danh mục | Nhóm con cơ hội | L4 có L4A đến L4H (L4E đến L4H người dùng chọn); L7 có L7A đến L7S (L7M đến L7S người dùng chọn). Tên theo bảng `02.Stage` của file Config mới anh đặt vào `_inbox/` | [CHỜ] làm ở PR T3 khi đối chiếu Config mới (cả L5Q, L6G) |
| Danh mục | Lý do bỏ qua test (33) | BQ1 đến BQ5; BQ5 bắt buộc ghi chú | [CHỐT] |
| Danh mục | Vai trò | Thêm MARKETER, MARKETING_MANAGER, MARKETING (quyền như SALES, phạm vi tất cả cơ sở; anh chỉnh sau); không tạo OPERATIONS | [CHỐT]; đã làm ở migration 064 |
| Danh mục | Loại buổi | Danh mục có sẵn thêm Kiểm tra (trừ quỹ chính); mỗi loại gắn một form nhận xét | [CHỜ] danh sách loại cuối |
| Danh mục | Tiêu chí nhận xét buổi | 9 tiêu chí, thang 1 đến 5, 3 nhóm; nạp thành dữ liệu | [CHỐT]; [CHỜ] đối chiếu R-GV-01 |
| Danh mục | Nhóm ticket Aftersale | Đề nghị, Khiếu nại, Ticket giáo viên; hai cấp nhóm, nhóm con; mức độ Khẩn, Cao, Thường, Thấp | [CHỐT] loại; [CHỐT 29/11] danh mục ticket giáo viên (`04` R-GV-24) |
| Tham số | Điểm tối đa mặc định của buổi kiểm tra | 10 | [CHỐT] (tên tham số đề xuất khi viết migration) |
| Tham số | Hạn hoàn tất buổi | 8 giờ, `teacher_session_complete_hours` (đã có) | [CHỐT] |
| Tham số | Hoàn thành buổi cần nhận xét hoặc điểm | Bật (`session_done_requires_review`, Bật/Tắt) | [CHỐT; anh OK ĐƯA VÀO LUẬT 10/11, Q-198] |
| Tham số | Chu kỳ tự Hoàn thành buổi | 15 phút (khoảng 5 đến 60), `session_autocomplete_minutes`; lịch pg_cron đăng ký bằng `app.sync_session_cron()` | [CHỐT; anh OK ĐƯA VÀO LUẬT 10/11, Q-180] |
| Tham số | Ngày chốt số dư đầu kỳ | 2026-11-17, `opening_balance_date` (chữ yyyy-mm-dd, chỉ Admin sửa, ghi lịch sử) | [CHỐT; anh OK ĐƯA VÀO LUẬT 10/11, Q-200] |
| Tham số | Mức "Sắp quá hạn" của ticket | còn dưới 25% thời gian | [CHỐT] |
| Tham số | Số ngày ticket đã xử lý chưa đóng vào bộ lọc "Chờ đóng" | 3 ngày | [CHỐT] |
| Tham số | Hạn phản hồi đầu, hạn xử lý ticket | theo loại, mức độ, nhóm con; mọi con số là tham số | [CHỐT]; [CHỜ] bảng số |
| Tham số | Số ngày "Hết hạn" (nhãn) của đơn, báo giá | 14 ngày từ lúc Gửi (`quotation_validity_days` đã có cho báo giá) | [CHỐT] |
| Tham số | Ngày chốt giờ học | 17/11/2026 | [CHỐT] |
| Dữ liệu | Số giờ gói 6 tháng của 12 sản phẩm; giá online TOAN-V12-TH1, TOAN-BN-TH1 | anh báo sau | [CHỜ] |

## Ghi nhận liên hệ và cờ hồ sơ (Chat chốt 27/11/2026; R-CRM-43)

| Loại | Tên | Giá trị mặc định | Trạng thái |
|---|---|---|---|
| Danh mục mở | Kênh liên hệ (`CONTACT_CHANNEL`) | Gọi điện, Zalo, Gặp trực tiếp, Khác | [CHỐT] |
| Danh mục mở | Kết quả liên hệ (`CONTACT_RESULT`) | Nghe máy, đã trao đổi; Không nghe máy; Hẹn gọi lại; Từ chối | [CHỐT] |
| Tham số | Số ngày không liên hệ thì cờ «Lâu chưa liên hệ» | 30 ngày, Admin chỉnh được (khai báo ở migration 695, cùng cờ) | [CHỐT] |
| Tham số | Số buổi vắng liên tiếp thì cờ «Vắng liên tiếp» | 3 buổi, Admin chỉnh được (khai báo ở migration 695, cùng cờ) | [CHỐT] |
| Tham số | Số ngày tính chuyên cần trên hồ sơ học sinh và cờ «Thiếu nhận xét» (`attendance_rate_window_days`) | 30 ngày (khung KH05 ghi «30 ngày gần nhất»), Admin chỉnh được | Code đề xuất, chờ Chat duyệt |
| Tham số | Mức gắn bó: điểm mỗi cờ (`engagement_points_*`, 6 tham số) | Vắng liên tiếp 2, Nợ quá hạn 2, bốn cờ còn lại 1; 0–10, ghi đè theo cơ sở (R-CRM-44) | [CHỐT] |
| Tham số | Mức gắn bó: tính hay không từng cờ (`engagement_count_*`, 6 công tắc) | Tính cả sáu | [CHỐT] |
| Tham số | Mức gắn bó: ngưỡng «Cần chú ý», «Nguy cơ» (`engagement_warn_score`, `engagement_risk_score`) | 1 và 3 điểm | [CHỐT] |
| Tham số | Huỷ lead hàng loạt: tối đa mỗi lần của người có phạm vi cơ sở (`lead_cancel_bulk_max`) | 100 lead; 1–500, ghi đè theo cơ sở (R-CRM-45) | [CHỐT] |

## Hộp thoại Cổng Giáo viên GV2-01 (canvas v10; Chat chốt 30/11/2026 16:00; migration 757)

| Loại | Tên | Giá trị mặc định | Trạng thái |
|---|---|---|---|
| Danh mục mở | Lý do sửa sau Hoàn thành (`SESSION_EDIT_REASON`), dùng chung Sửa nhận xét và Sửa điểm danh | Chấm nhầm mức tiêu chí; Nhận xét có lỗi chữ hoặc sai tên; Nhập nhầm em; Khác | [CHỐT] |
| Nhóm con ticket giáo viên | Báo vận hành (`GV_10_07`, nhóm Buổi học): mức Cao, chưa gán đội (CSKH, Quản lý cơ sở, Admin cùng thấy; ai nhận thì giao cho mình) | Ẩn ở form tạo ticket GV-14, chỉ gửi từ màn Buổi dạy | [CHỐT] |
| Tham số | Hạn xử lý báo vận hành (`ops_report_resolve_hours`, QT-09, ghi đè theo cơ sở) | 1 giờ | [CHỐT] |
