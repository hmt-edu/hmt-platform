// Trang chủ cổng Giáo viên (canvas «Cổng Giáo viên» S01, 10/12): hàm thuần. Máy chủ quyết buổi nào là của tôi (R-GV-08).
import type { MyClass } from './classesLogic';
import { endsAt, startsAt, type MySession } from './todayLogic';

export type TodayStatus =
  'xong' | 'da_du' | 'con_thieu' | 'khong_em' | 'dang' | 'sap' | 'chua' | 'khac';

export const TODAY_STATUS_TEXT: Record<Exclude<TodayStatus, 'khac'>, string> = {
  xong: 'Hoàn thành',
  da_du: 'Đã đủ',
  con_thieu: 'Còn thiếu',
  khong_em: 'Không có em học',
  dang: 'Đang diễn ra',
  sap: 'Sắp diễn ra',
  chua: 'Chưa bắt đầu',
};

/** Buổi được tô nổi: buổi đang diễn ra, không có thì buổi chưa bắt đầu gần nhất. */
export function focusSessionId(rows: MySession[], now: Date): string | null {
  const open = rows
    .filter((s) => s.status_code === 'DA_CHOT' && endsAt(s).getTime() > now.getTime())
    .sort((a, b) => startsAt(a).getTime() - startsAt(b).getTime());
  return open[0]?.session_id ?? null;
}

export function todayStatus(s: MySession, now: Date, focusId: string | null): TodayStatus {
  if (s.status_code === 'DONE') return 'xong';
  if (s.status_code !== 'DA_CHOT') return 'khac';
  // Mig 1032: buổi đã chốt mà 0 em (vd em duy nhất đang Bảo lưu) không còn việc của giáo viên (máy chủ: fields.work = KHONG_CO_EM).
  if (s.fields?.work?.code === 'KHONG_CO_EM') return 'khong_em';
  if (endsAt(s).getTime() <= now.getTime()) {
    // V2 (Ra soát 13/12): buổi đã làm đủ việc, chờ hệ thống tự Hoàn thành, không ghi «Còn thiếu» (máy chủ: fields.work = DA_DU).
    return s.fields?.work?.code === 'DA_DU' ? 'da_du' : 'con_thieu';
  }
  if (startsAt(s).getTime() <= now.getTime()) return 'dang';
  return s.session_id === focusId ? 'sap' : 'chua';
}

/**
 * Bấm một lớp (anh Trường thử và chốt trên artifact 10/12): buổi đang diễn ra mà chưa nhận xét xong mở Buổi dạy; buổi
 * Đã chốt khác, buổi đã Hoàn thành mở thẳng Điểm danh. Buổi Nháp, Huỷ không điểm danh được nên mở Buổi dạy.
 */
export function sessionTarget(
  s: Pick<MySession, 'session_id' | 'status_code' | 'session_date' | 'start_time' | 'end_time'> & {
    progress?: MySession['progress'] | undefined;
  },
  now: Date,
): string {
  const base = `/gv/buoi/${s.session_id}`;
  if (s.status_code !== 'DA_CHOT' && s.status_code !== 'DONE') return base;
  const ongoing =
    s.status_code === 'DA_CHOT' &&
    startsAt(s).getTime() <= now.getTime() &&
    now.getTime() < endsAt(s).getTime();
  const done = s.progress?.review_done;
  const total = s.progress?.review_total;
  const reviewed = done !== undefined && total !== undefined && total > 0 && done >= total;
  return ongoing && !reviewed ? base : `${base}/diem-danh`;
}

/** Lớp còn dạy (bỏ lớp đã kết thúc) và tổng học sinh của các lớp đó. */
export function teachingTotals(classes: MyClass[]): { classes: number; students: number } {
  const open = classes.filter((c) => c.state !== 'DA_KET_THUC');
  return { classes: open.length, students: open.reduce((n, c) => n + c.student_count, 0) };
}

/**
 * Chuyên cần chung của các lớp còn dạy, cùng nguồn với màn Lớp của tôi (tổng có mặt / tổng buổi điểm danh, làm tròn); chưa có buổi nào
 * điểm danh thì null. Dùng khi báo cáo tháng chưa có buổi Hoàn thành (Ra soát V5: hai màn không để hai số khác nhau).
 */
export function classesAttendanceRate(classes: MyClass[]): number | null {
  const open = classes.filter((c) => c.state !== 'DA_KET_THUC');
  const total = open.reduce((n, c) => n + c.attendance.total, 0);
  const present = open.reduce((n, c) => n + c.attendance.present, 0);
  return total > 0 ? Math.round((present / total) * 100) : null; // allow-number: đổi tỷ lệ sang phần trăm để hiển thị
}

/** Số bài BTVN còn phải chấm ở các buổi đã bắt đầu (máy chủ đánh dấu CAN_CHAM). */
export function homeworkToGrade(sessions: MySession[], now: Date): number {
  return sessions.reduce((sum, s) => {
    const p = s.progress;
    if (s.status_code !== 'DA_CHOT' || p?.homework_state !== 'CAN_CHAM') return sum;
    if (startsAt(s).getTime() > now.getTime()) return sum;
    return sum + Math.max(0, (p.homework_total ?? 0) - (p.homework_done ?? 0));
  }, 0);
}
