// GV2-05 Hồ sơ học sinh (Tổng quan, Chuyên cần, Lời nhắn): hàm thuần cho bộ lọc thời gian, danh sách vắng, đi muộn và bản đồ buổi.
// Tỷ lệ chuyên cần (R-GV-26), BTVN (R-GV-12) và điểm nhận xét do máy chủ tính (app.teacher_class_student_stats); không tính lại ở đây.
import type { CriterionAvg, DashboardSession } from './studentDashboardData';
import type { ProfileSession } from './studentProfileLogic';

/** Buổi trong phạm vi hồ sơ lớp: Đã chốt hoặc Done, ngày không sau hôm nay (cùng phạm vi với máy chủ). Giữ thứ tự mới trước. */
export function scopeSessions(sessions: ProfileSession[], today: string): ProfileSession[] {
  return sessions.filter(
    (s) => (s.status_code === 'DA_CHOT' || s.status_code === 'DONE') && s.session_date <= today,
  );
}

export type Range = { key: string; label: string; from: string | null; to: string | null };

const SHORT_RANGES = [10, 5]; // allow-number: mốc lọc nhanh theo khung GV2-05

/**
 * Mốc lọc theo khung: Toàn khoá, 10 và 5 buổi gần nhất (chỉ hiện khi em có nhiều buổi hơn mốc), tháng của buổi gần nhất.
 * Máy chủ lọc theo ngày, nên «N buổi gần nhất» là từ ngày của buổi thứ N trở lại đây.
 */
export function rangeOptions(scope: ProfileSession[]): Range[] {
  const out: Range[] = [
    { key: 'all', label: `Toàn khoá (${scope.length} buổi)`, from: null, to: null },
  ];
  for (const n of SHORT_RANGES) {
    const nth = scope[n - 1];
    if (scope.length > n && nth)
      out.push({ key: `last-${n}`, label: `${n} buổi gần nhất`, from: nth.session_date, to: null });
  }
  const latest = scope[0]?.session_date;
  if (latest) {
    const [year, month] = latest.split('-').map(Number) as [number, number];
    const prefix = latest.slice(0, 7); // allow-number: cắt chuỗi yyyy-mm
    const lastDay = new Date(Date.UTC(year, month, 0)).getUTCDate();
    out.push({
      key: 'month',
      label: `Tháng ${month}`,
      from: `${prefix}-01`,
      to: `${prefix}-${lastDay}`,
    });
  }
  return out;
}

/** Khoảng «Chọn ngày»: ngày yyyy-mm-dd trên đường dẫn; ô để trống là không chặn đầu đó. */
export function customRange(from: string | null, to: string | null): Range {
  const day = (v: string | null) => (v && /^\d{4}-\d{2}-\d{2}$/.test(v) ? v : null);
  return { key: 'custom', label: 'Chọn ngày', from: day(from), to: day(to) };
}

export function inRange(sessions: ProfileSession[], range: Pick<Range, 'from' | 'to'>) {
  return sessions.filter(
    (s) =>
      (range.from === null || s.session_date >= range.from) &&
      (range.to === null || s.session_date <= range.to),
  );
}

/** Buổi vắng và đi muộn, mới trước. */
export function absentOrLate(sessions: ProfileSession[]): ProfileSession[] {
  return sessions.filter((s) =>
    ['VANG_CO_PHEP', 'VANG_KHONG_PHEP', 'DI_MUON'].includes(s.attendance_code ?? ''),
  );
}

export type MapCell = { no: number; code: string | null; studied: boolean };

/**
 * Bản đồ N buổi (khung GV2-05): mỗi ô một số buổi. Ô sau buổi gần nhất của em là «chưa học».
 * Số buổi không có dòng của em ở trước đó (vào lớp sau, buổi huỷ) thì bỏ, không đoán là chưa học.
 */
export function sessionMap(scope: ProfileSession[], total: number | null): MapCell[] {
  const byNo = new Map(scope.flatMap((s) => (s.session_no === null ? [] : [[s.session_no, s]])));
  const last = Math.max(0, ...byNo.keys());
  const cells: MapCell[] = [...byNo.entries()]
    .sort(([a], [b]) => a - b)
    .map(([no, s]) => ({ no, code: s.attendance_code, studied: true }));
  for (let no = last + 1; no <= (total ?? 0); no += 1)
    cells.push({ no, code: null, studied: false });
  return cells;
}

/**
 * Chỉ giữ tiêu chí của bộ đang dùng (R-V2-19): hàm hồ sơ trả cả tiêu chí bản cũ từng chấm ở các buổi trước.
 * `current` là tên tiêu chí của phiếu nhận xét buổi gần nhất (do máy chủ trả, không viết cứng ở đây); chưa có thì giữ nguyên.
 */
export function onlyCurrentCriteria(
  criteria: CriterionAvg[],
  current: readonly string[] | null | undefined,
): CriterionAvg[] {
  if (!current || current.length === 0) return criteria;
  const names = new Set(current);
  const kept = criteria.filter((c) => names.has(c.name));
  return kept.length > 0 ? kept : criteria;
}

/**
 * Buổi gần nhất ĐÃ có nhận xét (có điểm của em hoặc của lớp): phiếu của buổi này cho biết bộ tiêu chí đang dùng. Buổi mới nhất mà
 * chưa mở nhận xét thì bỏ qua (phiếu rỗng, Tester 13/12). Không buổi nào có nhận xét thì null.
 */
export function latestReviewedSessionId(
  sessions: Pick<DashboardSession, 'session_id' | 'session_date' | 'groups'>[],
  /** Mã các buổi giáo viên KHÔNG được mở phiếu (buổi người khác dạy, máy chủ trả 400); bỏ qua khi chọn. */
  skip: ReadonlySet<string> = new Set(),
): string | null {
  const reviewed = sessions.filter(
    (s) =>
      !skip.has(s.session_id) &&
      (Object.keys(s.groups.own).length > 0 || Object.keys(s.groups.class).length > 0),
  );
  const latest = reviewed.reduce<(typeof reviewed)[number] | null>(
    (best, s) => (best === null || s.session_date > best.session_date ? s : best),
    null,
  );
  return latest?.session_id ?? null;
}
