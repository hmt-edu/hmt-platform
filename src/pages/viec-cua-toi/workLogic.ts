// Hàm thuần của «Việc của tôi» (canvas 1bcc, VC01): ba nhóm, đường mở bản ghi, chữ hạn, tiêu đề thẻ. Có kiểm thử.
import { formatDate, formatDateTime, formatTime } from '../../lib/format';
import type { Urgency, WorkCard, WorkItem, WorkPage } from './workTypes';

export const URGENCY_GROUPS: {
  urgency: Urgency;
  count: keyof WorkPage['counts'];
  label: string;
  tone: 'danger' | 'warning' | 'neutral';
  empty: string;
}[] = [
  {
    urgency: 'NOW',
    count: 'now',
    label: 'Làm ngay',
    tone: 'danger',
    empty: 'Không có việc cần làm ngay.',
  },
  {
    urgency: 'TODAY',
    count: 'today',
    label: 'Hôm nay',
    tone: 'warning',
    empty: 'Không có việc hôm nay.',
  },
  {
    urgency: 'SOON',
    count: 'soon',
    label: 'Sắp tới',
    tone: 'neutral',
    empty: 'Không có việc sắp tới.',
  },
];

/** Cửa sổ một giây từ giờ hẹn (cắt tới mili giây) để tra đúng một lịch; null khi giờ không đọc được. */
export function appointmentWindow(dueAt: string): { from: string; to: string } | null {
  const at = new Date(dueAt).getTime();
  if (Number.isNaN(at)) return null;
  const SECOND = 1000; // allow-number: một giây tính bằng mili giây
  return { from: new Date(at).toISOString(), to: new Date(at + SECOND).toISOString() };
}

/** Soi UX TS dòng 47 (khung VC01: dòng lịch hẹn có «Hoàn thành»): mở hộp Hoàn thành ngay, không qua khung chi tiết. */
export function completeLink(
  item: Pick<WorkItem, 'entity_id'> & { due_at?: string | null },
): string {
  return `/crm/viec-cua-toi?lich=${item.entity_id}&gio=${encodeURIComponent(item.due_at ?? '')}&lam=hoan-thanh`;
}

/** Nút mở của một việc: màn nơi làm việc đó. Việc chờ duyệt đi qua màn «Việc chờ tôi duyệt» (màn chuyên). */
export function itemLink(
  item: Pick<WorkItem, 'signal' | 'entity_id'> & { due_at?: string | null },
  canTakeAttendance = false,
): { to: string; label: string } {
  switch (item.signal) {
    case 'APPOINTMENT':
      return {
        to: `/crm/viec-cua-toi?lich=${item.entity_id}&gio=${encodeURIComponent(item.due_at ?? '')}`,
        label: 'Mở lịch hẹn',
      };
    case 'TEST':
      return { to: `/crm/phieu-kiem-tra/${item.entity_id}`, label: 'Mở phiếu' };
    case 'APPROVAL':
      return { to: '/crm/viec-cho-duyet', label: 'Mở hồ sơ' };
    case 'SESSION_PENDING':
      return { to: `/crm/buoi-hoc/${item.entity_id}`, label: 'Mở buổi' };
    case 'SESSION_NO_ATTENDANCE':
      // Màn điểm danh vận hành cần quyền Điểm danh · Sửa; không có thì mở bản ghi buổi.
      return canTakeAttendance
        ? { to: `/crm/diem-danh/buoi/${item.entity_id}`, label: 'Mở điểm danh' }
        : { to: `/crm/buoi-hoc/${item.entity_id}`, label: 'Mở buổi' };
    case 'ABSENT_TODAY':
      return { to: '/crm/diem-danh', label: 'Mở điểm danh' };
    case 'RENEWAL':
      return { to: `/crm/tai-tuc/${item.entity_id}`, label: 'Mở hồ sơ' };
    case 'TICKET_OVERDUE':
      return { to: `/crm/ticket/${item.entity_id}`, label: 'Mở ticket' };
    case 'DEBT_OVERDUE':
      return { to: `/crm/don-hang/${item.entity_id}`, label: 'Mở đơn' };
    case 'TASK_EXECUTE':
      return { to: `/crm/phieu-nghiep-vu/${item.entity_id}`, label: 'Mở phiếu' };
    case 'HOLD_DUE':
      return { to: `/crm/ghi-danh/${item.entity_id}`, label: 'Mở ghi danh' };
  }
}

/** Việc đã quá hạn. Việc chờ duyệt, chờ thực hiện không tính (mốc của nó là lúc đến lượt, luôn ở quá khứ). */
export function isOverdue(item: Pick<WorkItem, 'signal' | 'due_at'>, now: Date): boolean {
  if (['APPROVAL', 'TASK_EXECUTE', 'ABSENT_TODAY', 'RENEWAL', 'HOLD_DUE'].includes(item.signal))
    return false;
  return item.due_at !== null && new Date(item.due_at).getTime() < now.getTime();
}

/** «Hẹn 24/11/2026 14:00», «Hạn …», «Gửi …»; trong hôm nay chỉ ghi giờ. Tái tục đã ghi ngày trong lý do nên bỏ. */
export function dueText(
  item: Pick<WorkItem, 'signal' | 'due_at'>,
  now: Date = new Date(),
): string | null {
  // Tái tục, bảo lưu đã ghi ngày trong lý do nên bỏ.
  if (item.due_at === null || item.signal === 'RENEWAL' || item.signal === 'HOLD_DUE') return null;
  // Công nợ chỉ có ngày đến hạn, không có giờ.
  if (item.signal === 'DEBT_OVERDUE') return `Hạn ${formatDate(item.due_at)}`;
  const text =
    formatDate(item.due_at) === formatDate(now)
      ? formatTime(item.due_at)
      : formatDateTime(item.due_at);
  const prefix =
    item.signal === 'APPROVAL'
      ? 'Gửi'
      : item.signal === 'TASK_EXECUTE'
        ? 'Duyệt'
        : item.signal === 'SESSION_PENDING' || item.signal === 'TICKET_OVERDUE'
          ? 'Hạn'
          : null;
  if (prefix) return `${prefix} ${text}`;
  return item.signal === 'APPOINTMENT' ? `Hẹn ${text}` : text;
}

/** Thẻ gom theo phụ huynh; lead chưa có phụ huynh hiện số điện thoại; việc đứng riêng (buổi, duyệt lớp) lấy tên loại việc. */
export function cardTitle(card: WorkCard): string {
  if (card.parent_name) return card.parent_name;
  if (card.phone) return card.phone;
  const signal = card.items[0]?.signal;
  if (signal === 'TICKET_OVERDUE') return 'Ticket';
  if (signal === 'TASK_EXECUTE') return 'Phiếu nghiệp vụ';
  return signal === 'APPROVAL' ? 'Việc chờ duyệt' : 'Buổi học';
}

export function cardTag(
  card: WorkCard,
  now: Date,
): { label: string; tone: 'danger' | 'warning' | 'neutral' } {
  if (card.items.some((i) => isOverdue(i, now))) return { label: 'Quá hạn', tone: 'danger' };
  const group = URGENCY_GROUPS.find((g) => g.urgency === card.urgency)!;
  return { label: group.label, tone: group.tone };
}

const URGENCY_RANK: Record<Urgency, number> = { NOW: 0, TODAY: 1, SOON: 2 };

/**
 * «Gấp nhất» ở Trang chủ: trải các thẻ thành từng việc rồi xếp theo độ gấp, hạn gần trước (việc không hạn đứng sau),
 * cùng thứ tự với máy chủ. Máy chủ xếp thẻ theo việc gấp nhất của thẻ nên `limit` thẻ đầu luôn chứa `limit` việc gấp nhất.
 */
export function urgentItems(
  cards: WorkCard[],
  limit: number,
): { card: WorkCard; item: WorkItem }[] {
  const due = (i: WorkItem) => (i.due_at === null ? Infinity : new Date(i.due_at).getTime());
  return cards
    .flatMap((card) => card.items.map((item) => ({ card, item })))
    .sort(
      (a, b) =>
        URGENCY_RANK[a.item.urgency] - URGENCY_RANK[b.item.urgency] ||
        (due(a.item) === due(b.item) ? 0 : due(a.item) < due(b.item) ? -1 : 1),
    )
    .slice(0, limit);
}
