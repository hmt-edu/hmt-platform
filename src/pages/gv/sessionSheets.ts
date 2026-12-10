// Màn Buổi dạy: bảng điểm danh và màn chấm nhận xét chỉ cần mã buổi, nên tải SONG SONG với phần đầu buổi thay vì đợi nó
// (E-30-16). Cả hai hàm chỉ đọc; máy chủ vẫn kiểm quyền. Màn con dùng lại đúng khoá bộ đệm này.
import { queryOptions } from '@tanstack/react-query';
import { rpc, type useDb } from '../../lib/db';
import type { AttendanceSheet } from './attendanceLogic';
import type { ReviewSheet } from './review';

type Db = ReturnType<typeof useDb>;

export const attendanceSheetQuery = (supabase: Db, sessionId: string) =>
  queryOptions({
    queryKey: ['gv-attendance', sessionId],
    queryFn: () =>
      rpc<AttendanceSheet>(supabase, 'teacher_attendance_sheet', { p_session_id: sessionId }),
    retry: false,
  });

export const reviewSheetQuery = (supabase: Db, sessionId: string | undefined) =>
  queryOptions({
    queryKey: ['gv-review-sheet', sessionId],
    queryFn: () => rpc<ReviewSheet>(supabase, 'review_grading_sheet', { p_session_id: sessionId }),
  });
