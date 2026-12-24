// Hàm thuần của màn «Điểm danh»: đổi trạng thái khuôn K03 sang bộ lọc máy chủ, dựng cây nhóm, khoá chọn một dòng.
import { customRangeDays, datePresetDateKeys } from '../../lib/dateRange';
import type { ListState } from '../../list/types';
import type { TableGroup } from '../../ui/Data';
import type { BoardRow, GroupCount } from './attendanceTypes';

export const rowKey = (r: { session_id: string; student_id: string }) =>
  `${r.session_id}:${r.student_id}`;

const groupKeys = (r: { k1: string | null; k2: string | null; k3?: string | null | undefined }) => [
  r.k1 ?? '',
  r.k2 ?? '',
  r.k3 ?? '',
];

/**
 * Cây nhóm của trang đang xem (tối đa ba tầng, mig 1079): máy chủ đã xếp dòng theo nhóm và trả số đếm của cả bộ lọc,
 * ở đây chỉ gắn dòng của trang vào nhóm. Nhóm không có dòng nào ở trang này thì không hiện.
 */
export function boardGroups(
  rows: BoardRow[],
  counts: GroupCount[],
  fields: string[],
  label: (field: string, key: string) => string,
): TableGroup<BoardRow>[] {
  if (fields.length === 0) return [];
  // Số đếm của nhóm = tổng các dòng đếm có cùng khoá ở mọi tầng phía trên và tầng đó.
  const total = (prefix: string[]) =>
    counts
      .filter((c) => prefix.every((k, i) => groupKeys(c)[i] === k))
      .reduce((sum, c) => sum + c.count, 0);
  const tree: TableGroup<BoardRow>[] = [];
  for (const row of rows) {
    const keys = groupKeys(row);
    let level = tree;
    let node: TableGroup<BoardRow> | undefined;
    let path = 'g:';
    fields.forEach((field, i) => {
      const key = keys[i] ?? '';
      path = `${path}${i === 0 ? '' : '/'}${field}=${key}`;
      node = level.at(-1);
      if (node?.key !== path) {
        node = {
          key: path,
          label: label(field, key),
          count: total(keys.slice(0, i + 1)),
          children: [],
          rows: [],
        };
        level.push(node);
      }
      level = node.children;
    });
    node?.rows.push(row);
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

/** Ô «Vận hành» bấm lại đúng giá trị đang chọn thì xoá về trống ('' = trống, app.write_attendance_ops nhận), khác thì đổi sang giá trị mới. */
export function nextOpsStatus(current: string | null, clicked: string): string {
  return current === clicked ? '' : clicked;
}
