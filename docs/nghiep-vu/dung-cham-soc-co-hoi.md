# Dừng chăm sóc / Chăm sóc lại / Tái khai thác cơ hội (TS-08, mig 895, 896)

Nguồn: anh Trường chốt Q-46 (tên), Q-47 (lý do hai cấp) ngày 18/12/2026; Chat duyệt kế hoạch 22:52 18/12 (C1, C7).
Cơ hội có trạng thái chăm sóc tách khỏi giai đoạn: `care_status` = `active` (Đang chăm sóc) / `lost` (Dừng chăm sóc).
Dừng chăm sóc KHÔNG đổi giai đoạn, nhóm con; báo cáo chuyển đổi theo giai đoạn không đổi.

## Danh mục
- `OPP_STOP_REASON_GROUP` «Nhóm lý do dừng chăm sóc» (8 nhóm) → `OPP_STOP_REASON` «Lý do dừng chăm sóc» (19 lý do). Danh mục mở, sửa ở QT-07.
- `extra.suggest_substages`: các nhóm con mà lý do được điền sẵn trong hộp «Dừng chăm sóc». Chưa có ô sửa trên QT-07 (đổi bằng migration).
- `extra.system = true`: lý do hệ thống («Hệ thống › Chuyển tái khai thác»), không chọn tay (HMT_LY_DO_HE_THONG).
- «Khác › Khác» bắt ghi chú (requires_note).
- Mục kỹ thuật `TEST_CANCEL_REASON.DUNG_CHAM_SOC` «Cơ hội dừng chăm sóc»: lý do huỷ phiếu test khi dừng, Ngừng sẵn (không hiện ở ô chọn tay), không nối nhóm con.

## Hàm
| Hàm | Ai gọi | Việc | Mã lỗi |
|---|---|---|---|
| `app.opportunity_care_info(p_id)` | OPPORTUNITY · XEM | Một lần gọi cho trang cơ hội và hộp «Dừng chăm sóc»: trạng thái, lý do đã dừng, lý do gợi ý theo nhóm con, số sẽ huỷ kèm (lịch hẹn, phiếu test, báo giá, đơn), chỗ chặn, cảnh báo «đã chốt đơn trên Sheet cũ» (L8D), mã cơ hội đang chăm sóc trùng (khi đang dừng). | HMT_KHONG_TIM_THAY, HMT_KHONG_CO_QUYEN |
| `app.stop_opportunity_care(p_id, p_reason_code, p_note)` | OPPORTUNITY · SUA | Dừng chăm sóc, huỷ kèm trong cùng giao dịch, ghi chú hệ thống «Dừng chăm sóc. Lý do: Nhóm › Lý do.» | HMT_BAN_GHI_DA_GOP, HMT_CO_HOI_DUNG_CHAM_SOC, HMT_THIEU_LY_DO, HMT_LY_DO_SAI, HMT_LY_DO_HE_THONG, HMT_THIEU_GHI_CHU, HMT_CO_HOI_CO_DON_DA_DUYET, HMT_PHIEU_DANG_DO, và lỗi của hàm huỷ đơn/báo giá |
| `app.resume_opportunity_care(p_id)` | OPPORTUNITY · SUA | Chăm sóc lại, giữ giai đoạn; không mở lại những gì đã huỷ kèm. | HMT_BAN_GHI_DA_GOP, HMT_CO_HOI_DANG_CHAM_SOC, HMT_TRUNG_CO_HOI_DANG_CHAM_SOC |
| `app.stop_opportunity_care_internal(…, p_system)` | nội bộ | Bản dùng chung; `p_system = true` cho phép lý do hệ thống (hàm Tái khai thác, mig 896). | |
| `app.opp_cancel_open_work`, `app.opp_stop_blocker`, `app.opp_stop_suggestion`, `app.opp_same_student`, `app.opp_active_duplicate_code` | nội bộ | Hàm con. | |

## Luật
- **C1:** có đơn **Đã duyệt** → chặn. Đơn Nháp, Đã trình, báo giá Nháp/Đã gửi → huỷ kèm qua `app.cancel_order` / `app.cancel_quotation` sẵn có, nên giữ luật R-TIEN-38 (đơn Nháp chỉ người lập huỷ; đơn Đã trình chỉ người duyệt huỷ). Người bấm không đủ quyền huỷ đơn thì cả lần dừng bị chặn với lỗi của hàm huỷ đơn. L8D (đơn chốt trên Sheet cũ) vẫn dừng được, hộp cảnh báo một dòng.
- Phiếu test Đang test / Chờ giáo viên nhận xét → chặn (HMT_PHIEU_DANG_DO). Phiếu Nháp huỷ kèm, không đổi nhóm con L5.
- Lịch hẹn Chưa làm huỷ kèm (lý do «Khác», ghi chú «Cơ hội dừng chăm sóc: <lý do>»); «Lịch hẹn kế tiếp» tự về trống.
- **C7 (cùng phụ huynh + học sinh):** so em đầu của hai cơ hội: cả hai có hồ sơ học sinh thì so mã hồ sơ; không thì so tên (bỏ dấu, viết thường) và năm sinh nếu cả hai có; cả hai chưa có tên em thì coi là cùng. Khoá dòng phụ huynh khi kiểm.
- Cơ hội đang dừng (trigger ở bảng, mọi hàm đều bị chặn, migration được bỏ qua): không đổi giai đoạn, nhóm con, cơ sở; không tạo lịch hẹn, phiếu test, báo giá, đơn; không mở lại lịch hẹn, phiếu đã huỷ. Giao người phụ trách, người hỗ trợ khác được mà không mở lại chăm sóc (mig 898, Chat quyết 19/12). Ghi chú, xem, sửa thông tin hồ sơ vẫn được.

## Tái khai thác (mig 896, Q-48 sửa 22:28 18/12; Chat duyệt C5, C6, C7)
- Loại nguồn thêm 4 mục Renew (`RENEW_MARKETING`, `RENEW_TELEMARKETING`, `RENEW_EVENT`, `RENEW_BAN_GIAM_DOC`), `extra.renew_of` = loại gốc; loại gốc Ngừng thì bản Renew Ngừng theo. Nguồn và Kênh giữ như cơ hội gốc: luật «nguồn thuộc loại nguồn» của cơ hội cho loại Renew nhận nguồn của loại gốc. Lead không nhận loại Renew.
- Cơ hội thêm `opportunity_kind` (NEW Mới / RENEW Tái khai thác) và `renewed_from_id`.

| Hàm | Ai gọi | Việc | Mã lỗi (từng dòng, vào danh sách bỏ qua) |
|---|---|---|---|
| `app.renew_opportunities(p_ids, p_owner_id)` | OPPORTUNITY · SUA + TAO (giao người khác: GIAO_VIEC) | Một hoặc hàng loạt (tối đa `list_page_size_max`). Đang chăm sóc thì tự Dừng chăm sóc lý do «Chuyển tái khai thác» (huỷ kèm như trên); đang dừng thì giữ lý do cũ. Tạo cơ hội mới ở L1, loại Renew tương ứng (Renew của Renew giữ nguyên), chiến dịch trống, chép danh sách em; không chép lịch hẹn, phiếu test, báo giá. Ghi chú hệ thống ở cả hai cơ hội. Trả `{created, skipped}`. | HMT_KHONG_CO_QUYEN, HMT_BAN_GHI_DA_GOP, HMT_CO_HOI_CO_DON_DA_DUYET, HMT_PHIEU_DANG_DO, HMT_TRUNG_CO_HOI_DANG_CHAM_SOC, HMT_NGUOI_PHU_TRACH_SAI; cả lần: HMT_THIEU_THONG_TIN, HMT_QUA_NHIEU_DONG |
| `app.renew_one_opportunity`, `app.renew_source_type` | nội bộ | Hàm con. | |

- **C6:** người phụ trách = người chọn chung (hàng loạt); không chọn thì người cũ nếu còn hoạt động ở cơ sở; không thì người bấm.
- **C5 (`report.lead_funnel`):** cột `opportunities` không đếm cơ hội Renew; cột `opportunities_won` đếm LEAD có cơ hội (gốc hoặc Renew nối tiếp) ở L8, mỗi lead một lần.
- Báo cáo marketing đếm theo loại nguồn thường (Marketing…), loại Renew riêng nên không lẫn.

## Chưa làm
- Lọc, Group By, xuất theo «Chăm sóc», «Loại cơ hội», «Lý do dừng» và mặc định danh sách/Kanban chỉ Đang chăm sóc: mig 897 (sau mig 893 của Code A).
- Ô Loại nguồn ở màn tạo/sửa lead, cơ hội phải ẩn 4 loại Renew (làm ở PR giao diện).

## Lọc, nhóm, xuất theo Chăm sóc (mig 897)

- `app.list_opportunities`, `app.opportunity_board`, `app.opportunity_group_counts`, `app.export_opportunities` nhận thêm khoá lọc `care_status` (`active`, `lost`), `opportunity_kind` (`NEW`, `RENEW`), `stop_reason_group`, `stop_reason`; hai lý do lọc được giá trị trống qua `empty_fields`. Nhóm được theo bốn trường này.
- Không truyền `care_status` thì máy chủ trả cả hai loại. Màn Cơ hội luôn gửi một trong ba lựa chọn «Chăm sóc»: Đang chăm sóc (mặc định), Dừng chăm sóc, Tất cả; mở từ một Lead thì mặc định Tất cả.
- Cơ hội đã dừng hiện dòng mờ và nhãn «Dừng chăm sóc» cạnh Stage, cả trên thẻ Kanban.
