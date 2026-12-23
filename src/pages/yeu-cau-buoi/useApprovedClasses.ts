// Lớp đã duyệt cho ô chọn lớp của các biểu mẫu tạo yêu cầu buổi (tìm ở máy chủ).
import { keepPreviousData, useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';
import type { ClassPage, ClassRow } from '../lop/classTypes';

const CLASS_LIMIT = 100; // allow-number: trần số lớp liệt kê trong ô chọn (tối đa 100 một lần gọi, quy ước phân trang)

/** Lớp đã duyệt (R-BUOI-04: chỉ lớp đã duyệt mới chèn buổi), tìm theo mã hoặc môn ở máy chủ. */
export function useApprovedClasses(search: string) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['request-classes', search],
    placeholderData: keepPreviousData,
    queryFn: () =>
      rpc<ClassPage>(supabase, 'list_classes', {
        p_filters:
          search.trim() === ''
            ? { status: ['DA_DUYET'] }
            : { status: ['DA_DUYET'], search: search.trim() },
        p_sort: 'code_desc',
        p_limit: CLASS_LIMIT,
        p_offset: 0,
      }),
  });
}

export function classLabel(c: Pick<ClassRow, 'subject_name' | 'subject_code' | 'code'>): string {
  return `${c.subject_name ?? c.subject_code} · ${c.code}`;
}
