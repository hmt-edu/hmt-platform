// Phần thuần của màn Chi tiết cơ sở (14.3): đổi số DB sang dạng bộ biểu đồ cần. DB trả tỉ lệ theo phần trăm (33.3), tiền theo đồng;
// bộ biểu đồ nhận tỉ lệ 0..1. Không tính lại số nghiệp vụ: chỉ đổi đơn vị, sắp xếp, chọn câu kết luận từ số DB đã tính.
import { statusOf, toTrieu, type Status } from '../charts/format';
import type {
  CohortGroup,
  DimRow,
  Section,
  StaffTarget,
  StepKey,
  StepRateRow,
  TuyenSinh,
} from './useT2Data';

/** Phần trăm của DB (33.3) → tỉ lệ (0.333); null giữ null. */
export const ratio = (pct: number | null | undefined): number | null =>
  pct == null ? null : pct / 100; // allow-number: đổi phần trăm sang tỉ lệ

/** Tên bước phễu, đúng chữ bản mẫu; bước đầu gọi «Lead» như Tổng quan công ty (Soi UX báo cáo Lô 3, dòng 8). */
export const STEP_LABEL: Record<StepKey, string> = {
  KHACH_MOI: 'Lead',
  CO_HOI: 'Cơ hội',
  HEN_TEST: 'Hẹn test',
  DA_TEST: 'Đã test',
  CHOT: 'Chốt',
};
export const STEP_ORDER: StepKey[] = ['KHACH_MOI', 'CO_HOI', 'HEN_TEST', 'DA_TEST', 'CHOT'];

/** Bước có tỉ lệ qua thấp nhất so trung bình hệ thống (để viết câu kết luận); thiếu số thì null. */
export function worstStep(rates: StepRateRow[]): StepRateRow | null {
  let worst: StepRateRow | null = null;
  let gap = Infinity;
  for (const r of rates) {
    if (r.value == null || r.system_avg == null) continue;
    const g = r.value - r.system_avg;
    if (g < gap) {
      gap = g;
      worst = r;
    }
  }
  return worst;
}

/** Hàng chiều (nhân viên, nguồn…) đã sắp số lớn trước; tên trống thì «Chưa ghi». */
export function dimRows(
  rows: DimRow[] | null | undefined,
): { name: string; v: number; st: Status | null; n: number | null }[] {
  return (rows ?? []).map((r) => ({
    name: r.name ?? 'Chưa ghi',
    v: r.value,
    st: statusOf(r.status ?? null),
    n: r.n ?? null,
  }));
}

/** Luỹ kế theo ngày từ chuỗi DB [{day, value}] (đã luỹ kế ở DB). */
export const cumValues = (daily: { value: number }[] | null | undefined): number[] =>
  (daily ?? []).map((d) => d.value);

/** Nhãn nhóm cohort theo kiểu kỳ: ngày «21/12», tuần «T 14/12», tháng «12/2026». */
export function cohortLabel(start: string, grain: 'NGAY' | 'TUAN' | 'THANG'): string {
  const [y, m, d] = start.split('-');
  if (grain === 'THANG') return `${m}/${y}`;
  if (grain === 'TUAN') return `Tuần ${d}/${m}`;
  return `${d}/${m}`;
}

/** Hàng bản đồ nhiệt: tỉ lệ 0..1; nhóm trước ngày có lịch sử giai đoạn thì ghi chú thay ô. */
export function heatRows(groups: CohortGroup[], grain: 'NGAY' | 'TUAN' | 'THANG') {
  return groups.map((g) => ({
    label: cohortLabel(g.start, grain),
    n: g.n,
    vals: g.vals.map((v) => ratio(v)),
    ...(g.pre ? { pre: 'Trước khi hệ thống ghi lịch sử giai đoạn' } : {}),
  }));
}

/**
 * Ngưỡng «nhóm nhỏ» cho HeatGrid suy từ cờ small của DB (DB so với tham số bc_min_sample): lớn hơn cỡ nhóm nhỏ lớn nhất,
 * không vượt cỡ nhóm đủ nhỏ nhất. Màn không đọc trực tiếp tham số nên không in con số ngưỡng.
 */
export function smallThreshold(groups: CohortGroup[]): number {
  const small = groups.filter((g) => !g.pre && g.small).map((g) => g.n);
  return small.length ? Math.max(...small) + 1 : 0;
}

/** Câu kết luận cohort theo bản mẫu: so trung bình các nhóm gần nhất với các nhóm trước ở cột k (cột 2 hoặc cột cuối). */
export function cohortTitle(groups: CohortGroup[], unit: string, target: string): string {
  const k = Math.min(2, Math.max(0, (groups[0]?.vals.length ?? 1) - 1));
  // Nhóm không có cơ hội nào (n = 0) không có tỉ lệ: bỏ khỏi trung bình, kẻo kéo câu kết luận về 0%.
  const full = groups
    .filter((g) => !g.pre && g.n > 0 && g.vals[k] != null)
    .map((g) => (g.vals[k] ?? 0) / 100); // allow-number: phần trăm sang tỉ lệ
  if (full.length < 3) return `Chưa đủ nhóm để so tốc độ ${target}`; // allow-number: cần ít nhất 1 nhóm cũ và 2 nhóm gần
  const recent = full.slice(-2);
  const old = full.slice(0, -2);
  const avg = (a: number[]) => a.reduce((x, y) => x + y, 0) / a.length;
  const a1 = avg(old);
  const a2 = avg(recent);
  const pct = (v: number) => `${Math.round(v * 100)}%`; // allow-number: in phần trăm
  return a2 < a1 * 0.9 // allow-number: chậm hơn 10% thì báo, như bản mẫu
    ? `Các nhóm ${unit} gần nhất ${target} chậm hơn: sau ${k} ${unit} đạt ${pct(a2)}, trước đó ${pct(a1)}`
    : `Tốc độ ${target} ổn định: sau ${k} ${unit} đạt khoảng ${pct((a1 + a2) / 2)}`;
}

/** Phần trăm DB (khác null) → tỉ lệ 0..1. */
export const pct01 = (pct: number): number => pct / 100; // allow-number: đổi phần trăm sang tỉ lệ

/** Tỉ lệ 0..1 → bề rộng CSS «x%». */
export const pctCss = (r: number): string => `${r * 100}%`; // allow-number: đổi tỉ lệ sang phần trăm CSS

/** Tháng «YYYY-MM-DD» → «MM/YY» như trục 12 tháng của bản mẫu. */
export const monthShort = (d: string): string => `${d.slice(5, 7)}/${d.slice(2, 4)}`;

/** Mã khối (K06) → «Khối 6»; thiếu khối thì «Chưa có khối». Chỉ đổi chữ hiển thị. */
export function gradeLabel(code: string | null | undefined): string {
  if (!code) return 'Chưa có khối';
  const m = /^K0*(\d+)$/.exec(code);
  return m ? `Khối ${m[1]}` : code;
}

/** Học sinh vào trong kỳ (mã của app.bckd_e_flow, mig 918), đúng thứ tự thác nước. */
export const FLOW_IN: [string, string][] = [
  ['MOI', 'Học sinh mới'],
  ['CHUYEN_DEN', 'Chuyển đến'],
  ['BAO_LUU_VE', 'Hết bảo lưu'],
  ['QUAY_LAI', 'Quay lại học'],
];
/** Học sinh rời trong kỳ. */
export const FLOW_OUT: [string, string][] = [
  ['HET_GIO', 'Hết giờ, không tái tục'],
  ['DUNG', 'Dừng giữa chừng'],
  ['BAO_LUU', 'Bảo lưu'],
  ['CHUYEN_DI', 'Chuyển cơ sở'],
  ['KHAC', 'Khác'],
];
/** Nhóm chuyên cần của phiếu tái tục (trạng thái DB chấm theo ngưỡng chuyên cần). */
export const RENEW_ATTEND: [string, string][] = [
  ['TOT', 'Chuyên cần tốt'],
  ['CHU_Y', 'Chuyên cần chú ý'],
  ['XAU', 'Chuyên cần thấp'],
  ['CHUA_CO', 'Chưa có điểm danh'],
];

/** Chú thích hai định nghĩa khác nhau (mig 917): phễu đếm theo nhóm cơ hội tạo trong kỳ (concept mục 6.1),
 *  «HS đã test» đếm học sinh có phiếu test hoàn thành lần đầu trong kỳ; nên hai số không bằng nhau. */
// Soi UX báo cáo Lô 2: «Đã test», «Chốt» của phễu và «Học sinh mới», «Phiếu test hoàn thành» khác nguồn nên ghi rõ ngay dưới số.
export const FUNNEL_NOTE =
  'Phễu tính trên các cơ hội được tạo trong kỳ: Đã test = cơ hội đã qua bước test, Chốt = cơ hội đó đã có đơn duyệt (Học sinh mới đếm mọi đơn Mới duyệt trong kỳ)';
export const TESTED_NOTE =
  'Học sinh có phiếu test hoàn thành lần đầu trong kỳ (khác «Đã test» của phễu: cơ hội đã qua bước test)';

/** Dữ liệu cho CumChart: DB trả tiền theo đồng, biểu đồ vẽ theo triệu (như bản mẫu). Không có mục tiêu thì 0. */
export function cumInput(cumDong: number[], targetDong: number | null, forecastDong: number) {
  return {
    cum: cumDong.map(toTrieu),
    target: targetDong == null ? 0 : toTrieu(targetDong),
    forecast: toTrieu(forecastDong),
  };
}

/**
 * Nhãn ngắn của mức học lực (bản mẫu: Xuất sắc, Giỏi, Khá…): tên nhóm con L6C–L6G trong danh mục có tiền tố chung
 * «Đã tham gia test, học …»; bỏ tiền tố, viết hoa chữ đầu. Tên không theo mẫu thì giữ nguyên; không có tên: «Chưa xếp loại».
 */
export function levelShort(name: string | null | undefined): string {
  if (!name) return 'Chưa xếp loại';
  const m = /^Đã tham gia test, học (.+)$/u.exec(name);
  const t = m?.[1] ?? name;
  return t.charAt(0).toUpperCase() + t.slice(1);
}

/** Dải công thức Kết quả dùng CÙNG định nghĩa với phễu (Chat 01:27 22/12, sau Ra soát «183%»): cơ hội tạo trong kỳ đạt
 *  bước Đã test (M05) × tỉ lệ qua bước Chốt (M06) ≈ số chốt (M05). KPI «HS mới» giữ nguyên; khác số chốt thì có một dòng chú thích. */
export const CLOSE_GAP_NOTE = 'HS mới gồm cả chốt không qua test trong kỳ';
export function closeFormula(
  ts: Section<TuyenSinh> | undefined,
  hsNew: number | null | undefined,
): { tested: number | null; rate: number | null; closed: number | null; gap: boolean } {
  const m5 = ts?.metrics.M05_SO_DAT_BUOC;
  const count = (step: string) => m5?.value.find((x) => x.step === step)?.count ?? null;
  const tested = m5 ? (count('DA_TEST') ?? 0) : null;
  const closed = m5 ? (count('CHOT') ?? 0) : null;
  const rate = ratio(ts?.metrics.M06_TI_LE_QUA_BUOC.value.find((r) => r.step === 'CHOT')?.value);
  return { tested, rate, closed, gap: closed != null && hsNew != null && closed !== hsNew };
}

/** Hàng của thẻ «Nhân viên × 3 mục tiêu»: ba ô HS mới, DS mới, DS tái tục; tiền đổi sang triệu như các thẻ khác. Trạng thái lấy từ DB. */
export function staffRows(
  list: StaffTarget[],
): { name: string; cells: { v: number; target: number | null; st: Status | null }[] }[] {
  return list.map((p) => ({
    name: p.name ?? 'Chưa rõ tên',
    cells: [
      { v: p.hs, target: p.hs_target, st: statusOf(p.hs_status) },
      {
        v: toTrieu(p.new),
        target: p.new_target == null ? null : toTrieu(p.new_target),
        st: statusOf(p.new_status),
      },
      {
        v: toTrieu(p.renew),
        target: p.renew_target == null ? null : toTrieu(p.renew_target),
        st: statusOf(p.renew_status),
      },
    ],
  }));
}

/** Câu kết luận: số nhân viên chậm nhịp HS mới (trạng thái Chú ý hoặc Xấu) trên số nhân viên có mục tiêu HS mới. */
export function staffTitle(list: StaffTarget[]): string {
  const withTarget = list.filter((p) => p.hs_target != null);
  if (withTarget.length === 0) return 'Chưa có mục tiêu HS mới của nhân viên trong kỳ';
  const lag = withTarget.filter((p) => p.hs_status === 'CHU_Y' || p.hs_status === 'XAU').length;
  return `${lag} / ${withTarget.length} nhân viên đang chậm nhịp HS mới`;
}
