// Điều hướng và bộ lọc của khung Báo cáo Kinh doanh (hàm thuần, có kiểm thử).
// Concept mục 7 (design/hmt-canvas-baocao/): sidebar Khối → Loại báo cáo → Phần; dải lọc Cơ sở · Kỳ · So với nằm trong URL.

/** Hai loại báo cáo: Tầng 1 Tổng quan công ty, Tầng 2 Chi tiết cơ sở. */
export type Tier = 't1' | 't2';

/** Đường dẫn của từng loại báo cáo (dưới /crm). */
export const TIER_PATH: Record<Tier, string> = {
  t1: '/crm/bao-cao-kd/tong-quan',
  t2: '/crm/bao-cao-kd/co-so',
};

/** Mục menu CRM của từng loại báo cáo (crmMenu.ts, BC-11 và BC-12). */
export const TIER_SLUG: Record<Tier, string> = {
  t1: 'bao-cao-kd/tong-quan',
  t2: 'bao-cao-kd/co-so',
};

/** Phân hệ quyền của từng loại báo cáo (mig 917). */
export const TIER_MODULE: Record<Tier, string> = { t1: 'BC_KD_TONG_QUAN', t2: 'BC_KD_CO_SO' };

/** Bốn phần của một báo cáo, theo thứ tự trên trang. */
export const SECTIONS = [
  { key: 'ketqua', label: 'Kết quả' },
  { key: 'tuyensinh', label: 'Tuyển sinh' },
  { key: 'taituc', label: 'Tái tục & quy mô' },
  { key: 'lop', label: 'Lớp' },
] as const;
export type SectionKey = (typeof SECTIONS)[number]['key'];

export const isSection = (v: string | null | undefined): v is SectionKey =>
  SECTIONS.some((s) => s.key === v);

/** Mã định danh của khối phần trên trang (để cuộn tới và đánh dấu khi cuộn). */
export const sectionId = (tier: Tier, key: SectionKey): string => `${tier}-${key}`;

/** So với: kỳ trước cùng số ngày, hoặc cùng kỳ năm trước. Giá trị là p_cmp của app.report_business. */
export type Compare = 'prev' | 'yoy';
const COMPARE_PARAM: Record<Compare, string> = { prev: 'thang-truoc', yoy: 'cung-ky' };
export const COMPARE_LABEL: Record<Compare, string> = {
  prev: 'Kỳ trước',
  yoy: 'Cùng kỳ năm trước',
};
export const COMPARE_MENU_LABEL: Record<Compare, string> = {
  prev: 'Kỳ trước (cùng số ngày)',
  yoy: 'Cùng kỳ năm trước',
};

/** Số tháng chọn được ở ô Kỳ (tháng đang chạy và các tháng trước). */
export const MONTHS_BACK = 12;

/** Tháng YYYY-MM. */
export type MonthKey = string;

const MONTH_RE = /^(\d{4})-(\d{2})$/;

/** Ngày hôm nay theo giờ Việt Nam, dạng YYYY-MM-DD. */
export function vnToday(now: Date = new Date()): string {
  return new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Ho_Chi_Minh',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(now);
}

export const monthOf = (isoDay: string): MonthKey => isoDay.slice(0, 7);

/** Số ngày của tháng. */
export function daysIn(month: MonthKey): number {
  const m = MONTH_RE.exec(month);
  if (!m) return 0;
  return new Date(Date.UTC(Number(m[1]), Number(m[2]), 0)).getUTCDate();
}

/** Lùi `n` tháng. */
export function shiftMonth(month: MonthKey, n: number): MonthKey {
  const m = MONTH_RE.exec(month);
  if (!m) return month;
  const d = new Date(Date.UTC(Number(m[1]), Number(m[2]) - 1 - n, 1));
  return `${d.getUTCFullYear()}-${String(d.getUTCMonth() + 1).padStart(2, '0')}`;
}

/** «hh:mm dd/mm» theo giờ Việt Nam. */
function vnTimeDay(at: Date): string {
  const p = Object.fromEntries(
    new Intl.DateTimeFormat('en-GB', {
      timeZone: 'Asia/Ho_Chi_Minh',
      hour: '2-digit',
      minute: '2-digit',
      day: '2-digit',
      month: '2-digit',
      hourCycle: 'h23',
    })
      .formatToParts(at)
      .map((x) => [x.type, x.value]),
  );
  return `${p.hour}:${p.minute} ${p.day}/${p.month}`;
}

/**
 * Dòng đầu khung: «Số liệu tới hh:mm dd/mm» = lúc tải số xong (số liệu lấy tới hôm nay). MỘT mốc duy nhất cả màn,
 * phụ đề các màn không ghi ngày nữa (Chat 00:44 22/12, sau Tester #1571). Chưa tải xong lần nào thì không có dòng.
 */
export function updateLine(loadedAt: Date | null): string | null {
  return loadedAt ? `Số liệu tới ${vnTimeDay(loadedAt)}` : null;
}

/** «Tháng 12/2026». */
export function monthLabel(month: MonthKey): string {
  const m = MONTH_RE.exec(month);
  return m ? `Tháng ${Number(m[2])}/${m[1]}` : month;
}

/** «T12». */
export function monthShort(month: MonthKey): string {
  const m = MONTH_RE.exec(month);
  return m ? `T${Number(m[2])}` : month;
}

/** Các tháng chọn được ở ô Kỳ, mới nhất trước. */
export function monthChoices(today: string): MonthKey[] {
  const cur = monthOf(today);
  return Array.from({ length: MONTHS_BACK }, (_, i) => shiftMonth(cur, i));
}

/**
 * Khoảng ngày của kỳ: từ ngày 1 tới cuối tháng; tháng đang chạy thì tới hôm nay (partial).
 * `pace` là phần tháng đã qua (nhịp hôm nay), 1 khi tháng đã hết.
 */
export function periodOf(
  month: MonthKey,
  today: string,
): { from: string; to: string; partial: boolean; days: number; elapsed: number; pace: number } {
  const days = daysIn(month);
  const partial = monthOf(today) === month;
  const elapsed = partial ? Number(today.slice(8, 10)) : days;
  const to = partial ? today : `${month}-${String(days).padStart(2, '0')}`;
  return { from: `${month}-01`, to, partial, days, elapsed, pace: days ? elapsed / days : 1 };
}

/** Bộ lọc của báo cáo. `branch` là mã cơ sở (chỉ Tầng 2). */
export type ReportFilters = { month: MonthKey; cmp: Compare; branch: string | null };

/** Đọc bộ lọc từ URL; giá trị lạ thì về mặc định (tháng đang chạy, Kỳ trước, cơ sở mặc định). */
export function readFilters(
  params: URLSearchParams,
  today: string,
  branchCodes: readonly string[],
  defaultBranch: string | null,
): ReportFilters {
  const choices = monthChoices(today);
  const ky = params.get('ky');
  const month = ky && choices.includes(ky) ? ky : monthOf(today);
  const cmp: Compare = params.get('so') === COMPARE_PARAM.yoy ? 'yoy' : 'prev';
  const cs = params.get('cs');
  const branch = cs && branchCodes.includes(cs) ? cs : (defaultBranch ?? branchCodes[0] ?? null);
  return { month, cmp, branch };
}

/** Ghi bộ lọc ra URL; giá trị mặc định thì bỏ cho gọn. */
export function writeFilters(f: ReportFilters, today: string, tier: Tier): URLSearchParams {
  const q = new URLSearchParams();
  if (tier === 't2' && f.branch) q.set('cs', f.branch);
  if (f.month !== monthOf(today)) q.set('ky', f.month);
  if (f.cmp !== 'prev') q.set('so', COMPARE_PARAM[f.cmp]);
  return q;
}

/** Địa chỉ mở một loại báo cáo với bộ lọc (và phần cần cuộn tới). */
export function reportHref(
  tier: Tier,
  f: ReportFilters,
  today: string,
  section?: SectionKey,
): string {
  const q = writeFilters(f, today, tier).toString();
  return `${TIER_PATH[tier]}${q ? `?${q}` : ''}${section ? `#${section}` : ''}`;
}

/**
 * Các màn bổ sung của Khối Kinh doanh (bản mẫu anh duyệt 09:56 24/12, thư Chat 11:40, 11:54): đứng sau Tổng quan công ty,
 * Chi tiết cơ sở trên sidebar. Mỗi màn nằm dưới đường dẫn của từng loại báo cáo (cách của Thu nợ, Code E) nên chạy được cả hai
 * tầng: dưới Tổng quan công ty xem toàn công ty, dưới Chi tiết cơ sở xem một cơ sở; cùng quyền, cùng bộ lọc useReport().
 * Người dựng từng màn chỉ sửa tệp của mình (Code D: Doanh số, Nhân viên; Code B: Tái tục; Code E: Thu nợ), không sửa khung.
 */
export const KD_SCREENS = [
  { key: 'doanh-so', label: 'Doanh số, HS mới' },
  { key: 'tai-tuc', label: 'Tái tục, xem trước T+2' },
  { key: 'nhan-vien', label: 'So sánh nhân viên' },
  { key: 'thu-no', label: 'Thu nợ' },
] as const;
export type ScreenKey = (typeof KD_SCREENS)[number]['key'];

/** Màn bổ sung của đường dẫn đang mở (null ở chính Tổng quan công ty, Chi tiết cơ sở). */
export function screenOfPath(pathname: string): ScreenKey | null {
  const m = /\/crm\/bao-cao-kd\/(?:tong-quan|co-so)\/([\w-]+)\/?$/.exec(pathname);
  return KD_SCREENS.find((s) => s.key === m?.[1])?.key ?? null;
}

/** Địa chỉ mở một màn bổ sung dưới một loại báo cáo, giữ bộ lọc (Tầng 2 ghi cơ sở). */
export function screenHref(tier: Tier, key: ScreenKey, f: ReportFilters, today: string): string {
  const q = writeFilters(f, today, tier).toString();
  return `${TIER_PATH[tier]}/${key}${q ? `?${q}` : ''}`;
}

/** Phần đang xem khi cuộn: phần cuối cùng có mép trên đã qua vạch `line` (px từ đỉnh cửa sổ); cuộn tới đáy thì phần cuối. */
export function activeSection(
  tops: { key: SectionKey; top: number }[],
  line: number,
  atBottom: boolean,
): SectionKey {
  const last = SECTIONS[SECTIONS.length - 1]?.key ?? 'ketqua';
  if (atBottom && tops.length > 0) return tops[tops.length - 1]?.key ?? last;
  let cur: SectionKey = tops[0]?.key ?? 'ketqua';
  for (const t of tops) if (t.top < line) cur = t.key;
  return cur;
}
