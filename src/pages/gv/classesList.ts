// GV2-05 Lớp học theo khuôn danh sách chung K03: cấu hình, đổi trạng thái khuôn thành tham số của app.teacher_my_classes
// (migration 761; tìm, lọc, nhóm, phân trang đều ở máy chủ), và dựng nhóm, cột Kanban từ số đếm của máy chủ.
import type { ListConfig, ListState } from '../../list/types';
import type { TableGroup } from '../../ui/Data';
import { stateTag, type MyClass } from './classesLogic';

export type ClassGroup = { key: string | null; name?: string | null; count: number };
export type ClassListRow = MyClass & { group_key?: string | null };
export type ClassListResult = { total: number; rows: ClassListRow[]; groups?: ClassGroup[] };

/** Trạng thái lớp máy chủ nhận ở p_state, theo thứ tự cột Kanban. */
export const CLASS_STATES = ['DANG_HOC', 'CHUA_KHAI_GIANG', 'DA_KET_THUC'];
const INCLUDE_ENDED = 'tat_ca';

type Option = { value: string; label: string };

export function classListConfig(
  columns: ListConfig<ClassListRow>['columns'],
  subjects: Option[],
  grades: Option[],
): ListConfig<ClassListRow> {
  return {
    screenCode: 'GV2-05',
    title: 'Lớp học',
    searchPlaceholder: 'Tìm mã lớp, tên lớp…',
    columns,
    defaultMaxColumns: columns.length,
    quickGroups: [
      {
        key: 'state',
        label: 'Trạng thái lớp',
        options: CLASS_STATES.map((code) => ({ value: code, label: stateTag(code).label })),
      },
      {
        key: 'ended',
        label: 'Lớp đã kết thúc',
        options: [{ value: INCLUDE_ENDED, label: 'Hiện cả lớp đã kết thúc' }],
      },
      { key: 'subject', label: 'Môn', options: subjects },
      { key: 'grade', label: 'Khối', options: grades },
    ].filter((group) => group.options.length > 0),
    filterFields: [],
    groupFields: [
      { key: 'STATE', label: 'Trạng thái lớp', value: (c) => c.group_key ?? '' },
      { key: 'SUBJECT', label: 'Môn', value: (c) => c.group_key ?? '' },
      { key: 'GRADE', label: 'Khối', value: (c) => c.group_key ?? '' },
      { key: 'BRANCH', label: 'Cơ sở', value: (c) => c.group_key ?? '' },
    ],
    dateFields: [],
    views: ['list', 'kanban'],
  };
}

/**
 * Máy chủ nhận mỗi bộ lọc một giá trị và một trường nhóm: lựa chọn mới thay lựa chọn cũ cùng loại, để chip trên màn
 * luôn đúng với dữ liệu đang xem.
 */
export function singleChoice(previous: ListState, next: ListState): ListState {
  const quick = Object.fromEntries(
    Object.entries(next.quick).map(([key, values]) => {
      if (values.length <= 1) return [key, values];
      const added = values.filter((v) => !(previous.quick[key] ?? []).includes(v));
      return [key, [added.at(-1) ?? values.at(-1)!]];
    }),
  );
  const group =
    next.group.length > 1
      ? [next.group.find((g) => !previous.group.includes(g)) ?? next.group.at(-1)!]
      : next.group;
  return { ...next, quick, group };
}

/** Trường nhóm gửi máy chủ: Kanban không chọn nhóm thì chia cột theo trạng thái lớp. */
export function groupByOf(state: ListState, kanban: boolean): string | null {
  return state.group[0] ?? (kanban ? 'STATE' : null);
}

export function classListParams(state: ListState, search: string, kanban: boolean) {
  const one = (key: string) => state.quick[key]?.[0] ?? null;
  return {
    p_include_ended: one('ended') === INCLUDE_ENDED,
    p_search: search.trim() || null,
    p_subject_code: one('subject'),
    p_grade_code: one('grade'),
    p_state: one('state'),
    p_group_by: groupByOf(state, kanban),
  };
}

/** Tên một nhóm: trạng thái lớp do giao diện đặt chữ, nhóm khác lấy tên máy chủ trả. */
export function groupLabel(by: string, group: ClassGroup): string {
  if (by === 'STATE') return stateTag(group.key ?? '').label;
  return group.name || group.key || 'Chưa có';
}

/** Nhóm của trang đang xem; số lớp mỗi nhóm là số máy chủ đếm trên toàn tập đã lọc. */
export function classGroupTree(by: string, result: ClassListResult): TableGroup<ClassListRow>[] {
  return (result.groups ?? []).flatMap((g) => {
    const rows = result.rows.filter((r) => (r.group_key ?? null) === g.key);
    return rows.length === 0
      ? []
      : [
          {
            key: g.key ?? '',
            label: groupLabel(by, g),
            count: g.count,
            children: [],
            rows,
          },
        ];
  });
}

export function classKanbanColumns(by: string, result: ClassListResult) {
  const groups = result.groups ?? [];
  const ordered =
    by === 'STATE'
      ? [...groups].sort(
          (a, b) => CLASS_STATES.indexOf(a.key ?? '') - CLASS_STATES.indexOf(b.key ?? ''),
        )
      : groups;
  return ordered.map((g) => ({
    code: g.key ?? '',
    label: groupLabel(by, g),
    total: g.count,
    cards: result.rows.filter((r) => (r.group_key ?? null) === g.key),
  }));
}
