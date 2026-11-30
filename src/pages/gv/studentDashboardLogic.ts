// GV2-05 Hồ sơ học sinh (đợt 1: Tổng quan, Chuyên cần, Lời nhắn): hàm thuần cho bộ lọc thời gian, đếm trạng thái điểm danh và lọc lời nhắn đã xuất.
// Tỷ lệ chuyên cần (R-GV-26), BTVN (R-GV-12) và điểm nhận xét do máy chủ tính (app.teacher_class_student_stats); không tính lại ở đây.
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

export function inRange(sessions: ProfileSession[], range: Pick<Range, 'from' | 'to'>) {
  return sessions.filter(
    (s) =>
      (range.from === null || s.session_date >= range.from) &&
      (range.to === null || s.session_date <= range.to),
  );
}

/** Các buổi có một trạng thái điểm danh, cũ trước. */
export function sessionsWith(sessions: ProfileSession[], code: string): ProfileSession[] {
  return sessions.filter((s) => s.attendance_code === code).reverse();
}

/** "Buổi 3, 11"; không có buổi nào thì «—». */
export function sessionNumbers(sessions: ProfileSession[]): string {
  const nos = sessions.flatMap((s) => (s.session_no === null ? [] : [s.session_no]));
  return nos.length === 0 ? '—' : `Buổi ${nos.join(', ')}`;
}

/** Buổi vắng và đi muộn, mới trước. */
export function absentOrLate(sessions: ProfileSession[]): ProfileSession[] {
  return sessions.filter((s) =>
    ['VANG_CO_PHEP', 'VANG_KHONG_PHEP', 'DI_MUON'].includes(s.attendance_code ?? ''),
  );
}

/** Lời nhắn đã xuất (R-GV-22: máy chủ chỉ trả exported_at khi em đã được xuất phiếu), mới trước. */
export function exportedMessages(sessions: ProfileSession[]): ProfileSession[] {
  return sessions.filter((s) => Boolean(s.exported_at));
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
