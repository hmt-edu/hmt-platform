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

## Bổ sung: màn Cấu hình › Mục tiêu tháng (migration 916, 12.11, Q-66, Q-89)

Màn CH-10 (canvas `design/hmt-canvas-muctieu/` MT01, MT02) lưu bằng `app.save_sales_targets` (911); thêm hai hàm đọc, quyền phân hệ `SALES_TARGET` · Xem ở cơ sở đó (Admin mọi cơ sở, Trưởng cơ sở cơ sở mình):
- `app.get_sales_targets(p_month, p_branch_id)`: một lần gọi cho cả bảng. Trả `month`, `prev_month`, `has_targets`, `prev_has_targets`, `last_saved_at`, `last_saved_by`, `rows` = nhân viên Tuyển sinh và CSKH đang làm ở cơ sở (cơ sở chính hoặc thành viên, tài khoản không khoá; cộng người đã có mục tiêu tháng đó dù đã đổi vai trò), mỗi dòng: `targets` (tháng đang xem), `prev_targets` (tháng trước, cho «Chép từ tháng trước»), `achieved` (tháng trước đã đạt, từ `report.sales_revenue`: HS mới = số dòng ghi danh của đơn Mới, DS mới, DS tái tục theo người phụ trách đơn; chỉ tham khảo). Lỗi: `HMT_KHONG_CO_QUYEN`, `HMT_THIEU_THONG_TIN`.
- `app.list_sales_target_history(p_branch_id, p_limit, p_offset)`: lịch sử đặt và đổi ô mục tiêu của cơ sở từ nhật ký (lúc, ai sửa, tháng, nhân viên, loại, số cũ, số mới), mới nhất trước, phân trang ở DB. Lần đặt đầu ghi số lúc tạo.
- Kiểm thử: `916_man_muc_tieu_thang.test.sql`.

## Bổ sung: mục tiêu thứ tư Tỉ lệ tái tục (migration 1075, BC-3, thư Chat 09:39 24/12)

- Loại `TI_LE_TAI_TUC`. `value` lưu **phần nghìn** số nguyên (85,5% = 855), từ 0 đến 1000. Cột vẫn bigint; giao diện đổi % ↔ phần nghìn.
  - `app.save_sales_targets` nhận loại mới. Quá 1000: lỗi `HMT_MUC_TIEU_TI_LE_SAI`. Bảng có thêm ràng buộc `sales_target_rate_check`.
- Mức cơ sở là **trung bình có trọng số**, không cộng %:
  - trọng số = số phiếu tái tục đến lượt của nhân viên (người phụ trách phiếu) trong tháng, trừ phiếu dừng học;
  - người có trọng số 0 không vào trung bình;
  - kỳ nhiều tháng thì tính theo từng (nhân viên, tháng).
- `report.sales_target_branch` trả `total_value` null cho loại này.
- `app.bckd_targets` chỉ cộng ba loại cũ, nên tổng mục tiêu doanh số không đổi.
- `app.bckd_renew_rate_target(p_from, p_to, p_branches)` (nội bộ): trả `target_pct` (%, một chữ số lẻ), `due` (tổng trọng số), `staff`, theo cơ sở và dòng tổng (`branch_id` null).
- `app.get_sales_targets`:
  - `achieved.ti_le_tai_tuc` = phần nghìn tháng trước, null khi tháng trước không có phiếu đến lượt;
  - mỗi dòng thêm `renew` = `{due, prev_chot, prev_due}`, để màn tự tính dòng tổng có trọng số.
- Kiểm thử: `1075_muc_tieu_ti_le_tai_tuc.test.sql`.

## Bổ sung: doanh số cho Dashboard (migration 912, Q-69)

`report.sales_revenue`: mỗi đơn **Đã duyệt** một dòng (bỏ đơn đầu kỳ `is_opening` và đơn mẫu `is_demo`). Cột: `approved_on` (ngày duyệt, giờ Việt Nam), `branch_id`, `sale_kind` (`MOI` đơn từ cơ hội, `TAI_TUC` đơn từ phiếu tái tục), `staff_id` (người phụ trách cơ hội hoặc phiếu tái tục), `source_type_code`, `source_code`, `channel_code`, `campaign_id` (từ cơ hội; đơn Tái tục để trống), `grade_code`, `delivery_mode_code` (của dòng ghi danh đầu tiên), `line_count` (số dòng ghi danh), `total_amount`, `discount_amount` (tổng ưu đãi các dòng còn hiệu lực), `paid_amount` (tổng phiếu thu kế toán đã duyệt, không tính thu nợ đầu kỳ). Q-69: doanh số = đơn đã duyệt; thực thu tách riêng ở `paid_amount`. Kiểm thử: `912_bao_cao_doanh_so.test.sql`.

## Bổ sung: Báo cáo Khối Kinh doanh, hàm chung và chỉ số 1–8 (migration 917)

Thiết kế đã duyệt (thiết kế dữ liệu mục A, Chat 15:05 và 15:26 ngày 21/12; Q-83, Q-85..Q-88). Chỉ dữ liệu, chưa giao diện. Thay Dashboard Tuyển sinh cũ (#1537 đã đóng).

- **Quyền** (qua `app.save_permission_matrix`): `BC_KD_CO_SO` «Chi tiết cơ sở» (Tầng 2): Admin toàn hệ thống; Trưởng cơ sở, Tuyển sinh, CSKH cơ sở mình (cơ sở chính + thành viên cơ sở); ba vai Marketing tất cả cơ sở (R-V2-09: quyền như Tuyển sinh, phạm vi tất cả cơ sở), thấy đủ số của đồng nghiệp (Q-88). `BC_KD_TONG_QUAN` «Tổng quan công ty» (Tầng 1): Admin, Trưởng cơ sở và ba vai Marketing (anh chốt 16:32 21/12), toàn hệ thống.
- **Tham số** (nhóm «Báo cáo», ghi đè theo cơ sở): `bc_pace_good_pct` 100, `bc_pace_warn_pct` 90 (nhịp so mục tiêu đến hôm nay); `bc_min_sample` 20 (mẫu tối thiểu để chấm tỉ lệ); `bc_avg_warn_pp` 5, `bc_avg_bad_pp` 10 (kém trung bình hệ thống); `bc_discount_gap_pp` 3 (% chiết khấu nhân viên cao hơn cơ sở).
- `app.report_business(p_tier, p_section, p_from, p_to, p_branch, p_cmp, p_skip_imported) → jsonb`: một lần gọi cho một phần. `p_tier` `T1` | `T2`; `p_section` `KET_QUA` | `TUYEN_SINH` | `TAI_TUC` | `LOP` (hai phần sau do mig 918 qua `app.bckd_section_e`, chưa có thì `HMT_BAO_CAO_PHAN_CHUA_CO`); `p_branch` bắt buộc ở T2; `p_cmp` `prev` | `yoy`; `p_skip_imported` bỏ cơ hội nạp từ Sheet khỏi phễu. Kết quả `{meta, metrics}`; mỗi chỉ số `{value, cmp, target, pace_target, forecast, status, n, by_branch (T1), system_avg (T2), by_dim (T2), series}`; `status` `TOT` | `CHU_Y` | `XAU` | null. Lỗi: `HMT_KHONG_CO_QUYEN`, `HMT_BAO_CAO_TANG_SAI`, `HMT_BAO_CAO_THIEU_CO_SO`, `HMT_BAO_CAO_KHOANG_NGAY_SAI`, `HMT_BAO_CAO_SO_SANH_SAI`, `HMT_BAO_CAO_PHAN_SAI`, `HMT_BAO_CAO_PHAN_CHUA_CO`.
- **Chỉ số:** `M01_DOANH_SO` (đơn duyệt theo ngày duyệt, đơn huỷ sau duyệt trừ vào ngày huỷ; Mới / Tái tục / Tái tục ngoài phiếu = đơn từ cơ hội cho em đã có ghi danh; đã thu là dòng phụ; L8D đếm riêng), `M02_HS_MOI` (dòng ghi danh của đơn Mới, huỷ cũng trừ), `M03_DS_TREN_HS_MOI`, `M04_CHIET_KHAU`, `M05_SO_DAT_BUOC` (nhóm cơ hội tạo trong kỳ: Khách mới → Cơ hội L4 → Hẹn test L5 → Đã test L6 → Chốt có đơn duyệt), `M06_TI_LE_QUA_BUOC`, `M07_HS_DA_TEST` (phiếu test Hoàn thành đầu tiên của em, theo học lực; kèm tỉ lệ chốt sau test trong tháng = HS mới ÷ HS đã test), `M08_CO_HOI_MAT` (L2, L3, do dự L7D–L7L, lượt phiếu test huỷ; theo từng lý do và bước rơi).
- Hàm chấm chung `app.bckd_rate_status(giá trị, mẫu, ngưỡng tốt, ngưỡng xấu, cao là tốt, cơ sở)` dùng chung cho mig 918. Hàm phạm vi `app.bckd_scope(tầng, cơ sở)`.
- Chỉ mục: `sales_order (branch_id, approved_at)`, `sales_order (branch_id, cancelled_at)`, `student_test (completed_at, branch_id, student_id)` (phiếu Hoàn thành), `opportunity_stage_history (opportunity_id, to_substage, changed_at)`. Kiểm thử: `917_bao_cao_kinh_doanh.test.sql`.

## Bổ sung: Báo cáo Khối Kinh doanh, cohort chuyển đổi (migration 919, việc 13.3)

`app.report_cohort(p_tier, p_target, p_grain, p_branch)`: khối «Cohort chuyển đổi» của bản mẫu (T1 đường trung bình mỗi cơ sở, T2 bản đồ nhiệt). Quyền như `app.report_business` (`app.bckd_scope`: T1 phân hệ Tổng quan công ty, T2 Chi tiết cơ sở ở cơ sở đó, Q-88). Một lần gọi cho một lựa chọn nút, gọi lại khi đổi nút.
- `p_target`: `HEN_TEST` (lần đầu vào L5 hoặc sau trên đường chuẩn), `DA_TEST` (sớm hơn của lần đầu vào L6 trở lên và phiếu test Hoàn thành đầu tiên), `CHOT` (đơn đầu tiên từ cơ hội đang Đã duyệt; bỏ đơn đầu kỳ, đơn mẫu, đơn đã huỷ). L8D không vào tử số, đếm riêng `external_l8d` (Q-85).
- `p_grain`: `NGAY`, `TUAN` (thứ Hai đầu tuần), `THANG`. Số nhóm, số cột: tham số `bc_cohort_{day,week,month}_{groups,cols}` (mặc định 30 × 31, 12 × 9, 12 × 7).
- Gốc nhóm: cơ hội đang dùng, ngày tạo giờ Việt Nam; bỏ cơ hội mẫu và cơ hội nạp từ Sheet. Ô (nhóm, k) = % luỹ kế đã đạt trong ≤ k kỳ; kỳ chưa trôi qua là null. Nhóm vào trước ngày bắt đầu lịch sử của cơ sở (dòng `DOI` đầu tiên trong `opportunity_stage_history`) là `pre`, không có số. Nhóm có n < `bc_min_sample` có `small = true`.
- Kết quả: `meta {tier, target, grain, as_of, groups, cols}`, `branches[] {id, code, name, history_start, average[k], average_n[k], cohorts[] (chỉ T2): {start, n, pre, small, counts[k], vals[k], external_l8d}}`. Trung bình có trọng số theo cỡ nhóm, chỉ các nhóm đủ kỳ k.
- Lỗi: `HMT_BAO_CAO_COHORT_SAI` (bước đích, kiểu kỳ sai) và các lỗi quyền của 917. Kiểm thử: `919_bao_cao_cohort.test.sql`.

## Bổ sung: Báo cáo Khối Kinh doanh, Tái tục, Lớp và Quy mô lớp (chỉ số 9–16, migration 918)

Thiết kế dữ liệu mục E (Code E), Q-84, Q-87, E1..E4 (Chat 15:26 ngày 21/12), chỗ nối với mig 917 (Chat 15:46), khối Quy mô lớp (Chat 15:52). Chỉ dữ liệu, chưa giao diện. Thay Dashboard Vận hành cũ (#1539 đã đóng).

- Gọi qua `app.report_business(…, p_section = 'TAI_TUC' | 'LOP', …)` của mig 917; hàm nội bộ `app.bckd_section_e(p_tier, p_from, p_to, p_cmp_from, p_cmp_to, p_branches, p_branch, p_sections)` không cấp cho ai. Khuôn kết quả như mig 917; chấm trạng thái bằng `app.bckd_rate_status`.
- **TAI_TUC:** `M09_PHIEU_DEN_LUOT` (phiếu theo tháng hết giờ dự kiến, tháng này và tháng sau: Đã chốt / Mất / Dừng học / Còn mở / Chưa có phiếu), `M10_TAI_TUC` (chốt ÷ (chốt + mất + quá hạn); phiếu L5 do dừng học loại khỏi cả tử và mẫu (Q-84); phiếu còn mở quá hạn `upsale_overdue_days` tính mất; lý do mất theo từng giai đoạn con L5, không chia «phía mình / phía khách»), `M11_DS_MOI_PHIEU` (tiền đơn đã duyệt của chính phiếu L8, E3), `M12_TIEM_NANG` (tái tục tiềm năng tháng sau).
- **LOP:** `M13_DANG_HOC` (đang học đầu và cuối kỳ theo E1, thác nước vào/rời), `M14_TI_LE_ROI` (kèm dừng giữa chừng), `M15_CHUYEN_CAN` (R-DD-02), `M16_LAP_DAY` (lớp nhóm, nhóm vắng/vừa/đầy/chưa đặt), `QUY_MO_LOP` (ảnh chụp ngày chốt: lớp đang chạy, lớp nhóm / kèm riêng, lượt học sinh, sĩ số TB và % lấp đầy chỉ lớp nhóm; `by_dim` theo khối, môn, loại lớp, trình độ, hình thức; T1 thêm cơ sở; hàng theo hình thức không có sĩ số TB và % lấp đầy).
- `app.report_class_table(p_branch, p_limit, p_offset) → {total, rows}`: bảng lớp Tầng 2, lớp yếu nhất lên đầu, phân trang ở DB (mặc định 50, tối đa 100); quyền như Chi tiết cơ sở.
- **Lý do hệ thống** `RENEWAL_LOST_REASON.DUNG_HOC` «Học sinh dừng học» (`extra.system`, không chọn tay). Lịch đối soát `app.generate_upsale_tickets` ghi mã này khi tự đóng phiếu của em đã dừng học (trước là `KHAC` kèm ghi chú); phiếu cũ đóng theo cách cũ được đổi mã một lần trong migration. Đổi giai đoạn bằng tay (`app.change_upsale_stage`) chặn mọi lý do có `extra.system`: lỗi `HMT_LY_DO_HE_THONG`.
- **Tham số** (nhóm «Báo cáo»): `bc_renew_good_pct` 75, `bc_renew_bad_pct` 65, `bc_attend_good_pct` 90, `bc_attend_bad_pct` 85, `bc_dropout_good_pct` 2, `bc_dropout_bad_pct` 3, `bc_fill_low_pct` 50, `bc_fill_high_pct` 90, `bc_hours_out_idle_days` 14, `bc_potential_months` 3, `bc_attend_window_days` 30, `bc_tenure_buckets` «1,3,6»; nhóm «Bán hàng»: `upsale_overdue_days` 14.
- Chỉ mục: `enrollment_class (class_id, start_date)`, `enrollment_hold (enrollment_id, start_date)`, `upsale_ticket (branch_id, closed_at)`, `upsale_ticket (branch_id, expected_end_date)`, `sales_order (renewal_ticket_id)`, `session_attendance (enrollment_id)`. Kiểm thử: `918_bckd_tai_tuc_quy_mo_lop.test.sql`.

## Bổ sung: Báo cáo Khối Kinh doanh, Tầng 1 theo cơ sở (migration 921)

Luật anh Trường (Chat 20:32 ngày 21/12): ở Tổng quan công ty mỗi chỉ số phải so được giữa các cơ sở. `app.report_business('T1', …)` (chép bản mig 917) gọi thêm `app.bckd_t1_enrich` sau khi có kết quả của 917/918. Bước này chỉ thêm trường, không đổi trường cũ; Tầng 2 giữ nguyên.

- **KET_QUA · M01_DOANH_SO:**
  - `by_branch[]` thêm `months12` (doanh số 12 tháng của cơ sở: new, renew, renew_out, target), `target_new`, `target_renew` (mục tiêu DS mới, DS tái tục, Q-70), `new_cmp`, `renew_cmp`;
  - chỉ số thêm `parts_target {new, renew}`, `parts_cmp {new, renew}` cho dải KPI. DS tái tục = TAI_TUC + TAI_TUC_NGOAI.
- **TUYEN_SINH · M08_CO_HOI_MAT:** `by_branch[].reasons {mã lý do: số}` trên cùng tập cơ hội mất của M08, cùng `reason_names {mã: tên trong danh mục}`. Lý do không có mã thì dùng khoá rỗng.
- **TAI_TUC · M10_TAI_TUC:** `by_branch[].series` là tỉ lệ tái tục 12 tháng của cơ sở.
- **LOP:**
  - `M13_DANG_HOC.by_branch[].series`: học sinh đang học cuối mỗi tháng, 12 tháng;
  - `M15_CHUYEN_CAN.by_branch[].series`: chuyên cần 12 tuần;
  - chỉ số mới `M17_LOP_CAN_CHU_Y`: value = số lớp chạm ít nhất một ngưỡng xấu, n = tổng lớp, `by_branch[] {value, total, fill_bad, attend_bad, renew_bad}`. Cùng luật bảng lớp Tầng 2 (`report_class_table`): lấp đầy VANG; chuyên cần trong `bc_attend_window_days` ở mức XAU; tái tục `bc_potential_months` tháng ở mức XAU. Ngưỡng đọc theo từng cơ sở; không tính lớp mẫu.
- **Hàm con:** `bckd_t1_attach`, `bckd_t1_ket_qua`, `bckd_t1_losses`, `bckd_t1_renew_series`, `bckd_t1_lop_series`, `bckd_t1_m17`, `bckd_t1_enrich`. Tất cả là security definer, không cấp cho ai.
- **Cách tính:** mỗi phần gom theo cơ sở trong một lần tính. Riêng chuyên cần gần đây của M17 gọi `bckd_e_attend` một lần mỗi cơ sở, vì cửa sổ ngày ghi đè được theo cơ sở.
- **Kiểm thử:** `921_bckd_t1_ket_qua_tuyen_sinh.test.sql`, `921_bckd_t1_tai_tuc_lop.test.sql`.

## Bổ sung: «Số lớp cần chú ý» chỉ đếm lớp đang chạy (migration 923)
- `app.bckd_t1_m17(p_branches)` (mig 921) đổi tập lớp: chỉ lớp Đã duyệt có ít nhất một em đang học ngày chốt (`app.bckd_e_active`), không phải lớp mẫu. Cùng luật «Lớp đang chạy» của `QUY_MO_LOP` (mig 918), nên mẫu số của thẻ «Số lớp cần chú ý» bằng số lớp đang chạy trên cùng màn Tổng quan. Ngưỡng lấp đầy, chuyên cần, tái tục giữ như 921. pgTAP `923_bckd_t1_m17_lop_dang_chay`.

## Bổ sung: Báo cáo Khối Kinh doanh, Chi tiết cơ sở theo bản mẫu và số ngày tháng đang chạy (migration 924)

Việc 14.7 mục B (Chat 00:44 ngày 22/12), sau lượt soi Chi tiết cơ sở CS9 trên staging. `app.report_business` (chép bản mig 921) gọi thêm `app.bckd_t2_enrich` cho Tầng 2. Bước này chỉ thêm trường; phạm vi đọc giữ `app.bckd_scope`.

- **Số ngày của kỳ (`app.bckd_days`, ảnh hưởng cả Tầng 1):** kỳ bắt đầu ngày 1, kết thúc trong cùng tháng, hôm nay nằm trong tháng đó thì `days_total` = số ngày cả tháng, ngày đã qua tính tới hôm nay. Giao diện gửi kỳ tới hôm nay (để so cùng kỳ tháng trước), nên trước đây mục tiêu tới hôm nay bằng cả mục tiêu, dự báo bằng thực tế. Kỳ khác giữ luật Q-86.
- **Kết quả:** `M01_DOANH_SO.parts_target {new, renew}`, `parts_cmp {new, renew}` như Tầng 1; `HEAD {students, classes, staff}`: học sinh đang học hôm nay, lớp đang chạy (Đã duyệt, có em đang học, không lớp mẫu; cùng luật mig 918, 923), nhân viên tư vấn (tài khoản không khoá, vai trò SALES, cơ sở chính hoặc thành viên cơ sở).
- **Tuyển sinh:** `M07_HS_DA_TEST.by_dim.level_cmp` (kỳ so sánh), `level_sys` (mọi cơ sở đang dùng trong kỳ), cùng luật `app.bckd_tested`.
- **Tái tục:** `M10_TAI_TUC.threshold` = tham số `bc_renew_good_pct` của cơ sở.
- **Bảng lớp (`app.report_class_table`):** thêm `group_name` (tên nhóm lớp), `teacher_name` (giáo viên các khung giờ đang dùng, nối theo tên); `max_students` lấy từ lớp khi bảng lấp đầy không có.
- **Hàm con:** `bckd_t2_head`, `bckd_t2_levels`, `bckd_t2_enrich`. Security definer, không cấp cho ai.
- **Kiểm thử:** `924_bckd_t2_bo_sung_ban_mau.test.sql`; bài 917 đổi mẫu số «mục tiêu đến hôm nay» theo số ngày cả tháng.

## Bổ sung: báo cáo Khối Kinh doanh bỏ cơ sở theo tham số (migration 926)

Anh Trường chốt 00:49 ngày 22/12: báo cáo KD không có Hội sở CS3. CS3 là cơ sở dạy học thường (R-V2-10), nên không lọc theo `is_office`; dùng tham số `bc_excluded_branches` (TEXT, mã cơ sở cách nhau bằng dấu phẩy, mặc định `CS3`; không bỏ cơ sở nào thì ghi `KHONG`).

- **`app.bckd_report_branches()`:** cơ sở đang dùng, mã không nằm trong tham số, theo thứ tự cơ sở. Security definer, không cấp cho ai.
- **`app.bckd_scope`:** cả phạm vi Toàn hệ thống và Cơ sở đều bỏ các cơ sở này. Tổng quan công ty không có cột; Chi tiết cơ sở, bảng lớp, cohort của cơ sở bị bỏ trả `HMT_KHONG_CO_QUYEN`. Quyền gốc giữ nguyên: người thuộc Hội sở có phạm vi Toàn hệ thống vẫn xem đủ cơ sở kinh doanh.
- **`app.report_business`:** TB hệ thống (`v_all`) = `app.bckd_report_branches()`.
- **Giao diện:** bộ lọc Cơ sở đọc tham số qua `app.get_setting` và bỏ các mã này; cơ sở mặc định rơi về cơ sở kinh doanh đầu tiên được xem.
- **Chưa đổi:** các số «hệ thống» của phần Tái tục, Lớp (mig 918, gọi hàm con với `p_branches` null) vẫn tính mọi cơ sở.
- **Kiểm thử:** `926_bckd_bo_co_so_khoi_bao_cao.test.sql`; bài 917 đếm cơ sở Tổng quan theo `bckd_report_branches`.

## Bổ sung: Chi tiết cơ sở, Nhân viên × 3 mục tiêu (migration 925)

- **`app.bckd_t2_staff_targets(từ, đến, cơ sở)`:** mỗi nhân viên có mục tiêu hoặc có đơn trong kỳ: `hs`, `new`, `renew` (số đạt, từ `app.bckd_orders`, cùng luật thẻ Doanh số, HS mới) và `hs_target`, `new_target`, `renew_target` (tổng `app.sales_target` theo `user_id` ở cơ sở, các tháng chạm kỳ; chưa đặt thì null), `hs_status`, `new_status`, `renew_status` (so nhịp bằng `app.bckd_status_pace`, cùng luật thẻ Doanh số, HS mới). Đơn không có nhân viên phụ trách không vào bảng. Security definer, không cấp cho ai.
- **`app.bckd_t2_enrich`** (chép mig 924): phần Kết quả thêm `STAFF_TARGETS`.
- **Kiểm thử:** bài 917 (số đạt, mục tiêu của nhân viên giả; tháng không có gì thì không có dòng; hàm không cấp cho người dùng).

## Bổ sung: hiệu năng phần Tái tục và Lớp, kết quả không đổi (migration 929)
- Lỗi: trên staging có dữ liệu thật, `app.report_business` Tầng 1 phần `TAI_TUC` và `LOP` chạy quá 8 giây (giới hạn của vai trò đăng nhập) nên trả 500.
- Viết lại cách tính, giữ chữ ký và kết quả:
  - `app.bckd_e_exits` chỉ dựng cửa sổ cộng dồn cho ghi danh có tổng giờ ≤ 0. Số dư cuối bằng tổng giờ, nên các ghi danh khác không vào kết quả.
  - `app.bckd_e_active` tính ngày rời một lần, và ngày bắt đầu đầu tiên gom một lần theo (em, cơ sở), thay truy vấn con cho từng dòng.
  - `app.bckd_e_tickets` đọc tham số quá hạn một lần cho mỗi cơ sở, và cộng tiền đơn một lần theo phiếu.
- Hàm mới:
  - `app.bckd_e_cands(p_branches)`: ứng viên tái tục như `app.upsale_candidates()`, nhưng chỉ có các cột báo cáo dùng, lọc theo cơ sở, và tính lịch lớp một lần. `app.bckd_e_due` dùng hàm này. `app.upsale_candidates()` (đợt quét sinh phiếu) không đổi.
  - Mig 1072 (tốc độ phần Tái tục): `app.bckd_e_m12` gọi `app.bckd_e_due`, `app.bckd_e_renew`, `app.bckd_e_tickets` một lần cho cả phạm vi rồi lấy dòng từng cơ sở; trước đó gọi `app.bckd_e_potential` thêm một lần cho từng cơ sở. Hàm mới `app.bckd_e_due_months(cơ sở[], tháng[])`: như `app.bckd_e_due` cho nhiều tháng trong một lần dò; `app.bckd_e_m09` dùng hàm này cho tháng này và tháng sau. Luật và kết quả giữ nguyên. Tổng quan Tái tục trên staging giảm từ khoảng 770 ms xuống 324–363 ms.
  - Mig 1073 (tốc độ phần Lớp): `app.bckd_e_fill` đọc ngưỡng `bc_fill_low_pct`, `bc_fill_high_pct` một lần mỗi cơ sở (giữ giá trị ghi đè theo cơ sở), không đọc lại cho từng lớp. Luật xếp nhóm và kết quả giữ nguyên. Hàm còn 29–33 ms (trước 116 ms); Tổng quan Lớp trên staging còn 499–543 ms.
  - `app.bckd_e_renew_months(p_branches, p_to)`: tái tục 12 tháng trong một lần quét. Chuỗi của M10, M11 và `app.bckd_t1_renew_series` dùng hàm này thay 12 lần gọi `app.bckd_e_renew`.
  - Mig 1074 (BC-2, anh yêu cầu 09:37 24/12): `app.bckd_e_renew_future(p_branches, p_to)` trả hai tháng sau tháng của `p_to` (k 12, 13) khi tháng đó còn ở tương lai: `chot` = phiếu đến hạn tháng đó đã chốt sớm, `due` = mọi em đến lượt (Chốt, Mất/Quá hạn, Đang mở, Chưa có phiếu như `app.bckd_e_due`; dừng học không tính). M10 trả thêm khoá `series_future` (tổng các cơ sở đang xem), `app.bckd_t1_renew_series` thêm `series_future` cho từng cơ sở; mỗi điểm `{month, value = chot ÷ due, n = due, chot, due, future: true}`. `series` 12 tháng giữ luật cũ.
  - Mig 1088 (màn «Tái tục, xem trước T+2», Chat 11:40 24/12): `app.report_renew_preview(p_tier, p_branch, p_to)`, một lần gọi cho cả màn, chạy ở cả T1 (mọi cơ sở trong phạm vi, cộng dồn) và T2 (một cơ sở), quyền như `app.report_business` (`app.bckd_scope`). Trả `series` (12 tháng luật cũ M10 + 2 tháng tới của 1074, có `chot`, `due`, `value`, `future`), `staff` (hai tháng tới theo NGƯỜI PHỤ TRÁCH phiếu: đến lượt, đã chốt sớm; em chưa có phiếu gom dòng `no_ticket`, cộng các dòng = cơ sở), `threshold_pct` (`bc_renew_bad_pct`). Hàm trong `app.bckd_e_renew_future_staff` (thu quyền).
  - Mig 1128 (tốc độ, Chat 10:46 28/12): `app.bckd_e_renew_future` và `app.bckd_e_renew_future_staff` dò hai tháng tới MỘT lần bằng `app.bckd_e_due_months` (mig 1072), trước đó mỗi tháng một lần `app.bckd_e_due`. Luật, cột trả về, quyền giữ y mig 1074, 1088. Đo staging (run 52222181585, lần ấm, kỳ tháng 12): report_business T1 TAI_TUC 817 → 572 ms; T2 CS2 355 → 282 ms; report_renew_preview T1 770 → 398 ms, T2 466 → 244 ms. Mã băm 151 lần gọi trước, sau y hệt. Kỳ tháng 11 chỉ còn một tháng tới nên không đổi. Bước đo: kiem-staging `do-bckd-1128`; pgTAP `1128_bckd_thang_toi_mot_lan.test.sql`.
  - M13: một lần gọi `app.bckd_e_active` cho ngày so sánh và 12 ngày cuối tháng.
- Không thêm chỉ mục: các cột lọc đã có chỉ mục.
- pgTAP `929_bckd_hieu_nang_tai_tuc_lop`: so từng hàm với bản mig 918 (chép trong bài) trên cùng dữ liệu giả.

## Bổ sung: Bảng lớp cùng tập «Lớp đang chạy»; thác nước không tính ghi danh nạp là «vào» (migration 930)
Chat chốt 05:24 22/12 sau soi BC-12 với dữ liệu thật (staging). Kiểm thử: `930_bckd_bang_lop_thac_nuoc.test.sql`.
- `app.report_class_table`: chỉ lớp Đã duyệt, không phải lớp mẫu, có ít nhất một em đang học hôm nay (cùng luật thẻ «Lớp đang chạy» của `app.bckd_t2_head` và M17 mig 923). Số «Xem cả N lớp» bằng số lớp đang chạy. Em đang học tính một lần cho cả bảng.
- `app.bckd_e_flow` (thác nước học sinh đang học, M13): chỉ bỏ sự kiện «vào lớp» do lần nạp tạo. Em cuối kỳ chỉ học bằng ghi danh nạp (`enrollment.legacy_ref` có giá trị) và mọi ghi danh đó tạo trên máy sau ngày đầu kỳ (`created_at` giờ VN) thì tính là đã học từ đầu kỳ, không tính «vào». Ghi danh nạp đã có trên máy từ trước kỳ tính như mọi ghi danh (bảo lưu về, quay lại, dừng trong các tháng sau vẫn đủ; Tester 05:34). Em có ghi danh mới thật vẫn tính vào. Thác nước vẫn cân (đầu kỳ + vào − rời = cuối kỳ). «Học sinh mới» ở Kết quả không đổi.
- Lấp đầy trên 100% (sĩ số vượt tối đa) là số thật, giữ nguyên.
- **Doanh số lịch sử (mig 934, Q-116):** `app.bckd_orders` và `app.bckd_lines` cộng thêm mỗi dòng `app.legacy_revenue` như một đơn Đã duyệt một dòng ghi danh: ngày = `revenue_on`, loại = `sale_kind` của file (MOI / TAI_TUC), không nhân viên, không nguồn, đã thu 0, không có sự kiện huỷ; dòng có khối chụp lúc nạp, gói `LICH_SU` «Doanh số lịch sử», giá gốc 0 (không vào M04 chiết khấu). Vì vậy M01, M03, chuỗi 12 tháng, luỹ kế theo ngày, T1 theo cơ sở tính luôn doanh số lịch sử. **M02 HS mới** (và `hs_new` của chuỗi 12 tháng) đếm HỌC SINH KHÁC NHAU trên cả hai nguồn qua `app.bckd_new_students(từ, đến, cơ sở, gồm lịch sử?)`: mỗi em góp dấu của tổng (+1 duyệt, −1 huỷ sau duyệt) trong kỳ / tháng: tổng > 0 là +1 (nhiều dòng Mới vẫn một em), < 0 là −1 (duyệt kỳ trước, huỷ kỳ này, A6.5). «Tỉ lệ chốt sau test» (`app.bckd_hs_new`) cũng đếm học sinh khác nhau nhưng KHÔNG cộng doanh số lịch sử (Chat 12:04). «Đã thu» chỉ đơn hệ thống. Chiều nguồn / nhân viên của M02 vẫn đếm dòng đơn hệ thống như cũ. Không áp: cohort (theo cơ hội), tái tục theo phiếu, bảng nhân viên (dòng lịch sử không có nhân viên), view doanh số mig 912.

## Bổ sung: «trong đó ONLINE» ở phễu; Lớp đang chạy chỉ đếm lớp nhóm (migration 936)
Anh OK Q-117, Q-118 lúc 11:38 22/12; Chat cấp số 936 lúc 12:18. Kiểm thử: `936_bckd_online_lop_nhom.test.sql` (918 sửa theo luật mới).
- **Q-117:** cột mới `app.opportunity.legacy_branch_code` (cơ sở gốc trong file nạp, ví dụ ONLINE). Cơ hội ONLINE vẫn thuộc cơ sở của nhân sự phụ trách (Q-98). Một cơ hội là ONLINE khi cơ sở gốc là ONLINE, hoặc mã nguồn / mã kênh nằm trong tham số `bc_online_source_codes` (mặc định KHONG: chưa mã nào).
  - `app.bckd_is_online(cơ sở gốc, nguồn, kênh)`, `app.bckd_online_counts(từ, đến, cơ sở[], bỏ nạp)` (cùng nhóm cơ hội của phễu, `app.bckd_cohort`), `app.bckd_attach_online` (gắn vào kết quả). Hàm con, không cấp cho ai.
  - Mig 1070 (tốc độ): `app.bckd_online_counts` đọc tham số `bc_online_source_codes` một lần cho cả câu và so mã ngay trong câu, không gọi `app.bckd_is_online` theo từng cơ hội. Luật và kết quả giữ nguyên. Tổng quan Tuyển sinh cả năm trên staging giảm từ 1.383 ms xuống 204 ms.
  - `app.report_business` phần TUYEN_SINH: `M05_SO_DAT_BUOC.online_count`; T1 thêm `by_branch[].online_count`. Giao diện: T1 dòng từng cơ sở «… · trong đó ONLINE: N»; T2 chân thẻ phễu. Không thêm thẻ.
- **Q-118:** `QUY_MO_LOP.value` = số **lớp nhóm** đang chạy (cũng là số «N lớp» ở dòng đầu Tổng quan). Thêm `private_students` (em khác nhau đang học ít nhất một lớp kèm riêng LR). `by_dim[].classes` chỉ lớp nhóm, thêm `private_classes`; hàng chỉ có kèm riêng hiện 0. «Học sinh trong lớp» giữ cả lượt kèm riêng; sĩ số TB, % lấp đầy chỉ lớp nhóm (như cũ). Thẻ «Lớp đang chạy» có dòng phụ «Kèm riêng: N học sinh đang học kèm».
- `app.report_class_table(p_branch, p_limit, p_offset, p_class_kind)`: thêm lọc loại lớp `NHOM` / `RIENG` (trống: mọi lớp; giá trị khác lỗi `HMT_BAO_CAO_LOAI_LOP_SAI`). Bản 3 tham số đã xoá. Bảng lớp có nút [Tất cả · Lớp nhóm · Kèm riêng].
- `app.bckd_mark_demo_opportunities(mã cơ sở, mã cơ hội[])` (hàm con, không cấp cho ai): đánh dấu `is_demo` cho cơ hội không có mã cũ cùng báo giá, đơn, phiếu thu, ghi danh nối với chúng (doanh số lọc theo dấu của đơn, học sinh đang học theo dấu của ghi danh). Chỉ staging: gọi cho 33 cơ hội tài khoản thử tạo ở CS1 (danh sách mã Migrate gửi 11:48 22/12).

## Đếm lớp theo nhóm Đại + Hình (migration 960, Q-130, anh OK 22/12)
- Lớp Toán tách hai lớp Đại + Hình cùng nhóm lớp (`app.class_group`) là MỘT lớp khi đếm số lớp, như Sheet (10A1 = 1 lớp). Lớp không có nhóm đếm như cũ.
- `app.bckd_e_scale_dims` (QUY_MO_LOP, «Lớp đang chạy», số lớp và sĩ số trung bình theo chiều): số lớp theo đơn vị `coalesce(group_id, id)`; học sinh của một nhóm đếm em khác nhau. Lấp đầy vẫn tính trên từng lớp Đại, Hình.
- Chiều môn của `app.bckd_e_scale_dims`: Đại số và Hình học gộp thành Toán, như Sheet (Chat 16:55 22/12).
- `app.bckd_t2_head`: thẻ «Lớp đang chạy» T2 đếm theo nhóm.
- `app.bckd_t1_m17`: tổng lớp và lớp cần chú ý theo nhóm; nhóm cần chú ý khi một lớp trong nhóm có vấn đề.
- `app.bckd_e_m16`: số lớp n và các ô VANG/VUA/DAY/CHUA_DAT đếm theo nhóm. Ô của nhóm là ô xấu nhất của các lớp trong nhóm (VANG, rồi DAY, rồi VUA, còn lại CHUA_DAT). Phần trăm và danh sách từng lớp giữ theo lớp.
- `app.report_class_table`: `total` đếm theo nhóm; thêm `row_total` (số dòng, mỗi lớp Đại, Hình một dòng); nút «Xem cả N lớp» của giao diện dùng số dòng.
- Không đổi: M13 (đã đếm em khác nhau), M14, M15.
- Kiểm thử: `supabase/tests/database/960_bckd_dem_lop_theo_nhom.test.sql`.

## Bổ sung: bước Chốt của phễu đếm cơ hội nạp ở L8; thẻ Lớp đang chạy hiện lại số lớp kèm riêng (migration 949)
Chat cấp số và chốt luật lúc 15:06 22/12. Kiểm thử: `949_bckd_chot_co_hoi_nap_l8.test.sql`.
- `app.bckd_cohort` (chép bản mig 917, chỉ đổi cột `closed`): cơ hội **nạp từ dữ liệu cũ** (`imported_at` có giá trị) đang ở giai đoạn L8, kể cả nhóm con L8D, là Chốt. Chốt tính theo ngày tạo như các bước khác; ngày tạo của cơ hội nạp là ngày gốc trong file (Q-60, mig 909). Cơ hội tạo trên hệ thống giữ luật cũ: có đơn Đã duyệt không phải đơn đầu kỳ.
  - Áp cho mọi chỗ dùng tập cơ hội của phễu: M05, M06, phễu theo nguồn, phễu theo nhân sự.
  - L8D nạp đã vào bước Chốt nên `is_l8d` của chúng là sai; ghi chú «chốt ngoài hệ thống» (L8D) không còn hiện cho các cơ hội này.
  - «Bỏ dữ liệu nạp» vẫn bỏ hẳn các cơ hội nạp.
- Thẻ «Lớp đang chạy» (Tổng quan, Chi tiết cơ sở) hiện lại dòng «N lớp nhóm · M kèm riêng» từ `group_classes`, `private_classes` (mig 936). Q-118 chỉ bỏ kèm riêng khỏi số lớn, không bỏ khỏi màn. Dòng «Kèm riêng: N học sinh đang học kèm» giữ nguyên.
## Bổ sung: «Số lớp cần chú ý» tách lớp nhóm và kèm riêng (migration 970, Soi UX báo cáo Lô 2 dòng 3)
- `app.bckd_t1_m17` (bản mig 963): `by_branch[]` thêm `group_total`, `group_bad`, `private_total`, `private_bad`. Lớp kèm riêng là loại `LR`, đơn vị lớp như `QUY_MO_LOP` (nhóm Đại + Hình là một lớp, mig 960). `value`, `total` giữ nghĩa cũ (cả hai loại).
- Giao diện Tổng quan ghi «x/12 lớp nhóm · y/z kèm riêng», cùng mẫu số với «Quy mô lớp». Kiểm thử: `970_bckd_m17_tach_lop_nhom_kem_rieng.test.sql`.

## Bổ sung: «Số lớp cần chú ý» đọc tham số một lần mỗi cơ sở (migration 1023, tốc độ)
- Đo 23/12 (`kiem-staging.yml`, bước `do-bckd-lop`): Tổng quan phần Lớp khoảng 1,1 giây, riêng `app.bckd_t1_m17` khoảng 660 ms, phần lớn do đọc tham số theo từng lớp và từng phiếu.
- `app.bckd_t1_m17` (chép bản 970): đọc 7 tham số (`bc_attend_window_days`, `bc_potential_months`, `bc_attend_good_pct`, `bc_attend_bad_pct`, `bc_renew_good_pct`, `bc_renew_bad_pct`, `bc_min_sample`) một lần mỗi cơ sở; trạng thái XẤU tính thẳng từ ngưỡng, cùng luật `app.bckd_rate_status`. Kết quả không đổi.
- Kiểm thử: `1023_bckd_m17_tham_so_mot_lan.test.sql` so JSON bản 970 với bản mới trên nhiều bộ tham số ghi đè theo cơ sở.

## Bổ sung: đánh dấu mẫu 14 học sinh thử trên cơ sở thật của staging (migration 954)
Chat giao lúc 15:47 22/12 (thư Migrate 15:32). Kiểm thử: `954_danh_dau_hoc_sinh_thu.test.sql`.
- `app.mark_demo_students(mã cơ sở, mã học sinh[])` (hàm con, không cấp cho ai): đặt `is_demo` cho học sinh đúng mã, đúng cơ sở, không có mã cũ; cho ghi danh của các em; cho đơn mà mọi dòng đều là của các em, và phiếu thu của các đơn đó. Đơn có dòng của em khác giữ nguyên. Chạy lại không đổi gì.
- Khối DO chỉ chạy ở STAGING: CS1 HSSTCS11..18, CS4 HSDM261214CS4A1..A6. Nơi khác không làm gì.

## Mig 1046: đếm số lớp theo từng lớp (anh chốt 14:03 23/12/2026)
- Lớp Toán đã tách Đại, Hình thì là HAI lớp. Gỡ cách đếm theo nhóm lớp của mig 960 ở `app.bckd_e_scale_dims`, `app.bckd_t2_head`, `app.bckd_t1_m17`, `app.bckd_e_m16`, `app.report_class_table` (vá thân đang chạy, giữ 963, 970, 1023).
- Sĩ số trung bình = lượt học sinh trong các lớp chung / số lớp chung (ở từng chiều và đầu thẻ; cột `group_students` của `bckd_e_scale_dims` nay là lượt). Số học sinh giữ không trùng. Lấp đầy, kèm riêng tách riêng, tái tục theo em không đổi. Chiều Môn vẫn gộp Đại, Hình thành Toán nhưng đếm từng lớp.
- Giao diện: «lớp nhóm» đổi thành «lớp chung»; bỏ chú thích «N lớp, M chấm» ở dải lấp đầy.
- Kiểm thử: `960_bckd_dem_lop_theo_nhom`, `970_bckd_m17_tach_lop_nhom_kem_rieng` sửa theo luật mới.

## Mig 1076: doanh số và học sinh mới theo chiều (BC-4, BC-7, BC-8; Chat 09:39 24/12)
- **`app.report_sales_breakdown(tầng, từ, đến, cơ sở?, so sánh?)`** (authenticated; quyền như `app.report_business` qua `app.bckd_scope`): dữ liệu cho màn «Doanh số, HS mới». Màn «So sánh nhân viên» dùng `app.report_staff_compare` (mig 1089), lấy cùng số qua `app.bckd_sale_dims`. Trả `{meta, totals, dims, source_close, source_months, staff_test}`.
  - `dims.source | channel | campaign | staff | grade | kind`: mỗi nhóm `{key, name, unset, new, renew, renew_out, hs, cmp_*}`. Không có nguồn, kênh, chiến dịch, nhân viên hay khối thì vào nhóm «Chưa ghi» (`key` null, `unset` true), đứng cuối. Mỗi chiều cộng lại bằng đúng `totals`, và `totals` khớp thẻ Doanh số, HS mới (`app.bckd_kq_raw`).
  - Khối: tiền dòng ghi danh theo khối. Phần chênh giữa tổng đơn và tổng dòng ghi danh vào «Chưa ghi». Học sinh mới: mỗi (cơ sở, học sinh) một lần, gắn chiều của đơn gần nhất trong kỳ.
  - `source_close`: cơ hội tạo trong kỳ và số đã chốt theo nguồn (cùng nhóm với phễu, `app.bckd_cohort`). `source_months`: doanh số tuyển mới theo nguồn từng tháng; số tháng là tham số **`bc_source_trend_months`** (mặc định 6). `staff_test`: HS đã test và HS mới theo nhân viên (tỉ lệ chốt sau test, cùng luật chỉ số 7).
- Hàm con (không cấp cho ai): `app.bckd_sale_events`, `app.bckd_sale_grade`, `app.bckd_sale_new_students`, `app.bckd_sale_dims`, `app.bckd_sale_source_close`, `app.bckd_sale_source_months`, `app.bckd_sale_staff_test`, `app.bckd_sale_breakdown_body`.
- «Cơ hội đang giữ» và tỉ lệ tái tục theo nhân viên không nằm ở hàm này: có ở `app.report_staff_compare` (mig 1089, mục bên dưới).

## Mig 1089: So sánh nhân viên (BC-5; Chat 12:30 24/12)

- `app.report_staff_compare(p_tier, p_from, p_to, p_branch default null)`: một lần gọi cho cả màn «So sánh nhân viên», chạy ở T1 (mọi cơ sở trong phạm vi) và T2 (một cơ sở), quyền như `app.report_business` (`app.bckd_scope`). Trả `meta` (kỳ, số ngày, ngày đã qua), `staff` (mỗi nhân viên một dòng), `total` (dòng tổng).
- Mỗi dòng: HS mới, DS mới, DS tái tục kèm mục tiêu (null: chưa đặt); tỉ lệ tái tục (`rate`, %), `rate_due`, `rate_chot`, mục tiêu tỉ lệ (`rate_target`, %); `tested`, `closed` (tỉ lệ chốt sau test); `open` (cơ hội đang giữ); trạng thái `hs_status`, `new_status`, `renew_status`, `rate_status`.
- Luật:
  - HS mới, DS mới, DS tái tục: cùng số của chiều «Nhân viên» màn Doanh số, HS mới (`app.bckd_sale_dims`, mig 1076).
  - Tỉ lệ tái tục = phiếu đã chốt ÷ phiếu đến lượt (tháng đến hạn trong kỳ, trừ dừng học), theo người phụ trách phiếu: cùng cách của mig 1075, 1088 (`app.bckd_renew_staff`).
  - Mục tiêu tỉ lệ kỳ nhiều tháng: trung bình có trọng số theo phiếu đến lượt từng tháng (như `app.bckd_renew_rate_target`); không có phiếu thì null.
  - Trạng thái: ba số cộng dồn so nhịp mục tiêu (`app.bckd_status_pace`); tỉ lệ so thẳng mục tiêu (% đạt, ngưỡng `bc_pace_good_pct`, `bc_pace_warn_pct`, cỡ mẫu `bc_min_sample`).
  - Dòng tổng: số của cả phạm vi (kể cả phiếu, đơn không có nhân viên), màn ghi «Cả cơ sở» hoặc «Cả công ty», không phải cộng các dòng; mục tiêu cộng mọi nhân viên; mục tiêu tỉ lệ của `app.bckd_renew_rate_target`.
- Hàm trong (thu quyền): `app.bckd_renew_staff`, `app.bckd_staff_targets4`, `app.bckd_staff_compare_row`, `app.bckd_staff_compare_body`.
- Không thêm bảng, tham số, chỉ mục.

## Bổ sung: Tổng quan công ty tải nhanh hơn, số không đổi (migration 1119, thư Chat 10:08 và 10:20 26/12)

- Không đổi luật, không đổi kết quả. Ba chỗ tính lặp được gom: `bckd_cohort_rows` tính khối cơ hội một lần (`materialized`); sáu hàm (`bckd_cohort`, `bckd_cohort_reach`, `bckd_kq_raw`, `bckd_orders`, `bckd_sale_staff_test`, `bckd_tested`) tính mốc giờ đầu, cuối kỳ một lần mỗi câu; `bckd_kq_raw` gom ngày L8D sớm nhất một lần theo cơ hội.
- `app.get_settings_numeric(p_keys text[]) → jsonb`: giá trị chung của nhiều tham số báo cáo trong một lần gọi (`{khoá: số}`). Chỉ nhân viên; chỉ khoá module `BAO_CAO` kiểu `INT`, `NUMERIC`; khoá khác `HMT_KHONG_CO_QUYEN`. Màn Tổng quan đọc 10 ngưỡng bằng hàm này thay 10 lần `get_setting_numeric`.

## Bổ sung: doanh số cũ có nguồn (migration 1120, thư Chat 18:51 26/12)

- Vì sao: báo cáo kinh doanh tháng 12 ghi toàn bộ doanh số học sinh mới của dữ liệu cũ là «Chưa ghi nguồn» dù sổ HSM có cột «Nguồn HS».
- `app.bckd_orders` (vá thân đang chạy): dòng `app.legacy_revenue` trả `source_code` của dòng thay vì trống. Mọi chiều nguồn đọc từ đây nhận nguồn của dòng cũ: M01 doanh số theo nguồn, `app.bckd_sale_events`, «Doanh số tuyển mới theo nguồn» từng tháng.
- `app.bckd_sale_new_students` (vá): học sinh mới từ dòng lịch sử lấy nguồn của dòng.
- Không đổi: số tiền, tổng, số học sinh mới, các chiều khác; dòng cũ không có nguồn (hoặc nguồn không khớp danh mục) vẫn ở nhóm «Chưa ghi». Nhân viên của dòng cũ vẫn trống.
- Kiểm thử `1120_doanh_so_cu_nguon_hs.test.sql`: so từng lời gọi `report_sales_breakdown` (T1, T2 CS4, CS5) và `report_business` (KET_QUA, TUYEN_SINH) giữa thân mới và thân cũ (đảo bản vá trong giao dịch): tổng, các chiều khác nguồn, chỉ số giống hệt; chiều nguồn cộng lại vẫn bằng tổng.
