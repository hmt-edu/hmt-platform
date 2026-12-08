// Gọi dữ liệu màn GV-07: màn chấm (một lần gọi), mở nhận xét của buổi, lưu cả màn (một lần gọi, một giao dịch), xem trước lời nhắn phụ huynh.
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';
import { refreshSession } from './sessionCache';
import type { SaveReview } from './review';
import { reviewSheetQuery } from './sessionSheets';

export function useReviewSheet(sessionId: string | undefined) {
  const supabase = useDb();
  return useQuery({ ...reviewSheetQuery(supabase, sessionId), enabled: Boolean(sessionId) });
}

export function useOpenReview(sessionId: string) {
  const supabase = useDb();
  const client = useQueryClient();
  return useMutation({
    mutationFn: () => rpc<number>(supabase, 'open_session_review', { p_session_id: sessionId }),
    onSuccess: () => client.invalidateQueries({ queryKey: ['gv-review-sheet', sessionId] }),
  });
}

export function useSaveReview(sessionId: string) {
  const supabase = useDb();
  const client = useQueryClient();
  return useMutation({
    mutationFn: (input: SaveReview) =>
      rpc<number>(supabase, 'save_review_grading', {
        p_session_id: sessionId,
        p_criteria: input.criteria,
        p_scores: input.scores,
        p_notes: input.notes,
        // Mig 822 (Chat 09/12 03:14): tự lưu không chốt buổi; chốt khi bấm «‹ Về buổi dạy» hoặc pg_cron.
        p_complete: false,
      }),
    // Chờ tải lại màn chấm rồi mới coi là lưu xong: bản nháp bị xoá sau đó, nếu dữ liệu còn cũ thì ô vừa lưu hiện lại
    // «Chưa đánh giá» và «Cả lớp mức N» có thể đè lên điểm vừa chấm tay.
    onSuccess: () => refreshSession(client, sessionId),
  });
}

export type ParentHint = { kind: string; level: number | null; phrases: string[] };

export function useParentHint(sessionId: string, studentId: string | null, enabled: boolean) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['gv-parent-hint', sessionId, studentId],
    enabled: enabled && studentId !== null,
    queryFn: () =>
      rpc<ParentHint>(supabase, 'parent_message_hint', {
        p_session_id: sessionId,
        p_student_id: studentId,
      }),
  });
}
