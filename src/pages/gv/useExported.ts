// GV-07X: danh sách em đã xuất nhận xét của buổi (app.review_exported_students) và đặt dấu Đã xuất (app.set_reviews_exported, mig 823, R-V2-38: chỉ để nhìn).
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';

export function useExportedStudents(sessionId: string, enabled = true) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['gv-exported', sessionId],
    enabled,
    retry: false,
    queryFn: () => rpc<string[]>(supabase, 'review_exported_students', { p_session_id: sessionId }),
  });
}

export function useMarkExported(sessionId: string) {
  const supabase = useDb();
  const client = useQueryClient();
  return useMutation({
    // Một lần gọi cho cả mảng em, một giao dịch (migration 823), không gọi lặp từng em.
    mutationFn: (studentIds: string[]) =>
      rpc<number>(supabase, 'set_reviews_exported', {
        p_session_id: sessionId,
        p_student_ids: studentIds,
        p_exported: true,
      }),
    onSettled: () => client.invalidateQueries({ queryKey: ['gv-exported', sessionId] }),
  });
}
