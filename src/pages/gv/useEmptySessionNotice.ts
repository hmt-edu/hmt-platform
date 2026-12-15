// Buổi đã chốt mà không còn em nào trong danh sách (xem EmptySessionNotice.tsx). Cùng khoá bộ đệm màn Điểm danh.
import { useQuery } from '@tanstack/react-query';
import { useDb } from '../../lib/db';
import { emptySheetNotice, type EmptySheetNotice } from './attendanceLogic';
import { attendanceSheetQuery } from './sessionSheets';

/**
 * Câu báo khi buổi đã chốt không còn em nào trong danh sách; `null` khi buổi có em, chưa chốt, đang tải hoặc lỗi (màn giữ cách hiện cũ).
 * `enabled`: chỉ hỏi máy chủ khi màn đang thấy 0 em (màn S07–S09 chỉ đếm em có mặt, nên phải hỏi danh sách điểm danh để phân biệt
 * «cả lớp vắng» với «không có em nào»).
 */
export function useEmptySessionNotice(
  sessionId: string,
  enabled: boolean,
): EmptySheetNotice | null {
  const supabase = useDb();
  const sheet = useQuery({ ...attendanceSheetQuery(supabase, sessionId), enabled }).data;
  if (!enabled || !sheet?.listed || sheet.students.length > 0) return null;
  return emptySheetNotice(sheet.excluded);
}
