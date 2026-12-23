# Báo cáo Khối Kinh doanh: ghi chú cho Code (bản mẫu, 21/12/2026)

`Dashboard-HMT-ban-mau.html` là bản mẫu anh Trường OK lúc 16:03 21/12/2026 (Q-91). Giao diện Báo cáo Kinh doanh dựng đúng theo bản mẫu này: bố cục, biểu đồ, màu, hiệu ứng, sidebar dọc. Số trong bản mẫu là số minh hoạ (tên cơ sở, tên nhân viên đều giả), không chép vào code hay test. Số thật lấy từ `app.report_business` (mig 917–919).

## Đã có trong code (14.1)
- Khung: `src/pages/bao-cao-kd/ReportShell.tsx`, đường dẫn `/crm/bao-cao-kd/tong-quan` (BC-11, Tầng 1) và `/crm/bao-cao-kd/co-so` (BC-12, Tầng 2). Vẫn trong cổng CRM, thay khung CRM bằng khung của bản mẫu; logo bấm về CRM.
- CSS: `src/pages/bao-cao-kd/bc.css`, chép nguyên từ thẻ `<style>` của bản mẫu, mọi bộ chọn gói trong lớp gốc `.bc`; tối là `.bc.dark`. Không sửa màu trong file này nếu Design chưa đổi bản mẫu.
- Bộ biểu đồ dùng chung: `src/pages/bao-cao-kd/charts/`. Mỗi hàm `draw*` của bản mẫu thành một component React vẽ SVG:

| Bản mẫu | Component |
|---|---|
| drawProgress | `ProgressChart` |
| drawHBars | `HBarsChart` |
| drawStack100 | `Stack100Chart` |
| drawStackCols | `StackColsChart` |
| drawStepRates | `StepRatesChart` |
| drawStaff | `StaffChart` |
| drawLines | `LinesChart` |
| drawSpark | `SparkChart` |
| drawCum | `CumChart` |
| drawFunnel | `FunnelChart` |
| drawDots | `DotsChart` |
| drawWaterfall | `WaterfallChart` |
| drawStrip | `StripChart` (ngưỡng gộp/mở lớp truyền vào, lấy từ tham số) |
| drawSM12 | `SmallMultiples12` |
| drawHeat, chú giải cohort | `HeatGrid`, `HeatLegend` |
| card, seg, dp, darr, kpiCell, runCounts | `ChartCard`, `Seg`, `DeltaPill`, `DeltaArrow`, `KpiCell`/`KpiStrip`, `CountUp` |
| showTip | `TipProvider` + `useTipProps` |

- Màn 14.2 (Tầng 1) và 14.3 (Tầng 2) đổ thẻ vào `ReportSection` của `ReportPages.tsx`, đọc bộ lọc qua `useReport()`.

## Chỗ khác bản mẫu (có chủ đích)
- **Màu cơ sở:** bản mẫu có 4 màu (`--cs1..4`); code thêm `--cs5` (xanh thép) và `--cs6` (mận) theo Chat 17:27 21/12, tránh đỏ, cam, hổ phách, xanh lá của trạng thái. Màu cố định theo số trong mã cơ sở (CS5 → `--cs5`), không xoay theo thứ tự hiện. Mã quá 6 thì quay vòng theo số mã. Sửa màu ở `bc.css`.
- **Màu chàm `#4F46E5`** của bản mẫu chỉ dùng trong khung báo cáo, khác cam HMT của CRM (anh OK bản mẫu).
- **Font:** dùng Inter có sẵn trong bản build, không gọi Google Fonts như bản mẫu.
- **Ô Kỳ:** chọn được tháng đang chạy và 11 tháng trước (bản mẫu minh hoạ 3 tháng).
- **Dải lọc:** chữ «Số liệu đến…» do màn báo, vì số tính trực tiếp, không chạy theo lô 07:00 như bản mẫu ghi.
