# View báo cáo (migration 214)

Code D, 16/11/2026. Luật: R-BC-01, 02, 04, 05; R-DD-02. Chat chốt 16/11 05:35: view trong schema `report`, `security_invoker` (RLS bảng gốc áp theo người đọc), đọc qua vai trò sẵn có, **không** tạo vai trò DB cho Looker (anh Trường quyết sau, đã ghi `VIEC-ANH.md`).

| View                          | Màn   | Nội dung                                                                                                      |
| ----------------------------- | ----- | ------------------------------------------------------------------------------------------------------------- |
| `report.enrollment_unit_price` | (nền) | Đơn giá ghi nhận của ghi danh có dòng đơn = tiền đã thu ÷ (giờ mua + giờ tặng)                               |
| `report.lead_funnel`          | BC-02 | Theo tháng, cơ sở, nguồn, chiến dịch, người phụ trách: số lead, số cơ hội, số cơ hội chốt (L8)               |
| `report.revenue_by_session`   | BC-03 | Mỗi dòng trừ giờ của buổi chính/củng cố: giờ, đơn giá, doanh thu (trống nếu chưa có giá), cơ sở nơi buổi diễn ra |
| `report.hours_fund`           | BC-04 | Mỗi ghi danh còn hiệu lực: giờ đã cấp, giờ còn, giờ còn quy ra tiền, tiền đã thu                             |
| `report.class_attendance`     | BC-06 | Mỗi lớp: sĩ số hiện tại, tối đa, số lượt có mặt và vắng ở buổi Hoàn thành (ô giáo viên quyết định, R-DD-02)        |

Chưa làm: BC-05 tái tục (chưa có bảng phiếu tái tục), BC-07 BTVN, BC-10 ticket (chờ #18). Chọn tự động cùng quy tắc chọn đơn giá của `report_overview` (xem `bao-cao-tong-quan.md`): chờ Chat xác nhận. Quyền xem: view chỉ trả hàng mà người đọc xem được ở bảng gốc; chưa có chặn riêng theo quyền Báo cáo.

## Bổ sung: BC-10 ticket (migration 230)

`report.ticket_summary`: mỗi ticket một dòng, kèm loại, nhóm cha (`group_code`), nghiệp vụ đi kèm (`business_type`: chuyển lớp, bảo lưu, hoàn phí... cho báo cáo lý do), tháng tạo, người phụ trách, người bị khiếu nại, cờ `response_on_time`, `resolve_on_time`, `response_overdue_open`, `resolve_overdue_open` (không tính ticket huỷ) và `resolve_hours`. Looker Studio hoặc màn BC-10 tự gộp theo loại, nhóm, cơ sở, tháng, người (R-CS-12). Đọc qua RLS của bảng `ticket` (`security_invoker`).

## Bổ sung: BC-07 BTVN (migration 233)

`report.homework_summary`: mỗi dòng gộp theo cơ sở, lớp, giáo viên của buổi giao bài, học sinh, tháng giao bài. Hai chỉ số **tách riêng** (R-GV-12): tỉ lệ làm bài = (Đã chấm + Làm chưa xong) ÷ (Đã chấm + Làm chưa xong + Không làm), không tính Không áp dụng, Nộp sau chưa tính tới khi cập nhật; điểm trung bình chỉ tính bài Đã chấm và Làm chưa xong (Không làm không thành điểm 0). Cột `completion_rate_percent`, `avg_score` để trống khi không có mẫu. Gộp tiếp theo lớp, giáo viên, cơ sở bằng cách **cộng các cột đếm** (`required_count`, `done_count`, `score_sum`, `score_count`), không lấy trung bình của tỉ lệ.

## Bổ sung: lịch sử giai đoạn cơ hội (migration 910, việc 12.1)

Nền cho Báo cáo Tuyển sinh. Chỉ dữ liệu, chưa có màn.

- Bảng `app.opportunity_stage_history`: mỗi lần cơ hội đổi `stage_code` hoặc `substage_code` một dòng (`from_stage`, `to_stage`, `from_substage`, `to_substage`, `changed_at`, `changed_by`, `branch_id` = cơ sở lúc đổi), và một dòng tạo (`changed_at` = `created_at`; cơ hội nạp là ngày gốc). Cột `source`: `TAO`, `DOI`, `DO_LAI`. Chỉ thêm; sửa, xoá bị chặn (`HMT_LICH_SU_KHONG_SUA`). Đọc được khi đọc được cơ hội đó (RLS đi qua `opportunity_read`, chuyển cơ sở thì lịch sử theo cơ sở mới). Ghi chỉ qua trigger `opportunity_stage_history` trên `app.opportunity`.
- `app.backfill_opportunity_stage_history()`: đổ lại từ `app.audit_log` cho cơ hội chưa có dòng lịch sử nào (chạy lại không nhân đôi). Giai đoạn lúc tạo = giá trị cũ của lần đổi đầu tiên trong nhật ký, không có thì giai đoạn hiện tại. Cơ sở mỗi dòng dựng lại từ các lần đổi `branch_id` trong nhật ký. Không cấp cho ai; migration 910 gọi một lần.
- `report.opportunity_reached` (security_invoker): mỗi cơ hội đang dùng một dòng: `max_stage`, `current_stage`, `reached_l4_at` … `reached_l8_at` (lần đầu đạt). Đường chuẩn L1 → L4 → L5 → L6 → L7 → L8; L2, L3 là nhánh rơi. «Đã đạt Lk» = từng ở Lk hoặc giai đoạn sau Lk trên đường chuẩn (nhảy thẳng L4 → L6 thì ngày đạt L5 = ngày đạt L6); rơi về L2, L3 sau đó không mất mốc đã đạt.
- Công cụ dọn dữ liệu cơ sở (staging, mig 852, 853): bảng phân loại XOA pha 1; khoá ngoại về cơ hội `on delete cascade` (ứng dụng không xoá cơ hội, chỉ công cụ dọn xoá, và hàm dọn tắt trigger chặn xoá trong lúc chạy).
- Giới hạn: cơ hội nạp từ Sheet chỉ có giai đoạn lúc nạp, nên mọi mốc đã đạt của chúng tính ở ngày gốc (`created_at`); không có ngày chuyển thật trên Sheet.

## Bổ sung: mục tiêu tháng (migration 911, việc 12.3)

Nền cho Dashboard Tuyển sinh và Doanh số (Q-66, Q-70, Q-71). Chỉ dữ liệu, chưa có màn Cài đặt.

- Phân hệ quyền mới `SALES_TARGET` «Mục tiêu tháng» (thêm qua `app.save_permission_matrix`, có phiên bản): Admin xem, sửa toàn hệ thống; Trưởng cơ sở xem, sửa cơ sở mình. Vai trò khác không xem.
- Bảng `app.sales_target`: tháng (`target_month`, ngày 1), cơ sở, nhân sự (`user_id`), loại (`kind`), giá trị (`value` bigint ≥ 0). Mỗi (cơ sở, tháng, nhân sự, loại) một dòng. Loại là luật lõi, chỉ ba: `HS_MOI` số học sinh tuyển mới, `DS_MOI` doanh số tuyển mới (đồng), `DS_TAI_TUC` doanh số tái tục (đồng). Khung chung: nhật ký, không xoá cứng. Đọc qua RLS theo phân hệ; ghi chỉ qua hàm. Công cụ dọn dữ liệu cơ sở: XOA pha 1.
- `app.save_sales_targets(p_month, p_branch_id, p_rows)`: lưu nhiều ô một lần, `p_rows` = `[{user_id, kind, value}]`. Ai gọi: có quyền Mục tiêu tháng · Sửa ở cơ sở đó. Ngày bất kỳ trong tháng đưa về ngày 1. Ô giữ nguyên giá trị không ghi lại; để trống = 0 (bỏ mục tiêu). Trả số ô đã thêm hoặc đổi. Lỗi: `HMT_KHONG_CO_QUYEN`, `HMT_THIEU_THONG_TIN`, `HMT_KHONG_CO_THAY_DOI`, `HMT_MUC_TIEU_SAI_LOAI`, `HMT_MUC_TIEU_SAI_SO`, `HMT_MUC_TIEU_NGOAI_CO_SO` (không phải nhân sự đang hoạt động ở cơ sở này: cơ sở chính hoặc thành viên cơ sở; tài khoản học sinh, phụ huynh không tính).
- `report.sales_target_branch` (security_invoker): tổng theo tháng, cơ sở, loại (`total_value`, `staff_count` = số nhân sự có mục tiêu > 0), tự cộng từ mục tiêu từng nhân sự (Q-66).

## Bổ sung: doanh số cho Dashboard (migration 912, Q-69)

`report.sales_revenue`: mỗi đơn **Đã duyệt** một dòng (bỏ đơn đầu kỳ `is_opening` và đơn mẫu `is_demo`). Cột: `approved_on` (ngày duyệt, giờ Việt Nam), `branch_id`, `sale_kind` (`MOI` đơn từ cơ hội, `TAI_TUC` đơn từ phiếu tái tục), `staff_id` (người phụ trách cơ hội hoặc phiếu tái tục), `source_type_code`, `source_code`, `channel_code`, `campaign_id` (từ cơ hội; đơn Tái tục để trống), `grade_code`, `delivery_mode_code` (của dòng ghi danh đầu tiên), `line_count` (số dòng ghi danh), `total_amount`, `discount_amount` (tổng ưu đãi các dòng còn hiệu lực), `paid_amount` (tổng phiếu thu kế toán đã duyệt, không tính thu nợ đầu kỳ). Q-69: doanh số = đơn đã duyệt; thực thu tách riêng ở `paid_amount`. Kiểm thử: `912_bao_cao_doanh_so.test.sql`.

## Bổ sung: Dashboard Vận hành, khối Quy mô (migration 915, việc 12.8)

Hai hàm cho giao diện (chưa có màn). Quyền như `app.report_overview`: Báo cáo · Xem; Toàn hệ thống chọn cơ sở tuỳ ý, phạm vi hẹp chỉ các cơ sở của mình (`HMT_KHONG_CO_QUYEN`).

- `app.ops_scale(p_branch_id, p_month)`: 4 thẻ Quy mô. Trả `students_active`, `students_on_hold` (R-BC-02), `new`, `out`, `net`, `classes_running`, `avg_class_size`, `seats`, `max_seats`, `fill_percent`, `months[12]`, `trend[12]`.
- `app.ops_pivot(p_row, p_col, p_branch_id, p_month)`: bảng «Học sinh theo chiều». Chiều chỉ nhận 9 giá trị cố định: `branch`, `subject`, `grade`, `ctype`, `level`, `year`, `mode`, `teacher`, `cskh` (sai thì `HMT_CHIEU_BAO_CAO_SAI`, không SQL động). Trả `columns`, `rows` (mỗi hàng: nhãn, học sinh, lớp, chỗ học, % lấp đầy, vào, nghỉ, ròng, xu hướng 12 tháng, `cells` theo cột), `total`. Nhãn lấy từ danh mục, chi nhánh, tên người; khoá rỗng = «Chưa có».
- Định nghĩa:
  - Chỗ học = một dòng xếp lớp; dòng xếp nhầm và dữ liệu mẫu bỏ.
  - Đang học = dòng đang mở, ghi danh Đang học, lớp Đã duyệt; học sinh đếm không trùng trong từng ô.
  - Lớp đang chạy = lớp Đã duyệt có học sinh đang học.
  - % lấp đầy chỉ tính lớp có đặt sĩ số tối đa. Ô chia theo Hình thức (thuộc ghi danh) không có % lấp đầy.
  - Vào = dòng lớp đầu tiên của ghi danh bắt đầu trong tháng. Nghỉ = dòng kết thúc trong tháng lý do Dừng hoặc Kết thúc. Chuyển lớp không tính.
  - Xu hướng = học sinh có chỗ học mở tại cuối mỗi tháng (tháng này: hôm nay), trừ em đang bảo lưu.
  - Giáo viên chính = người dạy nhiều buổi Done nhất trong `ops_main_teacher_days` ngày (tham số mới, mặc định 30); bằng nhau lấy người dạy buổi gần nhất.
- Giới hạn: % lấp đầy quá khứ chưa có (sĩ số tối đa không có lịch sử); xu hướng theo chiều Giáo viên dùng giáo viên chính hiện tại.
