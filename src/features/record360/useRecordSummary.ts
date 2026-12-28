// Một lần gọi thẻ tóm tắt cho mỗi hồ sơ (app.get_*_summary); đầu hồ sơ và nhãn «Mức gắn bó» dùng chung kết quả.
import { useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';
import type { ParentSummary, StudentSummary } from './summaryLogic';

/** Gốc khoá của mọi thẻ tóm tắt hồ sơ: làm mới gốc này là làm mới thẻ của mọi hồ sơ đang mở. */
export const RECORD_SUMMARY_ROOT = 'record-summary';

export const recordSummaryKey = (entityType: 'PARENT' | 'STUDENT', entityId: string) => [
  RECORD_SUMMARY_ROOT,
  entityType,
  entityId,
];

/** Khoá và hàm gọi thẻ tóm tắt: dùng chung cho hook và cho màn gọi sớm (Hồ sơ 360 gọi ngay từ id trên URL). */
export function recordSummaryQuery(
  supabase: ReturnType<typeof useDb>,
  entityType: 'PARENT' | 'STUDENT',
  entityId: string,
) {
  return {
    queryKey: recordSummaryKey(entityType, entityId),
    queryFn: (): Promise<ParentSummary | StudentSummary> =>
      entityType === 'PARENT'
        ? rpc<ParentSummary>(supabase, 'get_parent_summary', { p_parent_id: entityId })
        : rpc<StudentSummary>(supabase, 'get_student_summary', { p_student_id: entityId }),
  };
}

export function useRecordSummary(entityType: 'PARENT' | 'STUDENT', entityId: string) {
  const supabase = useDb();
  return useQuery<ParentSummary | StudentSummary>(
    recordSummaryQuery(supabase, entityType, entityId),
  );
}
