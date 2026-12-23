# Aftersale: phiếu nghiệp vụ, lát A1 (Code B, 16/11/2026, migration 226)

> Cập nhật sau lát A1: xem `aftersale-phieu-cs.md` (danh sách phiếu, khoá ticket, Bảo lưu, Chuyển lớp, Hoàn học phí, siết cấp duyệt).
Luật: `docs/spec/de-xuat-luat-aftersale.md` AS-03, AS-10, AS-13; R-V2-24, R-CS-07. Giao diện (CSN-05, CSN-06) chưa làm: lát này chỉ có DB và hàm.

## Bảng
| Bảng | Việc |
|---|---|
| `app.ticket_task` | Phiếu nghiệp vụ gắn ticket: mã `PNV-<CS>-<YYMM>-<STT>`, loại, trạng thái (Nháp, Chờ duyệt, Đã duyệt, Đã thực hiện, Từ chối, Đã huỷ), lý do, dữ liệu, kết quả, các cấp duyệt chụp lúc tạo. Mỗi ticket một phiếu đang mở (chỉ mục duy nhất). |
| `app.ticket_task_event` | Nhật ký phiếu, chỉ thêm dòng. |
| `app.ticket_task_rule` | Cấu hình: số cấp duyệt từng loại phiếu (R-CS-07): bốn loại không tiền một cấp quản lý cơ sở; Dừng học, Hoàn học phí, Chuyển phí thêm cấp kế toán. |
| `app.ticket_task_field` | Cấu hình: trường hồ sơ sửa được bằng phiếu Cập nhật hồ sơ (phụ huynh: họ tên, địa chỉ, người thân; học sinh: trường, loại trường, khối, mục tiêu, giới tính). SĐT, mã, cơ sở tiếp nhận không nằm ở đây (danh tính hồ sơ, R-CRM-28). |

## Hàm (đều kiểm công tắc AFTERSALE, đang tắt mặc định)
- `app.create_ticket_task(ticket, loại, lý do, dữ liệu)`: Ticket · Sửa; nhóm con của ticket phải dùng đúng loại phiếu (R-V2-24); kiểm sớm dữ liệu Cập nhật hồ sơ.
- `app.submit_ticket_task(id)`: Nháp → Chờ duyệt (cấp 1).
- `app.approve_ticket_task(id, ghi chú)`: duyệt một cấp; hết cấp thì Đã duyệt. Cấp quản lý cơ sở: Ticket · Duyệt ở cơ sở; cấp kế toán: vai trò kế toán. **Người tạo không tự duyệt** (kể cả Admin).
- `app.reject_ticket_task(id, lý do)`: Chờ duyệt → Từ chối, bắt buộc lý do.
- `app.execute_ticket_task(id)`: Đã duyệt → Đã thực hiện. **Lát này chỉ thực hiện được Cập nhật hồ sơ**; sáu loại còn lại báo `HMT_PHIEU_CHUA_LAM`. Giá trị trước và sau ghi vào kết quả phiếu.
- `app.cancel_ticket_task(id, lý do)`: huỷ phiếu chưa thực hiện, bắt buộc lý do.
- Phiếu Đã thực hiện hoặc Từ chối thì **ticket có nghiệp vụ tự sang Đã xử lý** (AS-03); người phụ trách đóng tay. Huỷ phiếu không đổi trạng thái ticket.

## Quyết định tự chọn (phương án an toàn; Chat xác nhận hoặc đổi)
1. Người tạo phiếu không tự duyệt phiếu của mình (kể cả Admin).
2. Cập nhật hồ sơ: duyệt một cấp, quản lý cơ sở.
3. Danh sách trường sửa được là cấu hình (bảng), mặc định như trên; không có SĐT.
4. Chưa có: phiếu Chuyển cơ sở (cả hai quản lý), giao diện CSN-05/06, các loại phiếu khác (chờ luật và bản ghi của cụm Ghi danh: PR chuyển lớp, bảo lưu của Code D).

## Huỷ ticket thì phiếu nghiệp vụ huỷ theo (migration 953, Soi UX CSKH 22/12)
- `app.change_ticket_status` (bản mig 157) sang Đã huỷ thì gọi `app.cancel_ticket_open_tasks(ticket, lý do)`: mọi phiếu Nháp, Chờ duyệt, Đã duyệt của ticket chuyển Đã huỷ, lý do «Huỷ theo ticket: …», ghi nhật ký phiếu. Cùng giao dịch với huỷ ticket.
- Phiếu đã huỷ thì duyệt, thực hiện bị chặn bởi luật có sẵn (`HMT_PHIEU_TRANG_THAI_SAI`).
- Dữ liệu cũ: ticket đã huỷ còn phiếu mở thì phiếu được huỷ theo trong migration.
- Hộp «Huỷ ticket» (và «Khách huỷ ticket») nêu số phiếu nghiệp vụ chưa thực hiện sẽ huỷ theo.
- Kiểm thử: `supabase/tests/database/953_huy_ticket_huy_phieu.test.sql`, Vitest `statusDialog.test.ts`.

## Mig 1035 (thay 988): hộp thoại ticket và phiếu (Soi UX CSKH, 22/12/2026)
- `app.get_task_form_options` (chép bản 663): mỗi lớp mới thêm `grade_code`, `schedule_text`, `teacher_names` (số chỗ `seats_left` đã có). Hộp Tạo phiếu ghi «Mã · lịch · giáo viên · còn N chỗ».
- `app.ticket_reclass_due(ticket, loại, mức độ, nhóm con)` (hàm trong): công thức hạn khi phân loại lại (AS-07), tách từ `app.reclassify_ticket` (chép bản 765, chỉ thay đoạn tính hạn). `app.preview_ticket_reclass_due(id, loại, nhóm con, mức độ)`: hạn mới nếu lưu, cùng công thức; lựa chọn chưa hợp lệ trả null. Quyền: TICKET · Sửa của cơ sở ticket.
- `app.list_complaint_subjects(ticket)`: người bị khiếu nại = mọi nhân sự đang hoạt động của cơ sở ticket (đúng điều kiện `assert_staff_in_branch` khi lưu), kèm vai trò; giáo viên dạy lớp của học sinh xếp trước (`teaches_student`).
- `app.list_ticket_assignees` (chép bản 865) thêm `role_codes`. Danh mục TICKET_TEAM có `extra.roles` (sửa ở Danh mục): CSKH, Đào tạo → CSKH; Kế toán → ACCOUNTANT; Quản lý cơ sở → BRANCH_MANAGER. Hộp Giao ticket lọc người theo vai trò của đội; đội chưa khai thì không lọc.
- Kiểm thử: `1035_cskh_hop_thoai_ticket_phieu`.

## Mig 982: phiếu Cập nhật hồ sơ chụp giá trị cũ lúc tạo (Soi UX CSKH, 22/12/2026)
- Trigger `ticket_task_chup_ho_so_cu` (before insert / update of payload trên `app.ticket_task`) gọi `app.ticket_task_snapshot_profile()` (hàm trong, thu quyền gọi thẳng): phiếu `CAP_NHAT_HO_SO` còn Nháp hoặc Chờ duyệt được ghi `payload.before` = giá trị hiện tại của ĐÚNG các khoá trong `payload.changes` (cùng danh sách trường với hàm thực hiện).
- Chạy sau `ticket_task_check_scope` (thứ tự tên trigger) nên không đọc hồ sơ ngoài phạm vi.
- Thực hiện phiếu không đổi: vẫn ghi `result.before` thật lúc áp. Trang phiếu hiện `result.before` nếu đã thực hiện, chưa thì `payload.before`; phiếu tạo trước 982 ghi «Không ghi lại».
- Kiểm thử: `982_phieu_cap_nhat_ho_so_chup_gia_tri_cu`.
