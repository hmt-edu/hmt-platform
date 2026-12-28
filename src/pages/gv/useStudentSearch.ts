import { keepPreviousData, useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';
import { useDebounced } from '../../lib/useDebounced';
import { scheduleSearchText } from './scheduleListFilters';
import type { MySession } from './todayLogic';

const MIN_CHARS = 2; // allow-number: gõ từ hai chữ mới hỏi máy chủ tên học sinh (một chữ khớp gần hết lớp)
const MAX_IDS = 100; // allow-number: trần buổi một lần tìm của app.teacher_sessions_by_student (một trang)

/**
 * Ô tìm Lịch dạy theo tên học sinh (mig 1133): hỏi máy chủ những buổi đang hiện có em trùng tên (bỏ dấu, không phân biệt hoa thường),
 * trả hàm chữ tìm của một buổi dùng chung với lọc môn, mã lớp: buổi khớp tên thì kèm luôn chữ đang tìm nên ô tìm khớp.
 * Máy chủ chỉ trả mã buổi của chính giáo viên (R-GV-08, R-GV-13); trình duyệt không tải tên học sinh.
 */
export function useStudentSearch(rows: MySession[], search: string): (s: MySession) => string {
  const supabase = useDb();
  const typed = search.trim();
  const q = useDebounced(typed);
  const ids = rows.slice(0, MAX_IDS).map((s) => s.session_id);
  const query = useQuery({
    queryKey: ['gv-schedule-student', q, ids],
    enabled: q.length >= MIN_CHARS && ids.length > 0,
    queryFn: () =>
      rpc<string[]>(supabase, 'teacher_sessions_by_student', { p_session_ids: ids, p_q: q }),
    placeholderData: keepPreviousData,
  });
  // Kết quả cũ chỉ dùng khi đúng chữ đang gõ (gõ tiếp thì chờ kết quả mới, không khớp nhầm).
  const matched = new Set(q === typed && q.length >= MIN_CHARS ? (query.data ?? []) : []);
  return (s) => {
    const base = scheduleSearchText(s);
    return matched.has(s.session_id) ? `${base} ${typed}` : base;
  };
}
