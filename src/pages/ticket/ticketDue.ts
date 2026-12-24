// Ô «Hạn phản hồi» ở bản ghi ticket (Soi UX CSKH dòng 7, Chat 22:07 23/12): quá hạn thì báo đỏ «Quá hạn», không lặp chữ của nhãn.
// Chỉ để hiển thị: so với giờ máy như báo cáo ticket (response_overdue_open: chưa phản hồi, chưa huỷ, đã qua hạn).
export type ResponseDue =
  | { kind: 'done'; at: string }
  | { kind: 'overdue'; at: string }
  | { kind: 'due'; at: string }
  /** Ticket đã huỷ, đã đóng: chỉ ghi hạn, không đếm «còn, quá» (moi-codea-1704). */
  | { kind: 'stopped'; at: string }
  | { kind: 'none' };

/** Ticket đã huỷ hoặc đã đóng thì thôi đếm hạn (moi-codea-1704, Chat 17:07 24/12). */
export function dueStopped(statusCode: string): boolean {
  return statusCode === 'DA_HUY' || statusCode === 'DA_DONG';
}

export function responseDue(
  t: { first_response_at: string | null; response_due_at: string | null; status_code: string },
  now: Date,
): ResponseDue {
  if (t.first_response_at) return { kind: 'done', at: t.first_response_at };
  if (!t.response_due_at) return { kind: 'none' };
  // Ticket đã huỷ, đã đóng không còn chờ phản hồi: chỉ ghi hạn, không báo quá hạn, không đếm giờ.
  if (dueStopped(t.status_code)) return { kind: 'stopped', at: t.response_due_at };
  if (now.getTime() > new Date(t.response_due_at).getTime())
    return { kind: 'overdue', at: t.response_due_at };
  return { kind: 'due', at: t.response_due_at };
}

const MINUTE_MS = 60_000; // allow-number: đổi đơn vị thời gian để hiển thị, không phải ngưỡng nghiệp vụ
const MINUTES_PER_HOUR = 60; // allow-number: đổi đơn vị thời gian để hiển thị, không phải ngưỡng nghiệp vụ
const HOURS_PER_DAY = 24; // allow-number: đổi đơn vị thời gian để hiển thị, không phải ngưỡng nghiệp vụ
// Từ 2 ngày trở lên thì đếm ngày cho gọn («còn 3 ngày»), dưới đó đếm giờ để người xử lý thấy gấp.
const DAYS_FROM_HOURS = 2 * HOURS_PER_DAY; // allow-number: cách viết cho dễ đọc, không phải ngưỡng nghiệp vụ

/** Độ dài từ bây giờ tới hạn (hoặc từ hạn tới bây giờ): «15 giờ», «40 phút», «3 ngày». */
export function dueSpan(at: string, now: Date): string {
  const minutes = Math.floor(Math.abs(new Date(at).getTime() - now.getTime()) / MINUTE_MS);
  const hours = Math.floor(minutes / MINUTES_PER_HOUR);
  if (hours >= DAYS_FROM_HOURS) return `${Math.floor(hours / HOURS_PER_DAY)} ngày`;
  return hours >= 1 ? `${hours} giờ` : `${Math.max(1, minutes)} phút`;
}

/**
 * Khoảng cách tới hạn để đọc nhanh (Soi UX CSKH dòng 46): «còn 15 giờ», «quá 3 giờ».
 * Chỉ để hiển thị: trạng thái quá hạn vẫn lấy từ máy chủ (sla_state).
 */
export function dueDistance(at: string, now: Date): string {
  return `${new Date(at).getTime() >= now.getTime() ? 'còn' : 'quá'} ${dueSpan(at, now)}`;
}
