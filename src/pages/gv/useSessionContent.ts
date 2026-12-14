// Gọi dữ liệu màn GV-06: chi tiết buổi (một lần gọi) và lưu nội dung buổi (một lần gọi, cả bộ dòng).
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';
import { refreshSession } from './sessionCache';
import type { BtvnLmsState } from './btvnLms';
import type { LmsList } from './lms';
import type { SessionOverview } from './sessionContent';

export function useSessionOverview(sessionId: string | undefined) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['gv-session-overview', sessionId],
    enabled: Boolean(sessionId),
    queryFn: () => rpc<SessionOverview>(supabase, 'session_overview', { p_session_id: sessionId }),
  });
}

/** Chú thích BTVN → bài Cổng học tập (app.session_btvn_lms_state); lỗi thì không hiện chú thích, màn vẫn dùng được. */
export function useBtvnLmsState(sessionId: string | undefined) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['gv-session-btvn-lms', sessionId],
    enabled: Boolean(sessionId),
    retry: false,
    queryFn: () =>
      rpc<{ state: BtvnLmsState }>(supabase, 'session_btvn_lms_state', { p_session_id: sessionId }),
  });
}

/** Mã bài LMS đang giao của một buổi (tìm trong danh sách bài của lớp); chỉ gọi khi buổi đã có bài. */
export function useSessionAssignmentId(
  classId: string | null | undefined,
  sessionId: string,
  enabled: boolean,
) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['gv-lms-list', classId],
    enabled: enabled && Boolean(classId),
    retry: false,
    queryFn: () =>
      rpc<LmsList>(supabase, 'lms_list_assignments', {
        p_class_id: classId,
        p_limit: 100, // allow-number: một trang tối đa theo quy ước hiệu năng
        p_offset: 0,
      }),
    select: (list) =>
      list.rows.find((r) => r.session_id === sessionId && r.status === 'DANG_GIAO')?.id ?? null,
  });
}

export function useSaveSessionContent(sessionId: string) {
  const supabase = useDb();
  const client = useQueryClient();
  return useMutation({
    mutationFn: (input: {
      lines: string[];
      homework: string;
      /** Giao hoặc Không giao; null = chưa chọn (không gửi, máy chủ giữ như cũ). */
      homeworkMode?: 'GIAO' | 'KHONG_GIAO' | null;
      version: number;
      /** Bỏ trống = giữ nguyên; chuỗi rỗng = xoá. */
      classComment?: string;
    }) =>
      rpc<number>(supabase, 'save_session_content', {
        p_session_id: sessionId,
        p_lines: input.lines,
        p_homework: input.homework.trim() === '' ? null : input.homework,
        p_expected_version: input.version,
        ...(input.homeworkMode ? { p_homework_mode: input.homeworkMode } : {}),
        ...(input.classComment === undefined ? {} : { p_class_comment: input.classComment }),
        // Mig 822: lưu nội dung (tự lưu) không chốt buổi; chốt khi bấm «Tiếp: Nhận xét» (useCompleteSession).
        p_complete: false,
      }),
    onSuccess: () => refreshSession(client, sessionId),
  });
}
