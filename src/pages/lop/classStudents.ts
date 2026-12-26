// LOP-09 Học sinh của lớp (danh sách K03): kiểu dữ liệu, bộ lọc gửi app.list_class_students, sắp xếp, gọi dữ liệu. Hàm thuần có kiểm thử.
import { keepPreviousData, useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';
import type { ListState } from '../../list/types';
import type { GroupCounts } from '../lead/leadTypes';
import { classDisplayName } from './classLabels';
import { HOURS_CHECK_QUICK_VALUE } from '../ghi-danh/enrollFilters';

export type ClassStudentRow = {
  id: string;
  student_id: string;
  student_code: string;
  full_name: string;
  enrollment_id: string;
  enrollment_code: string;
  enrollment_status: string;
  branch_code: string | null;
  delivery_mode_code: string | null;
  /** Null ở dòng Dừng nạp thiếu ngày (mig MIGSO) khi ghi danh không có ngày bắt đầu. */
  start_date: string | null;
  end_date: string | null;
  end_reason: string | null;
  /** Mig MIGSO (Tester 18:57 26/12): ghi danh Dừng nạp thiếu ngày dừng, không có dòng xếp lớp: đã rời lớp, ngày rời để trống. */
  left?: boolean;
  hours_left: number;
  /** Mig 980 (LOP-03 dòng 25): hết giờ dự kiến (như GD-07) và cờ giờ còn ≤ ngưỡng upsale của cơ sở lớp. */
  expected_end?: string | null;
  below_threshold?: boolean;
  /** Mig 1098 (Q-192): ghi danh nạp còn dấu «Cần kiểm giờ». */
  hours_unknown?: boolean;
};
export type ClassStudentPage = { total: number; rows: ClassStudentRow[] };
export type ClassStudentFilters = Record<string, unknown>;

export const EMPTY_CLASS_STUDENT_STATE: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: [],
  columns: [],
  dateField: '',
  datePreset: '',
};

/** Tìm theo tên, mã học sinh, mã ghi danh; nhóm lọc nhanh «Tình trạng» (đang học, đã rời) và «Hình thức học» (cùng nhóm là HOẶC). */
export function buildClassStudentFilters(state: ListState): ClassStudentFilters {
  const filters: ClassStudentFilters = {};
  const q = state.search.trim();
  if (q !== '') filters.search = q;
  const have = state.quick.state ?? [];
  if (have.length > 0) filters.state = have;
  const delivery = state.quick.delivery ?? [];
  if (delivery.length > 0) filters.delivery = delivery;
  // Mig 1112 (Q-192, Chat 16:18): em có ghi danh nạp còn dấu «Cần kiểm giờ».
  if ((state.quick.hcheck ?? []).includes(HOURS_CHECK_QUICK_VALUE)) filters.hours_check = true;
  return filters;
}

/** Trường nhóm giao diện LOP-09 (canvas LOP09: Tình trạng, Cơ sở phụ trách, Hình thức học) → tên trường của app.class_student_group_counts. */
export const CLASS_STUDENT_GROUP_FIELD_OF: Record<string, string> = {
  state: 'state',
  branch: 'branch',
  delivery: 'delivery',
};

/** Bộ lọc của MỘT nhóm (để mở nhóm tải dòng bằng list_class_students). */
export function classStudentGroupFilter(field: string, key: string): ClassStudentFilters {
  if (key === '') return {};
  if (field === 'state') return { state: [key] };
  if (field === 'branch') return { branch_id: key };
  if (field === 'delivery') return { delivery: [key] };
  return {};
}

/** Số dòng xếp lớp theo trường nhóm (Group By ở máy chủ, tối đa hai cấp): app.class_student_group_counts, bộ lọc giống list_class_students. */
export function useClassStudentGroupCounts(
  classId: string | undefined,
  filters: ClassStudentFilters,
  fields: string[],
  enabled: boolean,
) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['class-student-groups', classId, filters, fields],
    enabled: enabled && classId !== undefined && fields.length > 0,
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<GroupCounts>(supabase, 'class_student_group_counts', {
        p_class_id: classId,
        p_filters: filters,
        p_fields: fields,
      }),
  });
}

export function classStudentSortParam(
  key: string | null,
  direction: 'asc' | 'desc' | null,
): string {
  if (key === 'start' && direction === 'desc') return 'start_desc';
  if (key === 'hours' && direction === 'asc') return 'hours_asc';
  return 'name_asc';
}

export function useClassStudentPage(
  classId: string | undefined,
  filters: ClassStudentFilters,
  sort: string,
  offset: number,
  limit: number | null,
  enabled = true,
) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['class-students', classId, filters, sort, offset, limit],
    enabled: enabled && classId !== undefined && limit !== null,
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<ClassStudentPage>(supabase, 'list_class_students', {
        p_class_id: classId,
        p_filters: filters,
        p_sort: sort,
        p_limit: limit,
        p_offset: offset,
      }),
  });
}

/** Tên lớp ở tiêu đề LOP-09: cùng tên hiển thị với danh sách và Kanban (Soi UX LOP-01 dòng 16), ví dụ «Đại số 9 Cơ bản A». */
export const classTitleLabel = classDisplayName;

/** Đường dẫn «Xếp thêm»: Chờ xếp lớp của cơ sở lớp này, lớp đích đi theo để hộp Xếp lớp chọn sẵn (Soi UX LOP-03). */
export function addMoreHref(
  classId: string | undefined,
  cls: { code: string; branch_id: string } | undefined,
): string {
  const params = new URLSearchParams({ loc: 'cho-xep-lop' });
  if (classId && cls) {
    params.set('lop', classId);
    params.set('ma-lop', cls.code);
    params.set('co-so', cls.branch_id);
  }
  return `/crm/ghi-danh?${params.toString()}`;
}
