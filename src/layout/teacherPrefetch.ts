// D-30-16: nạp sẵn mã các màn cổng Giáo viên khi trình duyệt rảnh. Đo 30/11 (TS-30-22): lần đầu mở một màn chậm chủ yếu do
// tải tệp JS (tệp mới đưa lên chưa có trong đệm máy chủ gần người dùng, có tệp 5 KB mất 3,66 giây); nạp trước thì bấm menu
// không phải chờ nữa. Chỉ tải mã, không gọi dữ liệu. Chỉ chạy trong khung cổng Giáo viên nên không đụng trang đầu cổng khác.
import { useEffect } from 'react';

/** Mọi màn dưới /gv trong app/routes.tsx (bài kiểm teacherPrefetch.test.ts đối chiếu, thêm màn mới thì thêm ở đây). */
export const TEACHER_SCREENS: (() => Promise<unknown>)[] = [
  () => import('../pages/gv/TeacherTodayPage'),
  () => import('../pages/gv/TeacherLichPage'),
  () => import('../pages/gv/SessionOverviewPage'),
  () => import('../pages/gv/TeacherAttendancePage'),
  () => import('../pages/gv/SessionContentPage'),
  () => import('../pages/gv/ReviewGradingPage'),
  () => import('../pages/gv/HomeworkGradingPage'),
  () => import('../pages/gv/ExamGradingPage'),
  () => import('../pages/gv/TestGradingPage'),
  () => import('../pages/gv/TeacherClassesPage'),
  () => import('../pages/gv/TeacherClassPage'),
  () => import('../pages/gv/TeacherStudentPage'),
  () => import('../pages/gv/TeacherTicketsPage'),
  () => import('../pages/gv/TeacherTicketDetailPage'),
  () => import('../pages/gv/TeacherTicketCreatePage'),
  () => import('../pages/gv/TeacherReportPage'),
  () => import('../pages/gv/LmsAssignmentsPage'),
  () => import('../pages/gv/LmsAssignmentFormPage'),
  () => import('../pages/gv/LmsGradingListPage'),
  () => import('../pages/gv/LmsGradingPage'),
];

// Chờ màn đầu gọi dữ liệu xong rồi mới nạp; nạp từng nhóm nhỏ để cú bấm của người dùng không phải xếp hàng sau.
const START_DELAY_MS = 3_000; // allow-number: thời gian chờ kỹ thuật, không phải số nghiệp vụ
const BATCH = 4; // allow-number: số màn nạp cùng lúc

type NetworkInfo = { saveData?: boolean; effectiveType?: string };

/** Không nạp trước khi mất mạng, khi người dùng bật tiết kiệm dữ liệu hoặc mạng rất chậm. */
export function shouldPrefetch(
  online: boolean,
  connection: NetworkInfo | undefined = undefined,
): boolean {
  if (!online || connection?.saveData) return false;
  return !connection?.effectiveType?.endsWith('2g');
}

/** Nạp lần lượt từng nhóm. Lỗi thì bỏ qua: mở màn đó vẫn tải lại như thường (lazyScreen lo bản cũ). */
export async function prefetchScreens(
  screens: (() => Promise<unknown>)[],
  cancelled: () => boolean = () => false,
): Promise<void> {
  for (let i = 0; i < screens.length && !cancelled(); i += BATCH) {
    const results = await Promise.allSettled(screens.slice(i, i + BATCH).map((load) => load()));
    // Cả nhóm lỗi thường là mất mạng hoặc vừa có bản mới: thôi, không thử tiếp.
    if (results.every((r) => r.status === 'rejected')) return;
  }
}

let started = false;

export function useTeacherPrefetch(): void {
  useEffect(() => {
    if (started) return;
    let cancelled = false;
    let idle: number | undefined;
    const run = () => {
      const connection = (navigator as Navigator & { connection?: NetworkInfo }).connection;
      if (!shouldPrefetch(navigator.onLine, connection)) return;
      started = true;
      void prefetchScreens(TEACHER_SCREENS, () => cancelled);
    };
    const timer = window.setTimeout(() => {
      // Safari chưa có requestIdleCallback.
      if (typeof window.requestIdleCallback === 'function') idle = window.requestIdleCallback(run);
      else run();
    }, START_DELAY_MS);
    return () => {
      cancelled = true;
      window.clearTimeout(timer);
      if (idle !== undefined) window.cancelIdleCallback(idle);
    };
  }, []);
}
