// Đổi trạng thái màn danh sách (ListState) thành bộ lọc gửi các hàm Lead trong cơ sở dữ liệu (list_leads, lead_board,
// lead_group_counts, export_leads dùng chung một bộ lọc). Hàm thuần, có kiểm thử. R-CRM-07: cùng nhóm HOẶC, khác nhóm VÀ.
import { datePresetInstants } from '../../lib/dateRange';
import { vnDayStartOf } from '../../lib/vnDay';
import type { SortState } from '../../ui/Data';
import type { Condition, ListState } from '../../list/types';

export type LeadFilters = Record<string, unknown>;

/** Khoá lọc nhanh "Lịch hẹn" → mốc trong cơ sở dữ liệu (mốc hôm nay tính ở máy chủ, theo giờ Việt Nam). */
const APPOINTMENT: Record<string, string> = {
  overdue: 'OVERDUE',
  today: 'TODAY',
  upcoming: 'UPCOMING',
  none: 'NONE',
};
const MINE: Record<string, string> = { owner: 'OWNER', support: 'SUPPORT' };

/** Trường lọc nâng cao → khoá bộ lọc dạng danh sách. */
const LIST_FIELDS: Record<string, string> = {
  stage: 'stage',
  substage: 'substage',
  source_type: 'source_type',
  source: 'source',
  channel: 'channel',
  study_mode: 'study_mode',
};

const DAY_MS = 86_400_000; // allow-number: số mili giây trong một ngày (mốc "đến ngày" tính hết ngày)

function valuesOf(cond: Condition): string[] {
  return (Array.isArray(cond.value) ? cond.value : [cond.value])
    .map((v) => v.trim())
    .filter(Boolean);
}

function pick(map: Record<string, string>, values: string[] | undefined): string[] {
  return (values ?? []).flatMap((v) => (map[v] ? [map[v]] : []));
}

export function buildLeadFilters(state: ListState, today: Date = new Date()): LeadFilters {
  const filters: LeadFilters = {};
  const q = state.search.trim();
  if (q !== '') filters.q = q;

  const mine = pick(MINE, state.quick.mine);
  if (mine.length > 0) filters.mine_roles = mine;
  const appointment = pick(APPOINTMENT, state.quick.appt);
  if (appointment.length > 0) filters.appointment = appointment;
  if ((state.quick.status ?? []).includes('merged')) filters.include_merged = true;
  // «Thùng rác»: chỉ lead Đã gộp và Đã huỷ (R-CRM-45).
  if ((state.quick.status ?? []).includes('trash')) filters.trash = true;

  for (const cond of state.conditions) {
    const values = valuesOf(cond);
    if (values.length === 0) continue;
    const listKey = LIST_FIELDS[cond.field];
    if (listKey) {
      const current = (filters[listKey] as string[] | undefined) ?? [];
      filters[listKey] = [...new Set([...current, ...values])];
    } else if (cond.field === 'campaign' && cond.op === 'eq') {
      filters.campaign_id = values[0];
    } else if (cond.field === 'branch' && cond.op === 'eq') {
      filters.branch_id = values[0];
    } else if (cond.field === 'import_batch' && cond.op === 'eq') {
      filters.import_batch_id = values[0];
    } else if (cond.field === 'created' && cond.op === 'from') {
      const start = vnDayStartOf(values[0] ?? '');
      if (start) filters.created_from = start.toISOString();
    } else if (cond.field === 'created' && cond.op === 'to') {
      const start = vnDayStartOf(values[0] ?? '');
      if (start) filters.created_to = new Date(start.getTime() + DAY_MS).toISOString();
    }
  }

  const range = datePresetInstants(state.datePreset, today);
  if (range && state.dateField === 'created') {
    filters.created_from = range.from.toISOString();
    filters.created_to = new Date(range.to.getTime() + 1).toISOString();
  }
  return filters;
}

/** Bộ lọc của một nhóm Group By (giai đoạn, nguồn, người phụ trách) để mở dòng của nhóm đó. */
export function groupFilter(field: string, key: string): LeadFilters {
  if (key === '') return {};
  if (field === 'stage') return { stage: [key] };
  if (field === 'source') return { source: [key] };
  if (field === 'study_mode') return { study_mode: [key] };
  if (field === 'owner') return { owner_id: key };
  return {};
}

/** Trường nhóm luôn có giá trị: không có nhóm «Chưa có». */
const ALWAYS_SET = new Set(['stage', 'source_type', 'source', 'owner', 'branch', 'created_at']);

/** Trường có thể trống mà hàm danh sách lọc được qua `empty_fields` (mig 891). */
const EMPTY_FIELDS = new Set([
  'substage',
  'channel',
  'study_mode',
  'campaign',
  'supporter',
  'school',
  'need',
  'student_birth_year',
]);

/** Khoảng thời gian (giờ Việt Nam, `to` loại trừ) của một nhóm ngày/tuần/tháng theo mức gom; khoá lạ thì null. */
export function groupDateSpan(key: string, level: string): { from: string; to: string } | null {
  if (level === 'thang') {
    const m = /^(\d{4})-(\d{2})$/.exec(key);
    if (!m) return null;
    const year = Number(m[1]);
    const month = Number(m[2]);
    const start = vnDayStartOf(`${m[1]}-${m[2]}-01`);
    const nextMonth = month === MONTHS_IN_YEAR ? [year + 1, 1] : [year, month + 1];
    const end = vnDayStartOf(`${nextMonth[0]}-${String(nextMonth[1]).padStart(2, '0')}-01`);
    return start && end ? { from: start.toISOString(), to: end.toISOString() } : null;
  }
  const start = vnDayStartOf(key);
  if (!start) return null;
  const days = level === 'tuan' ? DAYS_IN_WEEK : 1;
  return {
    from: start.toISOString(),
    to: new Date(start.getTime() + days * DAY_MS).toISOString(),
  };
}
const MONTHS_IN_YEAR = 12; // allow-number: số tháng trong năm lịch, không phải số nghiệp vụ
const DAYS_IN_WEEK = 7; // allow-number: một tuần lịch (thứ Hai tới Chủ nhật), không phải số nghiệp vụ

/**
 * Bộ lọc của một nhóm Group By nhiều cấp ở màn Lead và Cơ hội (mig 890). `dateLevels`: mức gom của trường ngày đang nhóm.
 * Trả null khi hàm danh sách của máy chủ chưa có bộ lọc cho trường đó (hoặc cho nhóm «Chưa có» của nó): nhóm chỉ hiện số đếm.
 */
export function leadGroupFilter(dateLevels: Record<string, string> = {}) {
  return (field: string, key: string): LeadFilters | null => {
    if (key === '') {
      if (field === 'next_appointment_at') return { no_appointment: true };
      // Mig 891: giá trị trống của các trường còn lại gửi qua `empty_fields`.
      return ALWAYS_SET.has(field)
        ? {}
        : EMPTY_FIELDS.has(field)
          ? { empty_fields: [field] }
          : null;
    }
    switch (field) {
      case 'stage':
      case 'substage':
      case 'source_type':
      case 'source':
      case 'channel':
      case 'study_mode':
        return { [field]: [key] };
      case 'campaign':
        return { campaign_id: key };
      case 'supporter':
        return { supporter_id: key };
      case 'record_status':
        return { record_status: [key] };
      case 'school':
      case 'need':
        return { [field]: key };
      case 'student_birth_year':
        return /^\d+$/.test(key) ? { student_birth_year: Number(key) } : null;
      case 'owner':
        return { owner_id: key };
      case 'branch':
        return { branch_id: key };
      case 'created_at':
      case 'next_appointment_at': {
        const span = groupDateSpan(key, dateLevels[field] ?? 'thang');
        if (!span) return null;
        return field === 'created_at'
          ? { created_from: span.from, created_to: span.to }
          : { next_from: span.from, next_to: span.to };
      }
      default:
        return null;
    }
  };
}

/** Ghép bộ lọc đang chọn với bộ lọc của nhóm: khoảng ngày lấy phần giao (nhóm không nới rộng bộ lọc ngày), còn lại nhóm ghi đè. */
export function mergeLeadFilters(base: LeadFilters, group: LeadFilters): LeadFilters {
  const merged: LeadFilters = { ...base, ...group };
  for (const [from, to] of [
    ['created_from', 'created_to'],
    ['next_from', 'next_to'],
  ] as const) {
    const later = (a: unknown, b: unknown) =>
      typeof a === 'string' && typeof b === 'string' ? (b > a ? b : a) : (a ?? b);
    const earlier = (a: unknown, b: unknown) =>
      typeof a === 'string' && typeof b === 'string' ? (b < a ? b : a) : (a ?? b);
    if (base[from] !== undefined || group[from] !== undefined)
      merged[from] = later(base[from], group[from]);
    if (base[to] !== undefined || group[to] !== undefined)
      merged[to] = earlier(base[to], group[to]);
  }
  return merged;
}

/** Trường nhóm của giao diện → tên trường của lead_group_counts. */
export const GROUP_FIELD_OF: Record<string, string> = {
  stage: 'stage',
  substage: 'substage',
  source_type: 'source_type',
  source: 'source',
  channel: 'channel',
  study_mode: 'study_mode',
  campaign: 'campaign',
  owner: 'owner',
  supporter: 'supporter',
  branch: 'branch',
  record_status: 'record_status',
  school: 'school',
  student_birth_year: 'student_birth_year',
  need: 'need',
  created_at: 'created_at',
  next_appointment_at: 'next_appointment_at',
};

/** Sắp xếp: chỉ các kiểu máy chủ hỗ trợ (mới nhất, cũ nhất, lịch hẹn gần nhất, tên A-Z); khác thì mặc định. */
export function sortParam(sort: SortState): string | undefined {
  if (!sort) return undefined;
  if (sort.key === 'created') return sort.direction === 'asc' ? 'created_asc' : 'created_desc';
  if (sort.key === 'next' && sort.direction === 'asc') return 'next_appointment_asc';
  if (sort.key === 'parent' && sort.direction === 'asc') return 'name_asc';
  return undefined;
}

/** Bấm đổi chiều sắp xếp: cột chỉ hỗ trợ một chiều thì lần bấm thứ hai bỏ sắp xếp (không hiện mũi tên sai). */
export function nextSort(sort: SortState): SortState {
  if (sort && sortParam(sort) === undefined) return null;
  return sort;
}
