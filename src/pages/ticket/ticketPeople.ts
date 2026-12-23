// Tìm phụ huynh, học sinh cho form ticket (tạo CSN03_tao_moi, sửa CSN03): gọi list_parents, list_students ở máy chủ, chỉ trang đầu.
import { useQuery } from '@tanstack/react-query';
import { rpc, useDb, useIntSetting } from '../../lib/db';
import type { ComboOption } from '../../ui/Inputs';

type Person = {
  id: string;
  code: string;
  full_name: string;
  phone?: string | null;
  parent_name?: string;
  parent_id?: string | null;
};

/** Tìm phụ huynh hoặc học sinh ở máy chủ (list_parents, list_students); chỉ lấy trang đầu theo cỡ trang mặc định. */
export function usePeople(fn: 'list_parents' | 'list_students', query: string, enabled: boolean) {
  const supabase = useDb();
  const limit = useIntSetting('list_page_size_default');
  return useQuery({
    queryKey: ['ticket-people', fn, query, limit],
    enabled: enabled && limit !== null,
    queryFn: () =>
      rpc<{ rows: Person[] }>(supabase, fn, {
        p_filters: query === '' ? {} : { search: query },
        p_limit: limit,
        p_offset: 0,
      }),
  });
}

export const toPersonOption = (p: Person): ComboOption => ({
  value: p.id,
  label: p.full_name,
  hint: [p.code, p.parent_name ? `PH ${p.parent_name}` : p.phone].filter(Boolean).join(' · '),
  keywords: p.code,
});

type ParentChildren = {
  branch_code: string | null;
  children: { id: string; code: string; full_name: string }[];
};

/** Con của phụ huynh đã chọn (app.get_parent_record): ô Học sinh chỉ gợi ý các em này (soi UX CSKH 22/12, dòng 12). */
export function useParentChildren(parentId: string) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['ticket-parent-children', parentId],
    enabled: parentId !== '',
    queryFn: () => rpc<ParentChildren>(supabase, 'get_parent_record', { p_parent_id: parentId }),
  });
}

export type StudentEnrollment = {
  id: string;
  code: string;
  package_name: string | null;
  class_id: string | null;
  class_code: string | null;
  status_name: string | null;
};

/** Ghi danh của học sinh đã chọn (app.enrollment_list lọc student_id, trang đầu), cho ô Ghi danh của ticket. */
export function useStudentEnrollments(studentId: string) {
  const supabase = useDb();
  const limit = useIntSetting('list_page_size_default');
  return useQuery({
    queryKey: ['ticket-student-enrollments', studentId, limit],
    enabled: studentId !== '' && limit !== null,
    queryFn: () =>
      rpc<{ rows: StudentEnrollment[] }>(supabase, 'enrollment_list', {
        p_filters: { student_id: studentId },
        p_limit: limit,
        p_offset: 0,
      }),
  });
}

/** Nhãn một ghi danh ở ô chọn: mã · gói · lớp (hoặc «chưa xếp lớp») · tình trạng. */
export const toEnrollmentOption = (e: StudentEnrollment): ComboOption => ({
  value: e.id,
  label: [e.code, e.package_name].filter(Boolean).join(' · '),
  hint: [e.class_code ?? 'chưa xếp lớp', e.status_name].filter(Boolean).join(' · '),
  keywords: [e.code, e.class_code].filter(Boolean).join(' '),
});

type Sender = {
  id: string;
  code: string;
  full_name: string;
  phone?: string | null;
  branch_code?: string | null;
  children?: string[];
};

/** Gợi ý phụ huynh cho ô Người gửi (app.ticket_sender_options, mig 989): kèm cơ sở và tên con để phân biệt trùng tên (soi UX CSKH dòng 12). */
export function useSenderOptions(query: string) {
  const supabase = useDb();
  const limit = useIntSetting('list_page_size_default');
  return useQuery({
    queryKey: ['ticket-senders', query, limit],
    enabled: limit !== null,
    queryFn: () =>
      rpc<{ rows: Sender[] }>(supabase, 'ticket_sender_options', {
        p_search: query === '' ? null : query,
        p_limit: limit,
      }),
  });
}

/** Nhãn phụ huynh ở ô Người gửi: tên; dòng phụ «mã · cơ sở · con: …». */
export const toSenderOption = (p: Sender): ComboOption => ({
  value: p.id,
  label: p.full_name,
  hint: [
    p.code,
    p.branch_code,
    p.children && p.children.length > 0 ? `con: ${p.children.join(', ')}` : null,
  ]
    .filter(Boolean)
    .join(' · '),
  keywords: [p.code, p.phone].filter(Boolean).join(' '),
});
