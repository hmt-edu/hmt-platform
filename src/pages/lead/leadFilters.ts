// Đổi trạng thái màn danh sách (ListState) thành bộ lọc gửi các hàm Lead trong cơ sở dữ liệu (list_leads, lead_board,
// lead_group_counts, export_leads dùng chung một bộ lọc). Hàm thuần, có kiểm thử. R-CRM-07: cùng nhóm HOẶC, khác nhóm VÀ.
import { datePresetInstants } from '../../lib/dateRange';
import { vnDayStartOf } from '../../lib/vnDay';
import type { SortState } from '../../ui/Data';
import { NO_SUPPORTER } from '../../features/assign/useRecordStaff';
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
  // Sale phụ trách (mig 900).
  owner: 'owner_ids',
  // Cơ hội (mig 893): lý do bỏ test, nguồn tạo, phiếu test mới nhất.
  skip_reason: 'skip_reason',
  origin: 'origin',
  test_status: 'test_status',
  test_level: 'test_level',
  // Cơ hội (mig 897).
  opportunity_kind: 'opportunity_kind',
  stop_reason_group: 'stop_reason_group',
  stop_reason: 'stop_reason',
};

/** Trường lọc chứa chữ (một ô gõ) → khoá bộ lọc của máy chủ (mig 893: không phân biệt dấu). */
const TEXT_FIELDS: Record<string, string> = {
  school: 'school_q',
  need: 'need_q',
  goal: 'goal_q',
  self_rating: 'self_rating_q',
};

/** Trường lọc theo ngày (từ ngày, đến ngày) → tiền tố khoá `<tiền tố>_from`, `<tiền tố>_to` của máy chủ. */
const DATE_PREFIX: Record<string, string> = {
  created: 'created',
  assigned: 'assigned',
  updated: 'updated',
  stage_changed: 'stage_changed',
  last_activity: 'last_activity',
  order_closed: 'order_closed',
  test: 'test',
  birth: 'birth',
  next: 'next',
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
  // Lọc nhanh «Stage» (Soi UX 22/12, TS-L5 dòng 7, 30): như điều kiện Stage của Lọc nâng cao (cùng trường là HOẶC).
  const quickStages = (state.quick.stage ?? []).filter(Boolean);
  if (quickStages.length > 0) filters.stage = [...new Set(quickStages)];
  // Lọc nhanh «Sale phụ trách» (Soi UX TS-01 dòng 7): như điều kiện Sale phụ trách của Lọc nâng cao (gộp HOẶC với điều kiện đó).
  const quickOwners = (state.quick.owner ?? []).filter(Boolean);
  if (quickOwners.length > 0) filters.owner_ids = [...new Set(quickOwners)];

  for (const cond of state.conditions) {
    const values = valuesOf(cond);
    if (values.length === 0) continue;
    const listKey = LIST_FIELDS[cond.field];
    if (listKey) {
      const current = (filters[listKey] as string[] | undefined) ?? [];
      filters[listKey] = [...new Set([...current, ...values])];
    } else if (cond.field === 'supporter') {
      // Sale hỗ trợ (mig 900): «Chưa giao» là một lựa chọn, HOẶC với các người đã chọn.
      const people = values.filter((v) => v !== NO_SUPPORTER);
      const current = (filters.supporter_ids as string[] | undefined) ?? [];
      if (people.length > 0) filters.supporter_ids = [...new Set([...current, ...people])];
      if (people.length < values.length) filters.supporter_none = true;
    } else if (cond.field === 'campaign' && cond.op === 'eq') {
      filters.campaign_id = values[0];
    } else if (cond.field === 'branch' && cond.op === 'eq') {
      filters.branch_id = values[0];
    } else if (cond.field === 'import_batch' && cond.op === 'eq') {
      filters.import_batch_id = values[0];
    } else if (TEXT_FIELDS[cond.field]) {
      filters[TEXT_FIELDS[cond.field] as string] = values[0];
    } else if (cond.field === 'birth_year_from' || cond.field === 'birth_year_to') {
      if (/^\d+$/.test(values[0] ?? '')) filters[cond.field] = Number(values[0]);
    } else if (cond.field === 'info_missing') {
      filters.info_missing = values[0] === 'yes';
    } else if (DATE_PREFIX[cond.field] && cond.op === 'from') {
      const start = vnDayStartOf(values[0] ?? '');
      if (start) filters[`${DATE_PREFIX[cond.field]}_from`] = start.toISOString();
    } else if (DATE_PREFIX[cond.field] && cond.op === 'to') {
      const start = vnDayStartOf(values[0] ?? '');
      if (start)
        filters[`${DATE_PREFIX[cond.field]}_to`] = new Date(start.getTime() + DAY_MS).toISOString();
    }
  }

  const range = datePresetInstants(state.datePreset, today);
  // Ô «Ngày»: mốc nhanh áp cho trường ngày đang chọn (Ngày tạo, ngày giao, cập nhật, chuyển giai đoạn, hoạt động...).
  const prefix = DATE_PREFIX[state.dateField];
  if (range && prefix) {
    filters[`${prefix}_from`] = range.from.toISOString();
    filters[`${prefix}_to`] = new Date(range.to.getTime() + 1).toISOString();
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
const ALWAYS_SET = new Set([
  'stage',
  'source_type',
  'source',
  'owner',
  'branch',
  'created_at',
  'assigned_at',
  'updated_at',
  'stage_changed_at',
  'last_activity_at',
  'origin',
  'info_missing',
  'care_status',
  'opportunity_kind',
]);

/** Trường nhóm có thể trống → tên trong `empty_fields` của máy chủ khi khác tên trường nhóm (mig 893). */
const EMPTY_NAME: Record<string, string> = { external_order_closed_on: 'order_closed' };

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
  'self_rating',
  'skip_reason',
  'external_order_closed_on',
  'test_at',
  'test_status',
  'test_level',
  'stop_reason_group',
  'stop_reason',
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
  if (level === 'quy') {
    // Khoá «YYYY-Qn»: quý n (1–4) của năm.
    const m = /^(\d{4})-Q([1-4])$/.exec(key);
    if (!m) return null;
    const first = (Number(m[2]) - 1) * QUARTER_MONTHS + 1;
    const next = first + QUARTER_MONTHS;
    const start = vnDayStartOf(`${m[1]}-${String(first).padStart(2, '0')}-01`);
    const end =
      next > MONTHS_IN_YEAR
        ? vnDayStartOf(`${Number(m[1]) + 1}-01-01`)
        : vnDayStartOf(`${m[1]}-${String(next).padStart(2, '0')}-01`);
    return start && end ? { from: start.toISOString(), to: end.toISOString() } : null;
  }
  if (level === 'nam') {
    const m = /^(\d{4})$/.exec(key);
    if (!m) return null;
    const start = vnDayStartOf(`${m[1]}-01-01`);
    const end = vnDayStartOf(`${Number(m[1]) + 1}-01-01`);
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
const QUARTER_MONTHS = 3; // allow-number: số tháng trong một quý lịch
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
          ? { empty_fields: [EMPTY_NAME[field] ?? field] }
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
      case 'self_rating':
        return { self_rating: key };
      case 'skip_reason':
      case 'origin':
      case 'test_status':
      case 'test_level':
      case 'care_status':
      case 'opportunity_kind':
      case 'stop_reason_group':
      case 'stop_reason':
        return { [field]: [key] };
      case 'info_missing':
        return { info_missing: key === 'true' };
      default: {
        const prefix = DATE_GROUP_PREFIX[field];
        if (!prefix) return null;
        const span = groupDateSpan(key, dateLevels[field] ?? 'thang');
        return span ? { [`${prefix}_from`]: span.from, [`${prefix}_to`]: span.to } : null;
      }
    }
  };
}

/** Trường nhóm kiểu ngày → tiền tố khoá lọc khoảng của máy chủ (mig 893). */
const DATE_GROUP_PREFIX: Record<string, string> = {
  created_at: 'created',
  next_appointment_at: 'next',
  assigned_at: 'assigned',
  updated_at: 'updated',
  stage_changed_at: 'stage_changed',
  last_activity_at: 'last_activity',
  external_order_closed_on: 'order_closed',
  test_at: 'test',
};

/** Ghép bộ lọc đang chọn với bộ lọc của nhóm: khoảng ngày lấy phần giao (nhóm không nới rộng bộ lọc ngày), còn lại nhóm ghi đè. */
export function mergeLeadFilters(base: LeadFilters, group: LeadFilters): LeadFilters {
  const merged: LeadFilters = { ...base, ...group };
  for (const prefix of Object.values(DATE_GROUP_PREFIX)) {
    const from = `${prefix}_from`;
    const to = `${prefix}_to`;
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
  // Cơ hội (mig 893).
  self_rating: 'self_rating',
  skip_reason: 'skip_reason',
  origin: 'origin',
  info_missing: 'info_missing',
  assigned_at: 'assigned_at',
  updated_at: 'updated_at',
  stage_changed_at: 'stage_changed_at',
  last_activity_at: 'last_activity_at',
  external_order_closed_on: 'external_order_closed_on',
  test_at: 'test_at',
  test_status: 'test_status',
  test_level: 'test_level',
  // Cơ hội (mig 897).
  care_status: 'care_status',
  opportunity_kind: 'opportunity_kind',
  stop_reason_group: 'stop_reason_group',
  stop_reason: 'stop_reason',
};

/** Sắp xếp: chỉ các kiểu máy chủ hỗ trợ (mới nhất, cũ nhất, lịch hẹn gần nhất, tên A-Z); khác thì mặc định. */
export function sortParam(sort: SortState): string | undefined {
  if (!sort) return undefined;
  if (sort.key === 'created') return sort.direction === 'asc' ? 'created_asc' : 'created_desc';
  // Mig 956 (Soi UX 22/12, TS-L4 dòng 5): máy chủ sắp được hai chiều, thêm Mã và Stage.
  const dir = sort.direction === 'asc' ? 'asc' : 'desc';
  if (sort.key === 'next') return `next_appointment_${dir}`;
  if (sort.key === 'parent') return `name_${dir}`;
  if (sort.key === 'code') return `code_${dir}`;
  if (sort.key === 'stage') return `stage_${dir}`;
  return undefined;
}

/** Bấm đổi chiều sắp xếp: cột chỉ hỗ trợ một chiều thì lần bấm thứ hai bỏ sắp xếp (không hiện mũi tên sai). */
export function nextSort(sort: SortState): SortState {
  if (sort && sortParam(sort) === undefined) return null;
  return sort;
}
