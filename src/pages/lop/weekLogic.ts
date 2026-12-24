// Logic thuần của LOP-08 Lịch tuần cơ sở: khoảng ngày của tuần (thứ Hai đến Chủ nhật), nhóm buổi theo ngày và theo phòng hoặc giáo viên,
// màu viền theo nhóm lớp (hai lớp cùng nhóm cùng màu, R-LOP-14). Lịch chỉ đánh dấu trùng; chặn nằm ở lúc lưu buổi (luật phòng mig 1082, R-LOP-08).
import type { WeekSession } from './classTypes';

const DAY_MS = 86_400_000; // allow-number: số mili giây một ngày

const iso = (d: Date) => d.toISOString().slice(0, 10); // allow-number: cắt yyyy-mm-dd từ chuỗi ISO
const fromIso = (s: string) => new Date(`${s}T00:00:00Z`);

/** Thứ Hai của tuần chứa ngày (yyyy-mm-dd). */
export function weekStart(day: string): string {
  const d = fromIso(day);
  const offset = (d.getUTCDay() + 6) % 7; // allow-number: đổi Chủ nhật = 0 thành cuối tuần
  return iso(new Date(d.getTime() - offset * DAY_MS));
}

export function addDays(day: string, n: number): string {
  return iso(new Date(fromIso(day).getTime() + n * DAY_MS));
}

/** Bảy ngày của tuần bắt đầu từ thứ Hai. */
export function weekDays(start: string): string[] {
  return Array.from({ length: 7 }, (_, i) => addDays(start, i)); // allow-number: bảy ngày một tuần
}

export type GroupBy = 'ROOM' | 'TEACHER';

/** Nhãn nhóm của một buổi (phòng hoặc giáo viên); trống thì "Chưa có phòng" / "Chưa có giáo viên". */
export function groupLabel(s: WeekSession, by: GroupBy): string {
  return by === 'ROOM' ? (s.room_name ?? 'Chưa có phòng') : (s.teacher_name ?? 'Chưa có giáo viên');
}

/** Buổi chưa có phòng (xem theo phòng) hoặc chưa có giáo viên (xem theo giáo viên). */
export function isUnassigned(s: WeekSession, by: GroupBy): boolean {
  return by === 'ROOM' ? s.room_name == null : s.teacher_name == null;
}

/** Dòng của lịch: mỗi phòng hoặc giáo viên là một dòng, mỗi ngày là một ô chứa các buổi theo giờ.
 * Soi UX Đào tạo dòng 146 (khung SOI2_BUOI04): hàng «Chưa có phòng/giáo viên» luôn nằm dưới cùng (`unassigned`). */
export function buildRows(sessions: WeekSession[], days: string[], by: GroupBy) {
  const rows = new Map<string, { unassigned: boolean; byDay: Map<string, WeekSession[]> }>();
  for (const s of sessions) {
    const label = groupLabel(s, by);
    const row = rows.get(label) ?? {
      unassigned: isUnassigned(s, by),
      byDay: new Map<string, WeekSession[]>(),
    };
    row.byDay.set(s.session_date, [...(row.byDay.get(s.session_date) ?? []), s]);
    rows.set(label, row);
  }
  return [...rows.entries()]
    .sort(
      ([a, x], [b, y]) => Number(x.unassigned) - Number(y.unassigned) || a.localeCompare(b, 'vi'),
    )
    .map(([label, row]) => ({
      label,
      unassigned: row.unassigned,
      cells: days.map((d) =>
        (row.byDay.get(d) ?? []).sort((x, y) => x.start_time.localeCompare(y.start_time)),
      ),
    }));
}

/** Câu báo đầu lịch: «60/109 buổi chưa có phòng»; không có buổi nào thiếu thì null (không hiện câu báo). */
export function unassignedNotice(sessions: WeekSession[], by: GroupBy): string | null {
  const n = sessions.filter((s) => isUnassigned(s, by)).length;
  if (n === 0) return null;
  return `${n}/${sessions.length} buổi chưa có ${by === 'ROOM' ? 'phòng' : 'giáo viên'}`;
}

const PALETTE = ['#EF6925', '#2563EB', '#059669', '#9333EA', '#DB2777', '#CA8A04'];

/** Màu viền theo nhóm lớp: cùng nhóm cùng màu; lớp không thuộc nhóm nào dùng màu trung tính. */
export function groupColor(groupId: string | null): string {
  if (!groupId) return '#9CA3AF';
  let h = 0;
  for (const ch of groupId) h = (h * 31 + ch.charCodeAt(0)) >>> 0; // allow-number: băm chuỗi ra chỉ số màu
  return PALETTE[h % PALETTE.length] ?? '#9CA3AF';
}

export const clashCount = (sessions: WeekSession[]) =>
  sessions.filter((s) => s.room_clash || s.teacher_clash).length;
