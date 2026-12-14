// Đọc thang điểm BTVN từ Cài đặt (một lần, dùng chung mọi màn chấm). Chưa tải xong hoặc không đọc được thì trả null:
// màn khoá ô điểm (không đoán thang); máy chủ vẫn kiểm điểm đúng thang và bước (app.assert_homework_entry).
import { useQuery } from '@tanstack/react-query';
import { readNumberSetting } from '../../lib/auth/api';
import { useDb } from '../../lib/db';
import { HOMEWORK_MAX_KEY, HOMEWORK_STEP_KEY, type HomeworkScale } from './homeworkScale';

export function useHomeworkScale(): HomeworkScale | null {
  const supabase = useDb();
  const query = useQuery({
    queryKey: ['setting-homework-scale'],
    staleTime: Infinity,
    retry: false,
    queryFn: async (): Promise<HomeworkScale | null> => {
      const [max, step] = await Promise.all([
        readNumberSetting(supabase, HOMEWORK_MAX_KEY),
        readNumberSetting(supabase, HOMEWORK_STEP_KEY),
      ]);
      return max !== null && step !== null ? { max, step } : null;
    },
  });
  return query.data ?? null;
}
