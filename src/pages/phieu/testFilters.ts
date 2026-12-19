// Đổi trạng thái màn danh sách (ListState) thành bộ lọc gửi các hàm phiếu (list_student_tests, student_test_board,
// student_test_group_counts, export_student_tests). Hàm thuần, có kiểm thử. R-CRM-07: cùng nhóm HOẶC, khác nhóm VÀ.
import { datePresetInstants } from '../../lib/dateRange';
import { vnDayStartOf } from '../../lib/vnDay';
import type { Condition, GroupDateLevel, ListState } from '../../list/types';
import { groupDateSpan } from '../lead/leadFilters';

export type TestFilters = Record<string, unknown>;

/** Khoá lọc nhanh "Của tôi" → vai trò trong cơ sở dữ liệu. */
const MINE: Record<string, string> = { owner: 'OWNER', creator: 'CREATOR', grader: 'GRADER' };
/** Khoá lọc nhanh thời gian → mốc trong cơ sở dữ liệu (mốc hôm nay tính ở máy chủ, theo giờ Việt Nam). */
const WHEN: Record<string, string> = { overdue: 'OVERDUE', today: 'TODAY', upcoming: 'UPCOMING' };
const STATUS: Record<string, string> = {
  draft: 'DRAFT',
  testing: 'TESTING',
  review: 'TEACHER_REVIEW',
  done: 'COMPLETED',
  cancelled: 'CANCELLED',
};
/** Mã không có trạng thái nào mang: gửi khi lọc nhanh và lọc nâng cao Trạng thái không giao nhau (kết quả rỗng). */
export const NO_STATUS = 'KHONG_KHOP';
/** Trường lọc nâng cao dạng danh sách → khoá bộ lọc. */
const LIST_FIELDS: Record<string, string> = {
  subject: 'subject',
  mode: 'mode',
  level: 'level',
  // Mig 773.
  grade: 'grade',
  suggested_level: 'suggested_level',
  suggested_framework: 'suggested_framework',
  cancel_reason: 'cancel_reason',
  opp_stage: 'opp_stage',
  opp_substage: 'opp_substage',
};
const DAY_MS = 86_400_000; // allow-number: số mili giây trong một ngày (mốc "đến ngày" tính hết ngày)

type Range = { from?: Date | undefined; to?: Date | undefined };

function narrow(a: Range, b: Range): Range {
  const from = [a.from, b.from].filter((d): d is Date => d !== undefined);
  const to = [a.to, b.to].filter((d): d is Date => d !== undefined);
  return {
    from: from.length > 0 ? new Date(Math.max(...from.map((d) => d.getTime()))) : undefined,
    to: to.length > 0 ? new Date(Math.min(...to.map((d) => d.getTime()))) : undefined,
  };
}

function valuesOf(cond: Condition): string[] {
  return (Array.isArray(cond.value) ? cond.value : [cond.value])
    .map((v) => v.trim())
    .filter(Boolean);
}

const pick = (map: Record<string, string>, keys: string[] | undefined): string[] =>
  (keys ?? []).flatMap((k) => (map[k] ? [map[k]] : []));

/**
 * `window`: cửa sổ thời gian của kiểu xem Lịch (thay mốc nhanh của ô "Ngày giờ test", vì Lịch tự có thanh chuyển kỳ);
 * `to` của cửa sổ là mốc loại trừ.
 */
export function buildTestFilters(
  state: ListState,
  today: Date = new Date(),
  window?: { from: Date; to: Date },
): TestFilters {
  const filters: TestFilters = {};
  const q = state.search.trim();
  if (q !== '') filters.q = q;
  const mine = pick(MINE, state.quick.mine);
  if (mine.length > 0) filters.mine_roles = mine;
  const when = pick(WHEN, state.quick.when);
  if (when.length > 0) filters.when = when;
  const quickStatus = pick(STATUS, state.quick.status);
  /** Trạng thái chọn ở lọc nâng cao (mã máy chủ); khác nhóm với lọc nhanh nên VÀ (R-CRM-07). */
  let advancedStatus: string[] = [];

  let range: Range = {};
  let created: Range = {};
  for (const cond of state.conditions) {
    const values = valuesOf(cond);
    if (values.length === 0) continue;
    const listKey = LIST_FIELDS[cond.field];
    if (cond.field === 'status') {
      advancedStatus = [...new Set([...advancedStatus, ...values])];
    } else if (listKey) {
      const current = (filters[listKey] as string[] | undefined) ?? [];
      filters[listKey] = [...new Set([...current, ...values])];
    } else if (cond.field === 'test_branch' && cond.op === 'eq') {
      filters.test_branch_id = values[0];
    } else if (cond.field === 'branch' && cond.op === 'eq') {
      filters.branch_id = values[0];
    } else if (cond.field === 'room' && cond.op === 'eq') {
      filters.room_id = values[0];
    } else if (cond.field === 'owner' && cond.op === 'eq') {
      filters.owner_id = values[0];
    } else if (cond.field === 'grader' && cond.op === 'eq') {
      filters.grader_id = values[0];
    } else if (cond.field === 'created_branch' && cond.op === 'eq') {
      filters.created_branch_id = values[0];
    } else if (cond.field === 'creator' && cond.op === 'eq') {
      filters.created_by_id = values[0];
    } else if (cond.field === 'exam' && cond.op === 'contains') {
      filters.exam_q = values[0];
    } else if (cond.field === 'exam' && cond.op === 'eq') {
      filters.exam_name = values[0];
    } else if (cond.field === 'created' && cond.op === 'from') {
      const start = vnDayStartOf(values[0] ?? '');
      if (start) created = narrow(created, { from: start });
    } else if (cond.field === 'created' && cond.op === 'to') {
      const start = vnDayStartOf(values[0] ?? '');
      if (start) created = narrow(created, { to: new Date(start.getTime() + DAY_MS) });
    } else if (cond.field === 'time' && cond.op === 'from') {
      const start = vnDayStartOf(values[0] ?? '');
      if (start) range = narrow(range, { from: start });
    } else if (cond.field === 'time' && cond.op === 'to') {
      const start = vnDayStartOf(values[0] ?? '');
      if (start) range = narrow(range, { to: new Date(start.getTime() + DAY_MS) });
    }
  }
  const status =
    quickStatus.length > 0 && advancedStatus.length > 0
      ? quickStatus.filter((s) => advancedStatus.includes(s))
      : [...quickStatus, ...advancedStatus];
  // Hai nhóm cùng chọn mà không có trạng thái chung: không phiếu nào khớp.
  if (quickStatus.length > 0 && advancedStatus.length > 0 && status.length === 0) {
    filters.status = [NO_STATUS];
  } else if (status.length > 0) {
    filters.status = status;
  }
  // Mốc nhanh áp vào trường ngày đang chọn: Ngày giờ test (mặc định) hoặc Ngày tạo. Kiểu Lịch thay mốc giờ test bằng cửa sổ
  // của Lịch, nhưng mốc nhanh của Ngày tạo vẫn giữ (Ra soát 19:49).
  const preset = datePresetInstants(state.datePreset, today);
  const span = preset && { from: preset.from, to: new Date(preset.to.getTime() + 1) };
  if (span && state.dateField === 'created') created = narrow(created, span);
  if (window) range = narrow(range, window);
  else if (span && state.dateField !== 'created') range = narrow(range, span);
  if (range.from) filters.from = range.from.toISOString();
  if (range.to) filters.to = range.to.toISOString();
  if (created.from) filters.created_from = created.from.toISOString();
  if (created.to) filters.created_to = created.to.toISOString();
  return filters;
}

/** Trường nhóm của giao diện → tên trường của student_test_group_counts. */
export const TEST_GROUP_FIELD_OF: Record<string, string> = {
  status: 'status',
  subject: 'subject',
  mode: 'mode',
  level: 'level',
  owner: 'owner',
  grader: 'grader',
  test_branch: 'test_branch',
  // Mig 773.
  grade: 'grade',
  branch: 'branch',
  created_branch: 'created_branch',
  room: 'room',
  creator: 'creator',
  exam: 'exam',
  suggested_level: 'suggested_level',
  suggested_framework: 'suggested_framework',
  cancel_reason: 'cancel_reason',
  opp_stage: 'opp_stage',
  opp_substage: 'opp_substage',
  // Mig 899.
  test_at: 'test_at',
  created_at: 'created_at',
};

/** Trường nhóm có thể để trống → khoá «để trống» của máy chủ (mig 774): mỗi trường một khoá để nhóm hai cấp ghép được. */
const EMPTY_KEY: Record<string, string> = {
  grader: 'grader_empty',
  room: 'room_empty',
  creator: 'creator_empty',
  exam: 'exam_empty',
  suggested_level: 'suggested_level_empty',
  suggested_framework: 'suggested_framework_empty',
  cancel_reason: 'cancel_reason_empty',
  opp_substage: 'opp_substage_empty',
};

/** Trường nhóm trước mig 899 (bộ lọc yêu thích đã lưu) → trường ngày mới kèm mức gom giữ đúng ý cũ. */
const LEGACY_DATE_GROUP: Record<string, { key: string; level: GroupDateLevel }> = {
  test_day: { key: 'test_at', level: 'ngay' },
  test_week: { key: 'test_at', level: 'tuan' },
  created_day: { key: 'created_at', level: 'ngay' },
};

/** Đổi trường nhóm ngày cũ sang trường mới; không có trường cũ thì trả lại chính trạng thái đó. Chọn cả ngày lẫn tuần test thì giữ cấp đứng trước. */
export function upgradeTestGroups(state: ListState): ListState {
  if (!state.group.some((k) => LEGACY_DATE_GROUP[k])) return state;
  const group: string[] = [];
  const levels = { ...state.groupDateLevels };
  for (const k of state.group) {
    const old = LEGACY_DATE_GROUP[k];
    const key = old?.key ?? k;
    if (group.includes(key)) continue;
    group.push(key);
    if (old) levels[key] = old.level;
  }
  return { ...state, group, groupDateLevels: levels };
}

/** Phần giao của khoảng nhóm với khoảng đang lọc (ISO, `to` loại trừ): from muộn hơn, to sớm hơn. */
function intersect(
  span: { from: string; to: string },
  base: { from?: unknown; to?: unknown },
): { from: string; to: string } {
  const later = (a: string, b: unknown) => (typeof b === 'string' && b > a ? b : a);
  const earlier = (a: string, b: unknown) => (typeof b === 'string' && b < a ? b : a);
  return { from: later(span.from, base.from), to: earlier(span.to, base.to) };
}

/**
 * Ghép bộ lọc đang chọn với bộ lọc của nhóm LÚC GỌI máy chủ (truyền cho useLeafRows): khoảng giờ test và khoảng ngày tạo lấy
 * PHẦN GIAO (from muộn hơn, to sớm hơn), khoá khác nhóm ghi đè. Tính lúc gọi nên nhóm đang mở vẫn đúng khi đổi bộ lọc sau khi mở,
 * và số đếm nhóm (máy chủ đếm trong khoảng đang lọc) khớp số dòng mở ra.
 */
export function mergeTestFilters(base: TestFilters, group: TestFilters): TestFilters {
  const merged: TestFilters = { ...base, ...group };
  if (typeof group.from === 'string' && typeof group.to === 'string') {
    Object.assign(merged, intersect({ from: group.from, to: group.to }, base));
  }
  if (typeof group.created_from === 'string' && typeof group.created_to === 'string') {
    const both = intersect(
      { from: group.created_from, to: group.created_to },
      { from: base.created_from, to: base.created_to },
    );
    merged.created_from = both.from;
    merged.created_to = both.to;
  }
  return merged;
}

/**
 * Bộ lọc của một nhóm Group By để mở dòng của nhóm đó (khoảng thời gian nguyên vẹn của nhóm; phần giao với bộ lọc đang chọn
 * làm ở mergeTestFilters lúc gọi). `dateLevels`: mức gom của trường ngày đang nhóm (mig 899; thiếu thì tháng). Khoá không khớp mức
 * (số đếm còn của mức cũ trong lúc tải lại) trả null: nhóm chỉ hiện số đếm, không mở nhầm cả danh sách.
 */
export function testGroupFilter(
  field: string,
  key: string,
  dateLevels: Record<string, string> = {},
): TestFilters | null {
  // Nhóm «Chưa có»: gửi khoá «để trống» của trường (mig 774) để dòng mở ra khớp số đếm; trường luôn có giá trị thì không có nhóm này.
  if (key === '') return EMPTY_KEY[field] ? { [EMPTY_KEY[field]]: true } : {};
  if (field === 'status') return { status: [key] };
  if (field === 'subject') return { subject: [key] };
  if (field === 'mode') return { mode: [key] };
  if (field === 'level') return { level: [key] };
  if (field === 'owner') return { owner_id: key };
  if (field === 'grader') return { grader_id: key };
  if (field === 'test_branch') return { test_branch_id: key };
  const list = LIST_FIELDS[field];
  if (list) return { [list]: [key] };
  if (field === 'branch') return { branch_id: key };
  if (field === 'created_branch') return { created_branch_id: key };
  if (field === 'room') return { room_id: key };
  if (field === 'creator') return { created_by_id: key };
  if (field === 'exam') return { exam_name: key };
  if (field === 'test_at') return groupDateSpan(key, dateLevels[field] ?? 'thang');
  if (field === 'created_at') {
    const span = groupDateSpan(key, dateLevels[field] ?? 'thang');
    return span && { created_from: span.from, created_to: span.to };
  }
  return {};
}
