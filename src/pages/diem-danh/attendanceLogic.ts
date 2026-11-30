// Hàm thuần của màn «Điểm danh»: khoảng ngày chọn nhanh, đổi trạng thái khuôn K03 sang bộ lọc máy chủ, dựng cây nhóm, khoá chọn một dòng.
import { customRangeDays, customRangePreset, datePresetDateKeys } from '../../lib/dateRange';
import type { ListState } from '../../list/types';
import { addDays } from '../lop/weekLogic';
import type { TableGroup } from '../../ui/Data';
import type { BoardRow, GroupCount } from './attendanceTypes';

export type RangePreset = 'today' | 'yesterday' | 'week';

export const PRESETS: { key: RangePreset; label: string }[] = [
  { key: 'today', label: 'Hôm nay' },
  { key: 'yesterday', label: 'Hôm qua' },
  { key: 'week', label: '7 ngày qua' },
];

export function presetRange(preset: RangePreset, today: string): { from: string; to: string } {
  if (preset === 'today') return { from: today, to: today };
  if (preset === 'yesterday') {
    const day = addDays(today, -1);
    return { from: day, to: day };
  }
  return { from: addDays(today, -6), to: today }; // allow-number: «7 ngày qua» gồm cả hôm nay
}

export const rowKey = (r: { session_id: string; student_id: string }) =>
  `${r.session_id}:${r.student_id}`;

/**
 * Cây nhóm của trang đang xem: máy chủ đã xếp dòng theo nhóm và trả số đếm của cả bộ lọc, ở đây chỉ gắn dòng của trang vào nhóm.
 * Nhóm không có dòng nào ở trang này thì không hiện.
 */
export function boardGroups(
  rows: BoardRow[],
  counts: GroupCount[],
  fields: string[],
  label: (field: string, key: string) => string,
): TableGroup<BoardRow>[] {
  const [f1, f2] = fields;
  if (!f1) return [];
  const total = (k1: string, k2?: string) =>
    counts
      .filter((c) => (c.k1 ?? '') === k1 && (k2 === undefined || (c.k2 ?? '') === k2))
      .reduce((sum, c) => sum + c.count, 0);
  const tree: TableGroup<BoardRow>[] = [];
  for (const row of rows) {
    const k1 = row.k1 ?? '';
    let top = tree.at(-1);
    const topKey = `g:${f1}=${k1}`;
    if (top?.key !== topKey) {
      top = { key: topKey, label: label(f1, k1), count: total(k1), children: [], rows: [] };
      tree.push(top);
    }
    if (!f2) {
      top.rows.push(row);
      continue;
    }
    const k2 = row.k2 ?? '';
    const subKey = `${topKey}/${f2}=${k2}`;
    let sub = top.children.at(-1);
    if (sub?.key !== subKey) {
      sub = { key: subKey, label: label(f2, k2), count: total(k1, k2), children: [], rows: [] };
      top.children.push(sub);
    }
    sub.rows.push(row);
  }
  return tree;
}

export const isMismatch = (r: BoardRow) =>
  r.ops_status_code !== null &&
  r.teacher_status_code !== null &&
  r.ops_status_code !== r.teacher_status_code;

const keyDate = (key: string) => {
  const [y = 0, m = 1, d = 1] = key.split('-').map(Number);
  return new Date(y, m - 1, d);
};
const dayKey = (d: Date) =>
  [d.getFullYear(), d.getMonth() + 1, d.getDate()].map((n) => String(n).padStart(2, '0')).join('-'); // allow-number: hai chữ số ngày, tháng

/** Chip ngày nhanh → mốc ngày của khuôn K03 (state.datePreset): «Hôm nay» là mốc sẵn có, hai chip còn lại là khoảng tự chọn. */
export function presetDateKey(preset: RangePreset, today: string): string {
  if (preset === 'today') return 'today';
  const r = presetRange(preset, today);
  return customRangePreset(keyDate(r.from), keyDate(r.to));
}

/** Chip đang bật (nếu mốc ngày đúng bằng một chip). */
export function activePreset(datePreset: string, today: string): RangePreset | undefined {
  return PRESETS.find((p) => {
    const r = presetRange(p.key, today);
    const cur = dateRangeOf(datePreset, today);
    return r.from === cur.from && r.to === cur.to;
  })?.key;
}

/** Khoảng ngày (yyyy-mm-dd) của mốc ngày đang chọn. «Tất cả thời gian» không dùng được ở màn này (máy chủ giới hạn số ngày): coi là hôm nay. */
export function dateRangeOf(datePreset: string, today: string): { from: string; to: string } {
  const custom = customRangeDays(datePreset);
  if (custom) return { from: dayKey(custom.from), to: dayKey(custom.to) };
  return datePresetDateKeys(datePreset, keyDate(today)) ?? { from: today, to: today };
}

export type BoardFilters = {
  from: string;
  to: string;
  q?: string;
  branch_id?: string;
  class_id?: string;
  teacher_id?: string;
  cskh_id?: string;
  quick: string[];
  group: string[];
};

const FILTER_KEYS: Record<string, 'branch_id' | 'class_id' | 'teacher_id' | 'cskh_id'> = {
  branch: 'branch_id',
  class: 'class_id',
  teacher: 'teacher_id',
  cskh: 'cskh_id',
};

/** Trạng thái khuôn K03 → bộ lọc của app.attendance_board. Điều kiện Filters chỉ nhận phép «là». */
export function attendanceFilters(state: ListState, today: string): BoardFilters {
  const filters: BoardFilters = {
    ...dateRangeOf(state.datePreset, today),
    quick: state.quick.quick ?? [],
    group: state.group,
  };
  // Ô tìm: máy chủ tìm không dấu (app.attendance_board, khoá q).
  const q = state.search.trim();
  if (q !== '') filters.q = q;
  for (const cond of state.conditions) {
    const key = FILTER_KEYS[cond.field];
    const value = Array.isArray(cond.value) ? cond.value[0] : cond.value;
    if (key && cond.op === 'eq' && value) filters[key] = value;
  }
  return filters;
}

/** Bấm số đếm dưới thanh công cụ: bật/tắt lọc nhanh tương ứng (cùng nhóm là HOẶC). */
export function toggleQuick(state: ListState, code: string): ListState {
  const cur = state.quick.quick ?? [];
  const next = cur.includes(code) ? cur.filter((c) => c !== code) : [...cur, code];
  return { ...state, quick: { ...state.quick, quick: next } };
}

/** Nhãn nhóm Lớp: «Toán K09 · mã lớp» lấy từ dòng của nhóm; không có dòng thì mã lớp. */
export function classGroupLabel(rows: BoardRow[], classCode: string): string {
  const r = rows.find((x) => x.class_code === classCode);
  const name = r ? [r.subject_name, r.grade_code].filter(Boolean).join(' ') : '';
  return name ? `${name} · ${classCode}` : classCode;
}
