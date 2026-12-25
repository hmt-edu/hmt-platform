// Hàm thuần của trung tâm thông báo (CHUNG-12): đường dẫn mở bản ghi, nhãn thời gian tương đối, lọc "chưa đọc".
export type NotificationRow = {
  id: string;
  kind: string;
  title: string;
  entity_type: string | null;
  entity_id: string | null;
  /** Loại bản ghi cho giao diện khi entity_type trống (mig 1106: TICKET, PHIEU_NGHIEP_VU, YEU_CAU_BUOI…); cổng GV không đọc cột này. */
  ref_kind?: string | null;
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
  // Mig 1106: Chờ bạn duyệt lớp gửi entity_type CLASS.
  CLASS: (id) => `/crm/lop/${id}`,
  // Mig 1114 (Chat 17:29): phiếu Hoàn phí, Dừng học, Bảo lưu, Chuyển lớp mở hồ sơ ghi danh (entity_type ENROLLMENT).
  ENROLLMENT: (id) => `/crm/ghi-danh/${id}`,
};

// Mig 1106: thông báo không có entity_type (bản ghi không nằm trong danh sách loại ghi chú) ghi ref_kind để mở đúng màn.
// HOAN_PHI, DUNG_HOC, BAO_LUU, CHUYEN_LOP: không mở theo ref_kind (entity_id cũ là id phiếu); mig 1114 ghi entity_type ENROLLMENT.
const REF_PATHS: Record<string, (id: string) => string> = {
  TICKET: (id) => `/crm/ticket/${id}`,
  PHIEU_NGHIEP_VU: (id) => `/crm/phieu-nghiep-vu/${id}`,
  // Yêu cầu buổi chưa có màn một bản ghi: mở danh sách, như «Việc chờ tôi duyệt».
  YEU_CAU_BUOI: () => '/crm/yeu-cau-buoi',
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
  n: Pick<NotificationRow, 'kind' | 'entity_type' | 'entity_id' | 'ref_kind'>,
): string | null {
  if (!n.entity_id) return null;
  const path = n.entity_type
    ? PATHS[n.entity_type]
    : ((n.ref_kind ? REF_PATHS[n.ref_kind] : undefined) ?? KIND_PATHS[n.kind]);
  return path?.(n.entity_id) ?? null;
}

/**
 * Phân hệ phải có quyền Xem thì mới mở bản ghi của thông báo (mig 1114, Chat 17:56): thông báo phiếu theo ghi danh gắn hồ sơ ghi danh;
 * người không có Ghi danh · Xem thì chuông không mở đường dẫn (chỉ đánh dấu đã đọc), như notification_poll ẩn bản ghi.
 */
const VIEW_MODULE: Record<string, string> = { ENROLLMENT: 'ENROLLMENT' };

/** notificationPath, trừ khi bản ghi thuộc phân hệ người dùng không có quyền Xem thì null. */
export function notificationPathFor(
  n: Pick<NotificationRow, 'kind' | 'entity_type' | 'entity_id' | 'ref_kind'>,
  canView: (module: string) => boolean,
): string | null {
  const module = n.entity_type ? VIEW_MODULE[n.entity_type] : undefined;
  if (module && !canView(module)) return null;
  return notificationPath(n);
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

/** Biểu tượng và màu tròn theo LOẠI thông báo cổng Giáo viên (artifact GV19): nhắc hạn đồng hồ cam, yêu cầu hỗ trợ tai nghe xanh, đã xử lý dấu ✓ xanh lá. Loại lạ thì chuông trung tính. */
export function noticeLook(kind: string): {
  icon: 'clock' | 'headset' | 'check' | 'calendar' | 'user' | 'bell';
  tone: string;
} {
  if (kind.startsWith('NHAC_') || kind.includes('QUA_HAN') || kind.includes('OVERDUE')) {
    return { icon: 'clock', tone: 'bg-brand-50 text-brand-700' };
  }
  if (kind.startsWith('TICKET') || kind.startsWith('HO_TRO')) {
    return { icon: 'headset', tone: 'bg-info-subtle text-info' };
  }
  if (kind.includes('DA_DUYET') || kind.includes('DA_XU_LY') || kind.includes('DA_DONG')) {
    return { icon: 'check', tone: 'bg-success-subtle text-success' };
  }
  if (kind.startsWith('SESSION') || kind.startsWith('BUOI')) {
    return { icon: 'calendar', tone: 'bg-info-subtle text-info' };
  }
  if (kind === 'MENTION') return { icon: 'user', tone: 'bg-surface-subtle text-fg-label' };
  return { icon: 'bell', tone: 'bg-surface-subtle text-fg-label' };
}

/**
 * Biểu tượng dòng thông báo ở chuông CRM (khung bang_tha, Q-197): cơ hội mới hình bia, được giao hình người, ticket hình vé,
 * lịch hẹn hình lịch, chờ duyệt và kết quả duyệt hình ví, nhắc tên hình tin nhắn, sắp quá hạn hình cảnh báo. Loại khác: chuông.
 */
export function crmNoticeIcon(
  kind: string,
): 'target' | 'user' | 'ticket' | 'calendar' | 'payment' | 'chat' | 'warning' | 'bell' {
  if (kind === 'CO_HOI_MOI') return 'target';
  if (kind.startsWith('GIAO_')) return 'user';
  if (kind.includes('QUA_HAN')) return 'warning';
  if (kind.startsWith('TICKET') || kind.startsWith('PH_')) return 'ticket';
  if (kind.startsWith('LICH_HEN')) return 'calendar';
  if (kind.includes('DUYET')) return 'payment';
  if (kind === 'MENTION') return 'chat';
  return 'bell';
}
