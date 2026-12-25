# CHUNG-12 Trung tâm thông báo (không migration)

Chuông ở thanh trên CRM (`src/layout/NotificationBell.tsx`). Đọc bảng `app.notification` bằng quyền người gọi: mỗi người chỉ thấy thông báo của mình (chính sách `notification_read_own`). Số chưa đọc đếm bằng `head count` theo chỉ mục `notification_unread_idx`, làm mới mỗi phút; danh sách mới nhất trước, giới hạn theo `list_page_size_default`.

- Bấm một thông báo: gọi `app.mark_notifications_read(p_id)` rồi mở bản ghi nếu loại bản ghi có màn (`notificationPath`).
- «Đánh dấu tất cả đã đọc»: `app.mark_notifications_read(p_all => true)`.
- Chuông chỉ HIỂN THỊ. Các phân hệ muốn báo (SLA, quá hạn, chờ duyệt…) tạo thông báo qua hàm nghiệp vụ của mình và khai loại trong danh mục `NOTIFICATION_KIND`.

## Chuông thông báo, phần máy chủ (mig 1106, Q-197 anh OK 25/12)

Giao diện (Cấu hình › Thông báo, ô nổi, tiếng, bánh răng cá nhân) làm ở PR sau, chờ khung Design. Kịch bản: `HOP-THU/KICH-BAN/CHUONG-THONG-BAO.md`.

### Bảng
- `app.notification` thêm `ref_key` (khoá chống trùng của loại tự sinh, chỉ mục duy nhất `notification_ref_key_uq`) và `ref_kind` (loại bản ghi để giao diện mở đúng màn khi `entity_type` không có trong `note_target`: TICKET, HOAN_PHI, DUNG_HOC, BAO_LUU, CHUYEN_LOP, PHIEU_NGHIEP_VU, YEU_CAU_BUOI, LICH_HEN, DON_HANG, PHIEU_THU, LOP).
- `app.notification_kind_config`: mỗi loại một dòng: đang bật, vai nhận, luật người nhận (cố định), kêu, mã tiếng (danh mục `NOTIFICATION_SOUND`), bắt buộc. Ai đăng nhập đủ bước đọc; sửa qua hàm; ghi nhật ký (trigger chuẩn).
- `app.notification_pref`: âm lượng, tắt tiếng tới lúc nào của từng người. Đọc của mình (RLS); sửa qua hàm.
- `app.notification_generate_state`: mốc lần cuối chuông tự sinh cho từng người. Bảng kỹ thuật, không ghi nhật ký, không ai đọc thẳng.

### Hàm
| Hàm | Ai gọi | Làm gì |
|---|---|---|
| `app.notify(loại, người nhận[], tiêu đề, loại bản ghi, id, người làm, khoá phụ, ghi chú, ref_kind)` | chỉ hàm nghiệp vụ, trigger | MỘT chỗ tạo thông báo. Bỏ khi đang nạp, dữ liệu mẫu (`app.notify_suppressed`); bỏ loại đang tắt, tài khoản khoá, chính người thao tác; chống trùng (cùng loại + bản ghi + người còn chưa đọc; loại có khoá phụ: mỗi khoá một lần); che chuỗi số dài trong tiêu đề; lỗi chỉ ghi WARNING, không làm hỏng nghiệp vụ gốc. |
| `app.notify_suppressed()` | chỉ `app.notify` | Đúng khi cờ phiên `hmt.migration`, `hmt.import_run`, `hmt.import_gate`, `hmt.demo_sales`, `hmt.no_notify` bật, hoặc ngăn gọi có hàm `app.import_*` / `app.demo_*`. |
| `app.notify_role_users(loại, cơ sở)` | chỉ hàm thông báo | Người có «Vai nhận» của loại ở cơ sở (cơ sở chính hoặc thành viên Bật), không khoá. |
| `app.notification_poll(mốc)` | ai đăng nhập đủ bước | Hàm đọc của chuông (khoảng 30 giây một lần): tự sinh phần của chính mình (cách nhau `notification_generate_interval_seconds`), trả thông báo mới hơn mốc (tối đa `notification_poll_max_rows`), số chưa đọc, có kêu, mã tiếng, âm lượng, tắt tiếng. |
| `app.notification_generate_mine()` | chỉ `app.notification_poll` | Sinh CHO_DUYET từ `app.my_approval_items()` (đúng cấp, đúng cơ sở; rời danh sách thì tự đánh dấu đã đọc), LICH_HEN_SAP_TOI, TICKET_SAP_QUA_HAN. |
| `app.notification_kind_configs()` | ai đăng nhập đủ bước | Bảng cấu hình có tên loại, tên vai, tên tiếng, người sửa cuối. |
| `app.save_notification_kind_config(loại, bật, vai nhận[], kêu, tiếng, bắt buộc)` | ADMIN · Sửa | Loại bắt buộc không tắt được; đặt bắt buộc cho loại đang tắt bị chặn; bắt buộc để trống thì giữ như cũ; vai nhận chỉ đổi ở loại báo theo vai. |
| `app.save_notification_pref(âm lượng, tắt tiếng tới)` | chính mình | Âm lượng 0–100; tắt tiếng phải tới giờ sau bây giờ. Tắt tiếng chỉ tắt âm, loại bắt buộc vẫn kêu. |

### Loại, điểm tạo, người nhận
| Loại | Tạo ở | Người nhận | Kêu mặc định |
|---|---|---|---|
| CO_HOI_MOI | trigger thêm `app.opportunity` | người phụ trách khi người khác tạo; người phụ trách bị khoá, hoặc tự tạo mà không mang vai nhận ở cơ sở (Marketing, Hội sở nhập hộ) thì vai nhận của cơ sở (Trưởng cơ sở, Tuyển sinh); tư vấn cơ sở tự tạo cho mình thì không báo | có |
| GIAO_CO_HOI, GIAO_LEAD | trigger đổi `owner_id` của cơ hội, lead | người mới phụ trách | có |
| GIAO_TICKET | trigger thêm hoặc đổi `assignee_id` của ticket | người được giao | có |
| TICKET_MOI | trigger thêm `app.ticket` | vai nhận của cơ sở (CSKH) | có |
| PH_KHONG_DONG_Y | `app.ph_reject_proposal` | vai nhận của cơ sở (Trưởng cơ sở) | có |
| CHO_DUYET | chuông tự sinh | người duyệt cấp hiện tại | có |
| LICH_HEN_SAP_TOI | chuông tự sinh, trước `notification_appointment_before_minutes` phút; gắn cơ hội, lead, học sinh hoặc phụ huynh của lịch | người phụ trách lịch hẹn | có |
| KET_QUA_DUYET | trigger đơn hàng, phiếu thu, hoàn phí, dừng học, bảo lưu, chuyển lớp, yêu cầu buổi, phiếu nghiệp vụ rời trạng thái chờ | người tạo | không |
| PHIEU_DA_DUYET | trigger phiếu nghiệp vụ Đã duyệt (mig 804) | người tạo | không |
| MENTION | `app.add_note_mentioning` | người được nhắc | không |
| TICKET_SAP_QUA_HAN | chuông tự sinh, trước `notification_ticket_due_soon_hours` giờ | người được giao | không |
| NHAC_HOAN_TAT_BUOI | `app.remind_teacher_session` | giáo viên | không |

«Bắt buộc» (mặc định Không ở mọi loại, Chat 13:41): vẫn kêu khi nhân viên đang tắt tiếng tạm thời; Quản trị không tắt được loại bắt buộc. Vai nhận chỉ sửa ở loại gửi theo vai: Cơ hội mới (khi người phụ trách bị khoá), Ticket mới, PH không đồng ý.

Nạp dữ liệu cũ, dữ liệu mẫu không tạo thông báo. Lịch theo giờ không dùng pg_cron (bản chính có thể chưa bật): chuông của người nhận tự sinh khi đang mở trình duyệt.

## Mig 1114: chuông của phiếu theo ghi danh mở hồ sơ ghi danh (Chat 17:29 25/12, cách a)

CHO_DUYET và KET_QUA_DUYET của phiếu Hoàn phí, Dừng học, Bảo lưu, Chuyển lớp mở hồ sơ ghi danh, giống màn «Việc chờ tôi duyệt».

- **Bản ghi gắn kèm:** `entity_type` = `ENROLLMENT`, `entity_id` = ghi danh của phiếu. `ref_kind` giữ `HOAN_PHI`, `DUNG_HOC`, `BAO_LUU`, `CHUYEN_LOP`.
- **Khoá chống trùng (`ref_key`) giữ id phiếu**, để hai phiếu của cùng một ghi danh vẫn ra hai thông báo:
  - CHO_DUYET: `<loại>:<cấp>:<id phiếu>`.
  - KET_QUA_DUYET: `<tình trạng>:<id phiếu>:<thời điểm>`.
- **Người nhận không có quyền Ghi danh · Xem** vẫn nhận thông báo nhưng chỉ có tiêu đề: `app.notification_poll` và `app.list_my_notifications` trả `entity_type` và `entity_id` trống cho dòng `ENROLLMENT`.
- **Hàm mới** `app.notification_enrollment_of(ref_kind, id phiếu)`: trả ghi danh của phiếu, loại khác trả null. Chỉ hàm tạo thông báo gọi; đã thu quyền gọi của mọi vai.
- **Loại khác không đổi:** đơn hàng, phiếu thu, lớp, yêu cầu buổi, phiếu nghiệp vụ giữ như 1106.
- **Thông báo cũ:** CHO_DUYET cũ chưa đọc của bốn loại này tự thành đã đọc ở lượt sinh kế tiếp và được thay bằng dòng theo khoá mới, nên người duyệt nghe chuông thêm một lần. KET_QUA_DUYET cũ giữ nguyên.
- **Hàm dọn dữ liệu thử** (`purge_pred_set`, mig 962) chọn thông báo theo `entity_type` có trong `note_target`. Dòng mới mang `ENROLLMENT` nên được dọn theo ghi danh.
- **Kiểm thử:** `supabase/tests/database/1114_chuong_phieu_mo_ghi_danh.test.sql`.
