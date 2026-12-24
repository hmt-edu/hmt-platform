# Bảo lưu ghi danh (migration 215)

Code D, 16/11/2026. Luật: R-GD-09, R-CS-02, R-CS-03, R-CS-07, R-V2-24. Chưa có giao diện (PR sau). Dừng học (R-GD-16) làm cùng hoàn phí ở PR riêng.

Công tắc `BAO_LUU` theo cơ sở, **mặc định TẮT**. Bản ghi `app.enrollment_hold`: `NHAP` → `CHO_DUYET` → `DANG_BAO_LUU` → `KET_THUC`; nhánh `TU_CHOI` (bắt buộc lý do), `HUY`. Loại: `MOI` (bảo lưu mới) và `GIA_HAN` (nối tiếp bản đang chạy). Lý do là danh mục `HOLD_REASON` (mở).

| Hàm                                                                  | Ai                                                  | Luật           |
| -------------------------------------------------------------------- | --------------------------------------------------- | -------------- |
| `create_enrollment_hold(ghi danh, số tháng, lý do, ghi chú, ticket, bản gia hạn)` | Ghi danh · Sửa                         | R-GD-09        |
| `submit_enrollment_hold(id)`, `cancel_enrollment_hold(id)`           | Ghi danh · Sửa                                      | R-V2-24        |
| `approve_enrollment_hold(id)`, `reject_enrollment_hold(id, lý do)`   | Ghi danh · Duyệt; người tạo không tự duyệt (trừ Admin) | R-CS-07    |
| `end_enrollment_hold(id)`                                            | Ghi danh · Duyệt: học lại sớm hoặc tới hạn          | R-CS-03        |
| `end_expired_enrollment_holds()`                                     | Nội bộ, **chưa đăng ký lịch pg_cron** (chờ anh duyệt) | R-GD-09      |

- Duyệt xong bảo lưu **bắt đầu ngay** (ngày duyệt, giờ Việt Nam): ghi danh sang Bảo lưu, giờ còn lại giữ nguyên (không đụng sổ giờ). Hết hạn = ngày bắt đầu + số tháng.
- Một lần không quá `reservation_max_months` (mặc định 6, đọc theo cơ sở). Gia hạn là bản mới nối tiếp từ ngày hết hạn của bản đang chạy, cũng không quá mức đó mỗi lần.
- Bảo lưu loại em khỏi danh sách buổi: đã có sẵn trong `build_session_roster` (loại ghi danh `BAO_LUU`).
- Kết thúc (học lại sớm hoặc hết hạn) trả ghi danh về tình trạng trước bảo lưu (Đã xếp lớp hoặc Đang học).

Chưa làm: dừng sinh phiếu tái tục khi bảo lưu (R-GD-13: chưa có bảng phiếu tái tục), khoá ngoại tới ticket (#18), giao diện.

## Cập nhật (migration 234)

`apply_enrollment_hold(...)`: hàm nội bộ cho phiếu nghiệp vụ Aftersale, tạo bản ghi bảo lưu (mới hoặc gia hạn) ở trạng thái Đang bảo lưu, bắt đầu ngay (không duyệt lần hai). Xem `ap-dung-phieu-cho-code-b.md`.

## Gia hạn bảo lưu từ phiếu (C30, migration 423, CSN-06b)

`get_task_form_options` trả thêm ghi danh đang Bảo lưu và khoá `holds` (bảo lưu đang chạy: id, ghi danh, từ ngày, đến ngày). Hộp thoại tạo phiếu Bảo lưu có ô «Hình thức»: Bảo lưu mới (ghi danh chưa bảo lưu) hoặc Gia hạn bảo lưu (ghi danh có bản đang chạy, gửi `extends_hold_id`). Hàm áp dụng (234) kiểm lại. Chỗ vênh canvas: canvas ghi «ngày quay lại mới», luật và hàm dùng **số tháng** (R-GD-09, tối đa `reservation_max_months` mỗi lần), nên giao diện hỏi số tháng gia hạn.
Chưa làm (chờ Chat): phiếu **Tiếp tục học** (quay lại sớm, chọn lớp quay lại), nâng cấp ticket lên Quản lý cơ sở/Ban giám đốc (CS-13), khung `GD02_bao_luu` (không có trong canvas 9189).

## Bảo lưu theo ngày (migration 968, Q-135, Chat chốt 22/12/2026 «Cách A»)

Phiếu Bảo lưu chọn **Ngày bắt đầu** và **Ngày học lại** thay «Số tháng» (gia hạn chỉ chọn ngày học lại mới; ngày bắt đầu nối tiếp bản đang chạy). Bản ghi: `end_date` = ngày học lại, `months` để trống; bản cũ giữ nguyên, phiếu cũ chỉ có số tháng vẫn tạo và thực hiện theo đường cũ. Tình trạng mới `CHO_BAT_DAU` (đã duyệt, chưa tới ngày bắt đầu).

| Hàm | Ai | Luật |
| --- | --- | --- |
| `enrollment_hold_check_dates(ghi danh, bắt đầu, học lại, bản gia hạn)` | Nội bộ (lúc tạo phiếu và lúc thực hiện) | R-GD-09, Q-135 |
| `apply_enrollment_hold_dates(...)` | Nội bộ, gọi từ `execute_ticket_task` | R-GD-09, Q-135 |
| `start_enrollment_hold(id)`, `run_enrollment_hold_schedule()` | Nội bộ; lịch pg_cron `hmt-enrollment-hold-daily` 00:05 giờ Việt Nam | R-GD-09 |
| `enrollment_on_hold_at(ghi danh, ngày)` | Nội bộ, dùng trong `build_session_roster` | R-GIO-03 |
| `hold_task_backdate_sessions(phiếu)` | Ticket · Xem ở cơ sở phiếu | Q-135 |
| `hold_task_summary(phiếu)` (mig 1067) | Ticket · Xem ở cơ sở phiếu; chỉ đọc. Ngày bắt đầu, ngày học lại (bản ghi thật nếu đã thực hiện, không thì ngày trên phiếu; phiếu cũ chỉ có số tháng thì chưa có ngày), số tháng, giờ còn của ghi danh | R-V2-24, R-GD-09, Q-135 |

- Luật ngày: ngày học lại sau ngày bắt đầu và sau hôm nay; khoảng không quá `reservation_max_months`; ngày bắt đầu lùi tối đa `reservation_backdate_max_days` (tham số mới, mặc định 30) và không trước buổi gần nhất em có mặt (Có mặt, Đi muộn). Mã lỗi `HMT_BAO_LUU_NGAY_SAI`, `HMT_BAO_LUU_QUA_THOI_GIAN`, `HMT_BAO_LUU_LUI_QUA_XA`, `HMT_BAO_LUU_TRUOC_BUOI_CO_MAT`, `HMT_BAO_LUU_DANG_MO`.
- Ngày bắt đầu hôm nay hoặc đã qua: Đang bảo lưu ngay. Ngày sau: Chờ bắt đầu, ghi danh giữ tình trạng tới ngày đó.
- Lịch hằng ngày: bắt đầu bản Chờ bắt đầu tới ngày, kết thúc bản Đang bảo lưu tới ngày học lại (`HET_HAN`). Chạy lại không đổi kết quả; lịch trễ thì lượt sau làm bù; mỗi dòng một giao dịch con, dòng lỗi bỏ qua; nhật ký mỗi lượt ở `app.enrollment_hold_run` (Admin đọc).
- Danh sách buổi loại ghi danh có bảo lưu đã duyệt phủ ngày buổi (từ ngày bắt đầu tới trước ngày học lại), kể cả khi lịch chưa kịp đổi tình trạng.
- Lùi ngày: hộp Duyệt phiếu liệt kê buổi từ ngày bắt đầu tới hôm nay (có ghi đã trừ giờ); **không tự hoàn giờ**, người duyệt xử lý.
- Tiếp tục học với bảo lưu Chờ bắt đầu: huỷ trước khi bắt đầu (`QUAY_LAI_SOM`), ghi danh và lớp không đổi.
- Bản nạp từ dữ liệu cũ (cột `is_legacy_import`, hàm nạp 813 ghi thẳng; dữ liệu đã nạp đánh dấu một lần lúc chạy 968): lịch hằng ngày **không tự kết thúc**; tới hạn thì CSKH xác nhận (việc ở mig 972).
- Ghi danh rời Đã xếp lớp/Đang học (Dừng, Hoàn phí toàn bộ…), chuyển lớp xong, hoặc hoàn phí đã lập phiếu chi: bản Chờ bắt đầu bị huỷ (`HUY`) kèm lý do trong ghi chú (`app.cancel_pending_holds`, ba trigger). Lịch hằng ngày gặp bản tới ngày mà ghi danh không còn học cũng huỷ (đếm `cancelled`), không để kẹt.
- Bảo lưu bắt đầu (ngay hoặc qua lịch): gỡ em khỏi các buổi Đã chốt chưa Done trong khoảng (`app.release_hold_sessions`, dòng điểm danh sang không hoạt động, lý do Bảo lưu) nên giờ giữ chỗ được trả; buổi Done và dòng đã ghi có mặt không đụng.
- Chưa làm (PR sau, mig 972, thêm tham số ở PR đó): báo trước 3 ngày cho CSKH phụ trách ở «Việc của tôi» (điểm 4 thư Chat 18:10).

## Báo trước cho CSKH (migration 972)

Việc của tôi có việc `HOLD_DUE` cho CSKH của lớp đang học: «Sắp hết bảo lưu» khi còn ≤ `hold_return_notice_days` ngày tới ngày học lại (mặc định 3, ghi đè theo cơ sở), và «Bảo lưu tới hạn, cần xác nhận» cho bản nạp dữ liệu cũ đã qua ngày hết hạn (CSKH hỏi phụ huynh rồi Tiếp tục học, Gia hạn hoặc Dừng học). Xem `docs/nghiep-vu/viec-cua-toi.md`.
