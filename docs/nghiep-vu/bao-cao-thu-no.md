# BC-1 Báo cáo Thu nợ (mig 1077, 24/12/2026)

Màn Thu nợ của Khối Kinh doanh (anh duyệt bản mẫu 09:53 24/12, Q-175). Hàm đọc: `app.report_debt(p_tier, p_branch, p_month)`.

- **Quyền:** như `app.report_business`: `app.bckd_scope` (T1 Tổng quan: BC_KD_TONG_QUAN · Xem; T2 Chi tiết cơ sở: BC_KD_CO_SO · Xem, bắt buộc một cơ sở thuộc phạm vi; bỏ cơ sở trong `bc_excluded_branches`).
- **N1 khớp màn Công nợ (TC-13):** cùng tập đơn (Đã duyệt, chưa chuyển phí), cùng đợt có hạn, cùng cách chia tiền đã thu vào đợt theo thứ tự đợt. Hàm trong `app.debt_installments` chép đúng công thức của `app.list_receivables`; bài kiểm so hai số.
- **N2 tuổi nợ:** Chưa đến hạn (hạn từ hôm nay), 1–30, 31–60, trên 60 ngày. Mốc là tham số `debt_aging_band_1_days`, `debt_aging_band_2_days`.
- **N3 nhân viên:** người phụ trách đơn = người phụ trách cơ hội hoặc phiếu tái tục của đơn (như doanh số, `app.bckd_orders`); đơn không có thì người tạo đơn (Chat chốt 10:39 24/12). Ba định nghĩa N3, N4, N5 Chat đã duyệt.
- **N4 nợ thu được:** phần tiền vào trong tháng rơi vào đợt đã quá hạn lúc thu (`app.debt_payment_slices`: mọi khoản tiền vào dương như số đã thu của Công nợ, kể cả khoản cấn số dư vào đơn; ngày tiền vào là ngày thu của phiếu thu, khoản cấn số dư lấy ngày dòng sổ số dư; chia theo thứ tự ngày thu rồi thứ tự đợt). Khoản đã đảo và khoản đảo của nó bỏ cả hai (đảo luôn trọn khoản, mig 180), nên «thu, đảo, thu lại» chỉ tính một lần (Chat 11:00 24/12).
- **N5 thu đúng hạn:** tiền các đợt có hạn trong tháng (tới hôm nay) đã thu trước hoặc đúng ngày hạn ÷ tiền các đợt đó; không có đợt thì trống.
- **N6, N7:** chuỗi `debt_report_months` tháng (mặc định 6); bảng «Khoản cần gọi trước» `debt_report_top_rows` đợt quá hạn lâu nhất (mặc định 5).
- Kết quả: `meta`, `totals` (owed, owed_students, overdue, collected, collected_students, collected_prev, ontime_rate, ontime_rate_prev), `aging`, `by_staff`, `by_branch`, `collected_months`, `top_overdue`.
- Kiểm thử: `supabase/tests/database/1077_bao_cao_thu_no.test.sql`.
