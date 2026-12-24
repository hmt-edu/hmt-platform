// Hàm thuần của cụm Buổi A: đổi trạng thái màn danh sách (ListState) thành bộ lọc gửi máy chủ, nhãn lớp, nhãn lý do loại khỏi danh sách.
// Cùng nhóm lọc nhanh là HOẶC, khác nhóm là VÀ (R-CRM-07). Lọc, sắp xếp, phân trang làm ở máy chủ.
import { formatDateWeekday } from '../../lib/format';
import { datePresetRange } from '../../lib/dateRange';
import type { Condition, ListState } from '../../list/types';
import type { SortState } from '../../ui/Data';
import type { SessionFilters } from './useSessionData';

/** Mặc định BUOI-01: ngày hôm nay (R-BUOI-02, canvas BUOI01 "mặc định hôm nay"). */
export const EMPTY_SESSION_STATE: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: [],
  columns: [],
  dateField: 'session_date',
  datePreset: 'today',
};

// Lọc nhanh «Chưa hoàn tất» của BUOI-01 (thay màn Buổi chưa hoàn tất): bật thì danh sách đọc session_pending_list.
export const PENDING_QUICK_KEY = 'pending';
export const PENDING_QUICK_VALUE = 'CHUA_HOAN_TAT';
export const PENDING_URL_VALUE = 'chua-hoan-tat';
export const PENDING_QUICK_GROUP = {
  key: PENDING_QUICK_KEY,
  label: 'Hoàn tất',
  options: [{ value: PENDING_QUICK_VALUE, label: 'Chưa hoàn tất' }],
};

export const isPendingMode = (state: ListState) =>
  (state.quick[PENDING_QUICK_KEY] ?? []).includes(PENDING_QUICK_VALUE);

/** Bật lọc: danh sách chưa hoàn tất gồm mọi ngày nên bỏ mốc ngày, bỏ nhóm và điều kiện mà nó không hiểu. */
export function withPendingFilter(state: ListState): ListState {
  return {
    ...state,
    // Danh sách chưa hoàn tất không lọc theo nhãn nên bỏ tick nhãn.
    quick: { ...state.quick, labels: [], [PENDING_QUICK_KEY]: [PENDING_QUICK_VALUE] },
    conditions: state.conditions.filter((c) => c.field === 'branch' || c.field === 'kind'),
    group: state.group.filter((g) => g === 'teacher'),
    columns: [],
    datePreset: '',
  };
}

/** Đổi trạng thái màn: vào hoặc ra lọc «Chưa hoàn tất» thì chỉnh phần không dùng chung giữa hai danh sách. */
export function adjustPendingMode(prev: ListState, next: ListState): ListState {
  if (isPendingMode(prev) === isPendingMode(next)) return next;
  if (isPendingMode(next)) return withPendingFilter(next);
  const quick = Object.fromEntries(
    Object.entries(next.quick).filter(([key]) => key !== 'kind' && key !== PENDING_QUICK_KEY),
  );
  return {
    ...next,
    quick,
    conditions: next.conditions.filter((c) => c.field !== 'kind'),
    columns: [],
    datePreset: next.datePreset || EMPTY_SESSION_STATE.datePreset,
  };
}

export const EMPTY_ABSENT_STATE: ListState = { ...EMPTY_SESSION_STATE, datePreset: '' };

function valuesOf(cond: Condition): string[] {
  return (Array.isArray(cond.value) ? cond.value : [cond.value])
    .map((v) => v.trim())
    .filter(Boolean);
}

const pad2 = (n: number) => String(n).padStart(2, '0'); // allow-number: độ rộng hai chữ số của ngày, tháng
/** yyyy-mm-dd theo ngày lịch của Date (datePresetRange đã dựng Date theo ngày Việt Nam). */
export function ymd(d: Date): string {
  return `${d.getFullYear()}-${pad2(d.getMonth() + 1)}-${pad2(d.getDate())}`;
}

/** Lọc theo nhãn (BA Cổng GV 29/11 mục 2, 11). Mã nhãn cố định của app.session_labels (migration 723, 732, 736, 743, 4.3). */
export const SESSION_LABEL_OPTIONS = [
  { value: 'DANG_DIEN_RA', label: 'Đang diễn ra' },
  { value: 'CON_THIEU', label: 'Còn thiếu' },
  { value: 'QUA_HAN', label: 'Quá hạn' },
  { value: 'DUNG_HAN', label: 'Đúng hạn' },
  { value: 'TRE_HAN', label: 'Trễ hạn' },
  { value: 'THIEU_NHAN_XET', label: 'Thiếu nhận xét' },
  { value: 'LECH_DIEM_DANH', label: 'Lệch điểm danh' },
  { value: 'DA_XUAT_BAO_CAO_LOP', label: 'Đã xuất báo cáo lớp' },
  { value: 'CHUA_GUI_PH', label: 'Chưa xuất báo cáo lớp' },
  { value: 'BTVN_TREO', label: 'BTVN treo' },
  { value: 'CHUA_CHOT_DS', label: 'Chưa chốt lịch' },
  { value: 'CHUA_DIEM_DANH', label: 'Chưa điểm danh' },
  { value: 'DAY_THAY', label: 'Dạy thay' },
  // KHO 4.3: buổi thêm cuối lịch bị bỏ người dạy vì trùng giờ (staff_note, mig 808), vận hành cần xếp người.
  { value: 'CAN_XEP_GV', label: 'Cần xếp giáo viên' },
  // Mig 1032 (Soi UX Đào tạo vòng 2 dòng 143): buổi đã chốt mà 0 em, không còn là việc của giáo viên; vận hành lọc để dời hoặc huỷ.
  { value: 'KHONG_CO_EM', label: 'Không có em học' },
];
const LABEL_CODES = new Set(SESSION_LABEL_OPTIONS.map((o) => o.value));

/** `statusCodes`: mã tình trạng hợp lệ (từ danh mục); mã lạ bị bỏ để không gửi lên máy chủ. */
export function buildSessionFilters(
  state: ListState,
  statusCodes: string[],
  now: Date = new Date(),
): SessionFilters {
  const filters: SessionFilters = {};
  const q = state.search.trim();
  if (q !== '') filters.q = q;
  const status = new Set<string>((state.quick.status ?? []).filter((v) => statusCodes.includes(v)));
  const labels = new Set<string>((state.quick.labels ?? []).filter((v) => LABEL_CODES.has(v)));
  const range = datePresetRange(state.datePreset, now);
  if (range) {
    filters.date_from = ymd(range.from);
    filters.date_to = ymd(range.to);
  }
  for (const cond of state.conditions) {
    const values = valuesOf(cond);
    if (values.length === 0) continue;
    if (cond.field === 'status') {
      for (const v of values) if (statusCodes.includes(v)) status.add(v);
    } else if (cond.field === 'labels') {
      for (const v of values) if (LABEL_CODES.has(v)) labels.add(v);
    } else if (cond.field === 'branch' && cond.op === 'eq') {
      filters.branch_id = values[0];
    } else if (cond.field === 'session_date' && cond.op === 'from') {
      filters.date_from = values[0];
    } else if (cond.field === 'session_date' && cond.op === 'to') {
      filters.date_to = values[0];
    }
  }
  if (status.size > 0) filters.status = [...status];
  if (labels.size > 0) filters.labels = [...labels];
  return filters;
}

/** BUOI-11: tìm theo tên học sinh, mã lớp; lọc nhanh Vắng / Chưa đến; cơ sở. */
export function buildAbsentFilters(state: ListState): SessionFilters {
  const filters: SessionFilters = {};
  const q = state.search.trim();
  if (q !== '') filters.q = q;
  const kinds = new Set<string>(state.quick.kind ?? []);
  for (const cond of state.conditions) {
    const values = valuesOf(cond);
    if (values.length === 0) continue;
    if (cond.field === 'branch' && cond.op === 'eq') filters.branch_id = values[0];
    else if (cond.field === 'kind') for (const v of values) kinds.add(v);
  }
  // Chọn đủ cả hai loại = không lọc.
  if (kinds.size === 1) filters.kind = [...kinds][0];
  return filters;
}

/** Sắp xếp BUOI-01: chỉ theo giờ (tăng dần mặc định). */
export function sessionSortParam(sort: SortState): string {
  return sort?.key === 'time' && sort.direction === 'desc' ? 'time_desc' : 'time_asc';
}

/** Nhãn lớp "môn + mã lớp", giống cụm Lớp (Chat 10/11). */
export const classLabel = (subjectName: string | null, classCode: string) =>
  subjectName ? `${subjectName} · ${classCode}` : classCode;

/**
 * "Buổi N"; buổi học bù, bổ trợ không có số (A-23-18, G18) nên hiện tên loại buổi (lấy từ danh mục SESSION_TYPE);
 * không có số cũng không có tên loại thì "—".
 */
export const sessionNoLabel = (n: number | null, typeName?: string | null) =>
  n === null ? (typeName ? typeName : '—') : `Buổi ${n}`;

/** Lý do em không vào danh sách buổi (R-GIO-02). Mã kỹ thuật cố định của D1c. */
export const EXCLUDED_LABEL: Record<string, string> = {
  CHUA_TOI_NGAY_VAO: 'Chưa tới ngày vào lớp',
  BAO_LUU: 'Đang bảo lưu',
  KET_THUC: 'Đã kết thúc ghi danh',
  HET_GIO: 'Hết giờ',
};

const MINUTES_PER_HOUR = 60; // allow-number: số phút trong một giờ

/** Hạn hoàn tất của giáo viên (BUOI-12): "Quá hạn 8 giờ" hoặc "Còn 2 giờ"; dưới một giờ thì nói phút. Số phút âm = đã quá hạn. */
export function deadlineLabel(minutesLeft: number): string {
  const abs = Math.abs(minutesLeft);
  const text = abs < MINUTES_PER_HOUR ? `${abs} phút` : `${Math.floor(abs / MINUTES_PER_HOUR)} giờ`;
  return minutesLeft < 0 ? `Quá hạn ${text}` : `Còn ${text}`;
}

/** Bên huỷ → giá trị cột applies_to của danh mục SESSION_CANCEL_REASON (anh chốt 16/10; app.cancel_session cũng xét cột này từ mig 973). */
export const CANCEL_APPLIES_TO = { TT: 'TRUNG_TAM', HS: 'HOC_SINH' } as const;

/** Đối số dời buổi; null khi thiếu hoặc giờ kết thúc không sau giờ bắt đầu (máy chủ vẫn kiểm lại). */
export function moveArgsOf(
  date: string,
  start: string,
  end: string,
  roomId: string | null,
): { date: string; start: string; end: string; roomId: string | null } | null {
  if (date === '' || start === '' || end === '' || end <= start) return null;
  return { date, start, end, roomId };
}

/**
 * BUOI-05: nút Xác nhận của hộp Dời buổi bấm được khi nào. Khoá khi giờ chưa hợp lệ, trùng giờ người dạy (R-LOP-08),
 * xếp phòng sai luật phòng học (mig 1093: room_block, máy chủ chặn), ngày đã qua (mig 944, máy chủ chặn) hoặc không đổi gì so với buổi hiện tại (Soi UX 22/12). Trước khai giảng chỉ cảnh báo, không khoá.
 */
export function canSubmitMove(m: {
  validArgs: boolean;
  teacherClashes: number;
  roomBlocks: number;
  pastDate: boolean;
  unchanged: boolean;
}): boolean {
  return m.validArgs && m.teacherClashes === 0 && m.roomBlocks === 0 && !m.pastDate && !m.unchanged;
}

/** BUOI-12: tìm theo mã lớp; lọc nhanh Quá hạn / Còn hạn (chọn cả hai = không lọc); cơ sở. */
export function buildPendingFilters(state: ListState): SessionFilters {
  const filters: SessionFilters = {};
  const q = state.search.trim();
  if (q !== '') filters.q = q;
  const kinds = new Set<string>(state.quick.kind ?? []);
  for (const cond of state.conditions) {
    const values = valuesOf(cond);
    if (values.length === 0) continue;
    if (cond.field === 'branch' && cond.op === 'eq') filters.branch_id = values[0];
    else if (cond.field === 'kind') for (const v of values) kinds.add(v);
  }
  if (kinds.size === 1) filters.kind = [...kinds][0];
  return filters;
}

/** Trường nhóm của giao diện → tên trường máy chủ (session_group_counts). */
export const SESSION_GROUP_FIELD_OF: Record<string, string> = {
  date: 'date',
  class: 'class',
  branch: 'branch',
  teacher: 'teacher',
  type: 'type',
  status: 'status',
};

/** Bộ lọc của một nhóm Group By để mở dòng của nhóm đó (khoá trống: nhóm «Chưa có»; giáo viên trống = chưa có giáo viên). */
export function sessionGroupFilter(field: string, key: string): SessionFilters {
  if (field === 'date') return key === '' ? {} : { date_from: key, date_to: key };
  if (field === 'class') return key === '' ? {} : { class_id: key };
  if (field === 'branch') return key === '' ? {} : { branch_id: key };
  if (field === 'teacher') return key === '' ? { no_teacher: true } : { teacher_id: key };
  if (field === 'type') return key === '' ? {} : { type_code: [key] };
  if (field === 'status') return key === '' ? {} : { status: [key] };
  return {};
}

/** BUOI-12 Buổi chưa Done (canvas BUOI12: Giáo viên) → tên trường của app.session_pending_group_counts. */
export const PENDING_GROUP_FIELD_OF: Record<string, string> = { teacher: 'teacher' };

/** Bộ lọc của MỘT nhóm Buổi chưa Done (để mở nhóm tải dòng bằng session_pending_list). Khoá trống: buổi chưa có giáo viên, mở không lọc thêm. */
export function pendingGroupFilter(field: string, key: string): SessionFilters {
  if (field === 'teacher' && key !== '') return { teacher_id: key };
  return {};
}

/** BUOI-11 Điểm danh vận hành trong ngày (canvas BUOI11: Tình trạng Vắng, Chưa tới) → tên trường của app.absent_today_group_counts. */
export const ABSENT_GROUP_FIELD_OF: Record<string, string> = { status: 'status' };

/** Bộ lọc của MỘT nhóm Điểm danh trong ngày (để mở nhóm tải dòng bằng absent_today_list; dùng bộ lọc kind có sẵn). */
export function absentGroupFilter(field: string, key: string): SessionFilters {
  if (field === 'status' && key !== '') return { kind: key };
  return {};
}

const DONE_MODE_LABEL = {
  TU_DONG: 'Tự động',
  TAY: 'Hoàn thành tay',
  HANG_LOAT: 'Hoàn thành hàng loạt',
} as const;

/** Câu "cách hoàn tất" của buổi Done (R-GIO-09, R-GIO-12); buổi Done trước khi có cột này thì trả null. */
export function doneModeLabel(info: {
  done_mode: keyof typeof DONE_MODE_LABEL | null;
  done_by_name: string | null;
  done_reason: string | null;
}): string | null {
  if (!info.done_mode) return null;
  return [
    DONE_MODE_LABEL[info.done_mode],
    info.done_by_name,
    info.done_reason && `Lý do: ${info.done_reason}`,
  ]
    .filter(Boolean)
    .join(' · ');
}

/** BUOI-05 Dời buổi: câu cảnh báo «trước ngày khai giảng… vẫn lưu được» chỉ hiện khi ngày chưa bị chặn vì đã qua (Soi UX dòng 149). */
export function moveBeforeStartNotice(
  pastDate: boolean,
  beforeStart: string | null,
): string | null {
  return pastDate ? null : beforeStart;
}

/**
 * Tiêu đề thẻ thân bản ghi buổi (BUOI-02; Soi UX Đào tạo dòng 160): đầu trang đã ghi «mã lớp · Buổi n» nên thẻ không lặp mã lớp,
 * chỉ ghi môn · buổi · ngày có thứ, ví dụ «Toán · Buổi 3 · T4 23/12/2026».
 */
export function sessionCardTitle(s: {
  subject_name: string;
  session_no: number | null;
  type_name: string;
  session_date: string;
}): string {
  return [
    s.subject_name,
    sessionNoLabel(s.session_no, s.type_name),
    formatDateWeekday(s.session_date),
  ]
    .filter((part) => part !== '')
    .join(' · ');
}
