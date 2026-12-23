// Làm mới dữ liệu sau khi lưu bất kỳ phần nào của một buổi. Máy chủ có thể chuyển buổi sang Done ngay trong lần lưu đó
// (E-30-30): mọi nơi giữ trạng thái buổi phải tải lại để màn khoá liền, không đợi người dùng tải lại trang.
import type { QueryClient } from '@tanstack/react-query';
import { sessionExportKey } from './classReport';

const SESSION_KEYS = [
  'gv-session-overview',
  'gv-session-btvn-lms',
  'gv-review-sheet',
  'gv-attendance',
  'gv-homework-sheet',
  'gv-exam-sheet',
];
/** Danh sách có trạng thái, nhãn của nhiều buổi: lần mở sau phải tải lại. */
const LIST_KEYS = [
  'gv-home',
  'gv-schedule',
  'gv-schedule-list',
  'gv-schedule-debt',
  'gv-week-summary',
];

export async function refreshSession(client: QueryClient, sessionId: string): Promise<void> {
  for (const key of LIST_KEYS) void client.invalidateQueries({ queryKey: [key] });
  await Promise.all([
    ...SESSION_KEYS.map((key) => client.invalidateQueries({ queryKey: [key, sessionId] })),
    client.invalidateQueries({ queryKey: sessionExportKey(sessionId) }),
  ]);
}
