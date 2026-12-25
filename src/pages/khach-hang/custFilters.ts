// Đổi trạng thái màn danh sách (ListState) thành bộ lọc gửi app.list_parents, app.list_students. Hàm thuần, có kiểm thử.
import type { Condition, ListState } from '../../list/types';

export type CustFilters = Record<string, unknown>;

const valuesOf = (c: Condition): string[] =>
  (Array.isArray(c.value) ? c.value : [c.value]).map((v) => v.trim()).filter(Boolean);

/** Phụ huynh: tìm theo tên, SĐT, mã; nhóm lọc nhanh Tình trạng (Có con đang học / Chưa có con đang học); điều kiện cơ sở tiếp nhận. */
export function buildParentFilters(state: ListState): CustFilters {
  const f: CustFilters = {};
  const q = state.search.trim();
  if (q !== '') f.search = q;
  const status = state.quick.status ?? [];
  if (status.length > 0) f.status = status;
  // Lọc nhanh «Cần bổ sung · Thiếu tên phụ huynh» (thư Chat 16:18 25/12).
  if ((state.quick.missing ?? []).includes('THIEU')) f.missing_name = true;
  for (const c of state.conditions) {
    const v = valuesOf(c);
    if (v.length > 0 && c.op === 'eq' && c.field === 'branch') f.branch_id = v[0];
    if (v.length > 0 && c.op === 'eq' && c.field === 'studying') f.studying_branch_id = v[0];
    // Mig 996 (soi UX Khách hàng dòng 3): Còn nợ / Thu thừa; lần liên hệ cuối «đến ngày X» = chưa liên hệ từ ngày X+1.
    if (v.length > 0 && c.op === 'eq' && c.field === 'balance') f.balance_sign = v[0];
    // Mig 1103: phụ huynh nạp chưa có tên.
    if (c.op === 'eq' && c.field === 'name_missing' && v[0] === 'THIEU') f.missing_name = true;
    if (v.length > 0 && c.op === 'to' && c.field === 'last_contact') {
      const next = nextDay(v[0] ?? '');
      if (next) f.last_contact_before = next;
    }
  }
  return f;
}

/** Ngày kế tiếp của chuỗi YYYY-MM-DD (lịch, không theo múi giờ); chuỗi sai thì null. */
export function nextDay(day: string): string | null {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(day);
  if (!m) return null;
  const d = new Date(Date.UTC(Number(m[1]), Number(m[2]) - 1, Number(m[3]) + 1));
  return d.toISOString().slice(0, 10);
}

/** Học sinh: tìm theo tên, mã, mã cũ; nhóm lọc nhanh Tình trạng; điều kiện cơ sở, khối. */
export function buildStudentFilters(state: ListState): CustFilters {
  const f: CustFilters = {};
  const q = state.search.trim();
  if (q !== '') f.search = q;
  const status = state.quick.status ?? [];
  if (status.length > 0) f.status = status;
  // Lọc nhanh «Cần bổ sung · Thiếu năm sinh» (thư Chat 16:18 25/12).
  if ((state.quick.missing ?? []).includes('THIEU')) f.missing_birth_year = true;
  for (const c of state.conditions) {
    const v = valuesOf(c);
    if (v.length === 0 || c.op !== 'eq') continue;
    if (c.field === 'branch') f.branch_id = v[0];
    else if (c.field === 'grade') f.grade = v[0];
    else if (c.field === 'birth_year' && v[0] === 'THIEU') f.missing_birth_year = true;
  }
  return f;
}

/** Trường nhóm của giao diện Phụ huynh (khoá cấu hình) → tên trường của app.parent_group_counts. */
export const PARENT_GROUP_FIELD_OF: Record<string, string> = { status: 'status', branch: 'branch' };

/** Bộ lọc của MỘT nhóm (để mở nhóm tải dòng bằng list_parents). */
export function parentGroupFilter(field: string, key: string): CustFilters {
  if (key === '') return {};
  if (field === 'status') return { status: [key] };
  if (field === 'branch') return { branch_id: key };
  return {};
}

/** Trường nhóm của giao diện Học sinh (khoá cấu hình) → tên trường của app.student_group_counts (canvas KH04: Tình trạng, Khối, Cơ sở tiếp nhận). */
export const STUDENT_GROUP_FIELD_OF: Record<string, string> = {
  status: 'status',
  grade: 'grade',
  branch: 'branch',
};

/** Bộ lọc của MỘT nhóm Học sinh (để mở nhóm tải dòng bằng list_students). */
export function studentGroupFilter(field: string, key: string): CustFilters {
  if (key === '') return {};
  if (field === 'status') return { status: [key] };
  if (field === 'grade') return { grade: key };
  if (field === 'branch') return { branch_id: key };
  return {};
}

/** Đường dẫn «Tạo ticket» từ hồ sơ phụ huynh: màn tạo ticket điền sẵn phụ huynh (id) và ô tìm theo mã. */
export function newTicketForParentPath(id: string, code: string): string {
  return `/crm/ticket/moi?phu-huynh=${id}&ma=${encodeURIComponent(code)}`;
}

export function custSortParam(key: string | null, direction: 'asc' | 'desc' | null): string {
  if (key === 'name') return 'name_asc';
  if (key === 'code' && direction === 'desc') return 'code_desc';
  return 'code_asc';
}
