// Đổi trạng thái màn danh sách lớp (ListState) thành bộ lọc gửi app.list_classes. Hàm thuần, có kiểm thử.
import type { Condition, ListState } from '../../list/types';

export type ClassFilters = Record<string, unknown>;

/** Giá trị chip nhanh «Lệch lịch» (nhóm `off`): lớp có em đang lệch lịch (mig 784). */
export const OFF_QUICK_VALUE = '1';
/** Chip nhóm «Còn thiếu» (mig 1021): lớp chưa có khung giờ đang dùng; lớp chưa có khung giờ nào có giáo viên. Cùng nhóm là HOẶC. */
export const MISSING_SCHEDULE = 'SCHEDULE';
export const MISSING_TEACHER = 'TEACHER';

const PRIVATE_TYPE_CODE = 'LR';
/** Khoá nhóm lớp riêng chưa chọn Cơ bản/Nâng cao (app.class_group_counts, mig 775). */
export const PRIVATE_NO_LEVEL_KEY = 'LR_CHUA_CAP';

function valuesOf(cond: Condition): string[] {
  return (Array.isArray(cond.value) ? cond.value : [cond.value])
    .map((v) => v.trim())
    .filter(Boolean);
}

/**
 * Tìm theo mã lớp hoặc mã cũ (R-LOP-15). Nhóm lọc nhanh "Tình trạng duyệt" và "Tình trạng vận hành" (cùng nhóm là HOẶC).
 * Điều kiện nâng cao: cơ sở, môn, khối, phân loại, hình thức tổ chức, giáo viên, thứ, phòng (là; ba khoá sau là khung giờ đang dùng, mig 1016). Phân loại Cơ bản/Nâng cao khớp cả lớp riêng cùng cấp (mig 775). Điều kiện "khác" máy chủ chưa hiểu nên bỏ qua.
 */
export function buildClassFilters(state: ListState): ClassFilters {
  const filters: ClassFilters = {};
  const q = state.search.trim();
  if (q !== '') filters.search = q;
  const status = state.quick.status ?? [];
  if (status.length > 0) filters.status = status;
  const operating = state.quick.operating ?? [];
  if (operating.length > 0) filters.operating = operating;
  if ((state.quick.off ?? []).includes(OFF_QUICK_VALUE)) filters.schedule_off = true;
  const missing = (state.quick.missing ?? []).filter(
    (v) => v === MISSING_SCHEDULE || v === MISSING_TEACHER,
  );
  if (missing.length > 0) filters.missing = missing;
  for (const cond of state.conditions) {
    const values = valuesOf(cond);
    if (values.length === 0 || cond.op !== 'eq') continue;
    if (cond.field === 'branch') filters.branch_id = values[0];
    else if (cond.field === 'subject') filters.subject_code = values[0];
    else if (cond.field === 'grade') filters.grade_code = values[0];
    else if (cond.field === 'type') filters.class_type_code = values[0];
    else if (cond.field === 'org') filters.org_code = values[0];
    else if (cond.field === 'teacher') filters.teacher_id = values[0];
    else if (cond.field === 'weekday') filters.weekday = Number(values[0]);
    else if (cond.field === 'room') filters.room_id = values[0];
  }
  // Giá trị cũ «Phân loại = Lớp riêng» (Favorites đã lưu) nghĩa là Hình thức tổ chức Lớp riêng. Gửi bằng org_code để mở nhóm
  // «Phân loại» (thêm class_type_code của nhóm) không ghi đè mất điều kiện này (Ra soát 01/12 20:16).
  if (filters.class_type_code === PRIVATE_TYPE_CODE && filters.org_code !== 'CHUNG') {
    delete filters.class_type_code;
    filters.org_code = 'RIENG';
  }
  return filters;
}

/** Cơ sở để lấy danh sách Giáo viên, Phòng cho bộ lọc: cơ sở đang xem, không có thì cơ sở đã chọn trong Lọc nâng cao. */
export function classOptionBranch(viewBranch: string | null | undefined, state: ListState): string {
  if (viewBranch) return viewBranch;
  const cond = state.conditions.find((c) => c.field === 'branch' && c.op === 'eq');
  return cond ? (valuesOf(cond)[0] ?? '') : '';
}

/** Khoá nhóm «Phân loại» của một dòng, khớp khoá máy chủ: cấp thật; lớp riêng chưa có cấp ở nhóm riêng. */
export function classTypeGroupKey(r: {
  class_type_code: string;
  private_type_code?: string | null | undefined;
}): string {
  if (r.class_type_code === PRIVATE_TYPE_CODE && !r.private_type_code) return PRIVATE_NO_LEVEL_KEY;
  return r.private_type_code ?? r.class_type_code;
}

/** Cột sắp được ở máy chủ (mig 1015, 1040, Soi UX Đào tạo dòng 11): Mã lớp, Môn, Cơ sở, Sĩ số, Khai giảng, Thứ, Giờ học, Giáo viên. */
const SORTABLE_CLASS_KEYS = [
  'code',
  'subject',
  'branch',
  'size',
  'start',
  'weekday',
  'time',
  'teacher',
];

/** Bấm tiêu đề cột: giữ cách sắp nếu cột sắp được ở máy chủ, không thì bỏ sắp (Ra soát 07:40: Môn, Cơ sở, Sĩ số bị bỏ). */
export function acceptClassSort<T extends { key: string } | null>(next: T): T | null {
  return next !== null && SORTABLE_CLASS_KEYS.includes(next.key) ? next : null;
}

export function classSortParam(key: string | null, direction: 'asc' | 'desc' | null): string {
  if (key === null || direction === null || !SORTABLE_CLASS_KEYS.includes(key)) return 'code_asc';
  return `${key}_${direction}`;
}

/** Trường nhóm của giao diện Lớp (khoá cấu hình) → tên trường của app.class_group_counts. */
export const CLASS_GROUP_FIELD_OF: Record<string, string> = {
  subject: 'subject',
  grade: 'grade',
  type: 'type',
  branch: 'branch',
  status: 'status',
  operating: 'operating',
};

/** Bộ lọc của MỘT nhóm (để mở nhóm tải dòng bằng list_classes). Khoá rỗng («Chưa có») không lọc thêm. */
export function classGroupFilter(field: string, key: string): ClassFilters {
  if (key === '') return {};
  if (field === 'subject') return { subject_code: key };
  if (field === 'grade') return { grade_code: key };
  if (field === 'type') return { class_type_code: key };
  if (field === 'branch') return { branch_id: key };
  if (field === 'status') return { status: [key] };
  if (field === 'operating') return { operating: [key] };
  return {};
}
