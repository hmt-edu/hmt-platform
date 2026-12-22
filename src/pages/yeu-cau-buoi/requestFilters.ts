// YC-01 Yêu cầu buổi (khuôn K03, mig 994): đổi trạng thái màn danh sách (ListState) thành bộ lọc gửi app.list_session_requests. Hàm thuần, có kiểm thử.
import type { ListState } from '../../list/types';
import type { SortState } from '../../ui/Data';
import type { GroupCounts } from '../lead/leadTypes';
import { kindName, statusName, type RequestKind, type RequestStatus } from './requestLogic';

export const REQUEST_KINDS: RequestKind[] = ['CUNG_CO', 'BO_TRO', 'HOC_BU'];
export const REQUEST_STATUSES: RequestStatus[] = [
  'NHAP',
  'CHO_DUYET',
  'DA_DUYET',
  'TU_CHOI',
  'HUY',
];

export type RequestFilters = {
  q?: string;
  kind?: string;
  status?: string[];
  status_code?: string;
  branch_id?: string;
  class_id?: string;
  created_by?: string;
  date_from?: string;
  date_to?: string;
  sort?: string;
};

/** Mặc định mở màn: lọc nhanh «Chờ duyệt» (như hai nút cũ, việc chính của Trưởng cơ sở). */
export const EMPTY_REQUEST_STATE: ListState = {
  search: '',
  quick: { status: ['CHO_DUYET'] },
  conditions: [],
  group: [],
  columns: [],
  dateField: '',
  datePreset: '',
};

/** Cột sắp được ở máy chủ → giá trị p_filters.sort (mig 994). Cột khác: mặc định mới tạo trước. */
export function requestSortParam(sort: SortState): string | undefined {
  if (sort?.key === 'when')
    return sort.direction === 'asc' ? 'session_date_asc' : 'session_date_desc';
  if (sort?.key === 'code' && sort.direction === 'asc') return 'code_asc';
  return undefined;
}

export function buildRequestFilters(state: ListState, sort: SortState = null): RequestFilters {
  const filters: RequestFilters = {};
  const q = state.search.trim();
  if (q !== '') filters.q = q;
  const kinds = (state.quick.kind ?? []).filter((k) => (REQUEST_KINDS as string[]).includes(k));
  const [kind] = kinds;
  if (kinds.length === 1 && kind !== undefined) filters.kind = kind;
  const statuses = (state.quick.status ?? []).filter((s) =>
    (REQUEST_STATUSES as string[]).includes(s),
  );
  if (statuses.length > 0) filters.status = statuses;
  for (const cond of state.conditions) {
    const value = (Array.isArray(cond.value) ? cond.value[0] : cond.value)?.trim() ?? '';
    if (value === '') continue;
    if (cond.field === 'branch' && cond.op === 'eq') filters.branch_id = value;
    if (cond.field === 'session_date' && cond.op === 'from') filters.date_from = value;
    if (cond.field === 'session_date' && cond.op === 'to') filters.date_to = value;
  }
  const s = requestSortParam(sort);
  if (s) filters.sort = s;
  return filters;
}

/** Trường nhóm của giao diện → tên trường của app.session_request_group_counts (mig 994). */
export const REQUEST_GROUP_FIELD_OF: Record<string, string> = {
  kind: 'kind',
  status: 'status',
  branch: 'branch',
  class: 'class',
};

/** Bộ lọc của MỘT nhóm (mở nhóm thì tải dòng bằng list_session_requests). Mọi trường nhóm luôn có giá trị. */
export function requestGroupFilter(field: string, key: string): RequestFilters {
  if (key === '') return {};
  if (field === 'kind') return { kind: key };
  if (field === 'status') return { status: [key] };
  if (field === 'branch') return { branch_id: key };
  if (field === 'class') return { class_id: key };
  return {};
}

/** Nhãn Loại, Tình trạng gắn ở giao diện (chữ ở requestLogic.ts); máy chủ gắn nhãn Cơ sở, Lớp. */
export function labelRequestGroups(counts: GroupCounts, fields: string[]): GroupCounts {
  const name = (field: string | undefined, key: string | null, label: string | null) => {
    if (key === null || key === '') return label;
    if (field === 'kind') return kindName(key as RequestKind);
    if (field === 'status') return statusName(key as RequestStatus);
    return label ?? key;
  };
  return {
    ...counts,
    groups: counts.groups.map((g) => ({
      ...g,
      l1: name(fields[0], g.k1, g.l1) ?? '',
      l2: g.k2 === null ? g.l2 : name(fields[1], g.k2, g.l2),
    })),
  };
}
