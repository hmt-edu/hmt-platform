// Hàm thuần của trung tâm thông báo (CHUNG-12): đường dẫn mở bản ghi, nhãn thời gian tương đối, lọc "chưa đọc".
export type NotificationRow = {
  id: string;
  kind: string;
  title: string;
  entity_type: string | null;
  entity_id: string | null;
  actor_id: string | null;
  read_at: string | null;
  created_at: string;
};

const PATHS: Record<string, (id: string) => string> = {
  LEAD: (id) => `/crm/lead/${id}`,
  OPPORTUNITY: (id) => `/crm/co-hoi/${id}`,
  PARENT: (id) => `/crm/phu-huynh/${id}`,
  STUDENT: (id) => `/crm/hoc-sinh/${id}`,
  STUDENT_TEST: (id) => `/crm/phieu-kiem-tra/${id}`,
  QUOTATION: (id) => `/crm/bao-gia/${id}`,
  SALES_ORDER: (id) => `/crm/don-hang/${id}`,
  RECEIPT: (id) => `/crm/phieu-thu/${id}`,
  USER_ACCOUNT: (id) => `/crm/quan-tri/nguoi-dung/${id}`,
};

// Thông báo không gắn entity_type: nơi mở suy từ loại thông báo (migration 801 chỉ ghi entity_id = id phiếu).
const KIND_PATHS: Record<string, (id: string) => string> = {
  PHIEU_DA_DUYET: (id) => `/crm/phieu-nghiep-vu/${id}`,
};

// Cổng Giáo viên (Ra soát GV19 14/12): thông báo về buổi và lớp mở màn của cổng /gv, không qua /crm.
const GV_PATHS: Record<string, (id: string) => string> = {
  CLASS_SESSION: (id) => `/gv/buoi/${id}`,
  CLASS: (id) => `/gv/lop/${id}`,
};

/** Nơi mở thông báo trong cổng Giáo viên; null khi thông báo không có màn trong cổng này (giao diện báo cho người dùng). */
export function teacherNotificationPath(
  n: Pick<NotificationRow, 'entity_type' | 'entity_id'>,
): string | null {
  if (!n.entity_id || !n.entity_type) return null;
  return GV_PATHS[n.entity_type]?.(n.entity_id) ?? null;
}

/** Nơi mở bản ghi của thông báo; null khi thông báo không gắn bản ghi hoặc loại bản ghi chưa có màn. */
export function notificationPath(
  n: Pick<NotificationRow, 'kind' | 'entity_type' | 'entity_id'>,
): string | null {
  if (!n.entity_id) return null;
  const path = n.entity_type ? PATHS[n.entity_type] : KIND_PATHS[n.kind];
  return path?.(n.entity_id) ?? null;
}

const MINUTE_MS = 60_000; // allow-number: số mili giây trong một phút
const HOUR_MIN = 60; // allow-number: số phút trong một giờ
const DAY_HOUR = 24; // allow-number: số giờ trong một ngày

/** "Vừa xong", "10 phút trước", "2 giờ trước", "3 ngày trước". */
export function timeAgo(iso: string, now: Date): string {
  const minutes = Math.max(0, Math.floor((now.getTime() - new Date(iso).getTime()) / MINUTE_MS));
  if (minutes < 1) return 'Vừa xong';
  if (minutes < HOUR_MIN) return `${minutes} phút trước`;
  const hours = Math.floor(minutes / HOUR_MIN);
  if (hours < DAY_HOUR) return `${hours} giờ trước`;
  return `${Math.floor(hours / DAY_HOUR)} ngày trước`;
}

const VN_ZONE = 'Asia/Ho_Chi_Minh';

/** Giờ cụ thể của thông báo (canvas S01): hôm nay «11:05», hôm qua «Hôm qua», cũ hơn «08/12». */
export function noticeTime(iso: string, now: Date): string {
  const at = new Date(iso);
  const day = (d: Date) => d.toLocaleDateString('en-CA', { timeZone: VN_ZONE });
  if (day(at) === day(now)) {
    return at.toLocaleTimeString('en-GB', {
      timeZone: VN_ZONE,
      hour: '2-digit',
      minute: '2-digit',
    });
  }
  if (day(at) === day(new Date(now.getTime() - DAY_HOUR * HOUR_MIN * MINUTE_MS))) return 'Hôm qua';
  const [, month, date] = day(at).split('-');
  return `${date ?? ''}/${month ?? ''}`;
}

/** Bỏ ký tự đặc biệt của mẫu tìm (%, _, dấu phẩy, ngoặc) để chữ người gõ không thành cú pháp lọc. */
export function searchPattern(raw: string): string | null {
  const text = raw.replace(/[%_\\,()]/g, ' ').trim();
  return text ? `%${text}%` : null;
}
