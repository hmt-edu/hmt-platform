// Chốt buổi khi giáo viên bấm «Tiếp: Nhận xét» (Chat 09/12 02:48, mig 822): tự lưu không chốt buổi giữa lúc gõ,
// nên bước này gọi app.save_attendance_teacher với danh sách rỗng và p_complete = true. Đủ bốn bước và buổi đã kết thúc thì
// máy chủ chuyển Hoàn thành (A-23-12); chưa đủ thì không đổi gì.
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';
import { refreshSession } from './sessionCache';

export function useCompleteSession(sessionId: string) {
  const supabase = useDb();
  const client = useQueryClient();
  return useMutation({
    mutationFn: () =>
      rpc<unknown>(supabase, 'save_attendance_teacher', {
        p_session_id: sessionId,
        p_entries: [],
        p_complete: true,
      }),
    onSuccess: () => refreshSession(client, sessionId),
  });
}
