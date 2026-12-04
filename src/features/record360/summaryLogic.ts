// Dựng thẻ tóm tắt và cờ cảnh báo đầu hồ sơ phụ huynh, học sinh (canvas a8d7: KH02_360, KH05_360) từ app.get_parent_summary,
// app.get_student_summary. Số, ngưỡng và quyền xem tiền do máy chủ quyết; ở đây chỉ đổi thành chữ.
import { formatDate, formatMoney, formatNumber } from '../../lib/format';

type LastContact = { at: string; channel: string | null; days: number } | null;
type Tickets = { open: number; overdue: number } | null;

type CommonSummary = {
  branch_id: string;
  upsale_id: string | null;
  tickets: Tickets;
  last_contact: LastContact;
  contact_visible: boolean;
  missing_review: number;
  days_since_created: number;
  stale_days: number;
};

export type ParentSummary = CommonSummary & {
  children_total: number;
  studying_names: string[];
  expiring_names: string[];
  money: {
    paid_total: number | null;
    debt: number | null;
    balance: number | null;
    overdue_days: number | null;
  };
};

export type StudentSummary = CommonSummary & {
  class: { id: string; code: string; subject_name: string } | null;
  next_session: { session_date: string; start_time: string; branch_code: string } | null;
  hours_left: number | null;
  expiring: boolean;
  attendance: { rate: number | null; window_days: number; absent_streak: number };
  last_score: { score: number; max_score: number | null; session_date: string } | null;
  care_staff: { name: string; branch_code: string } | null;
  absence_limit: number;
  /** Số ngày nợ quá hạn của đơn có em này; null khi không nợ hoặc không được xem. */
  overdue_days: number | null;
  /** R-CRM-44: máy chủ tính; null khi em không Đang học hoặc người xem không đủ phạm vi. */
  engagement: Engagement | null;
};

export type Engagement = {
  level: 'KHOE' | 'CAN_CHU_Y' | 'NGUY_CO';
  score: number;
  reasons: string[];
};

const LEVEL: Record<Engagement['level'], { name: string; tone: 'success' | 'warning' | 'danger' }> =
  {
    KHOE: { name: 'Khoẻ', tone: 'success' },
    CAN_CHU_Y: { name: 'Cần chú ý', tone: 'warning' },
    NGUY_CO: { name: 'Nguy cơ', tone: 'danger' },
  };
const REASON: Record<string, { label: string; target: FlagTarget }> = {
  VANG_LIEN_TIEP: { label: 'vắng liên tiếp', target: 'attendance' },
  NO_QUA_HAN: { label: 'nợ quá hạn', target: 'finance' },
  SAP_HET_GIO: { label: 'sắp hết giờ', target: 'upsale' },
  TICKET_QUA_HAN: { label: 'ticket quá hạn', target: 'tickets' },
  LAU_CHUA_LIEN_HE: { label: 'lâu chưa liên hệ', target: 'contacts' },
  THIEU_NHAN_XET: { label: 'thiếu nhận xét', target: 'review' },
};

/** Nhãn «Mức gắn bó»: màu luôn đi kèm lý do, bấm lý do mở đúng chỗ (R-CRM-44). */
export function engagementTag(e: Engagement) {
  const level = LEVEL[e.level];
  const reasons = e.reasons.flatMap((code) => REASON[code] ?? []);
  return {
    tone: level.tone,
    label: `Mức gắn bó: ${level.name}`,
    reasons,
  };
}

export type SummaryCard = {
  key: string;
  label: string;
  value: string;
  note?: string | undefined;
  danger?: boolean | undefined;
};

export type FlagTarget = 'finance' | 'tickets' | 'upsale' | 'contacts' | 'review' | 'attendance';
export type SummaryFlag = { target: FlagTarget; label: string };

const NONE = '—';
const HIDDEN = 'Ẩn';

const money = (value: number | null) => (value === null ? HIDDEN : formatMoney(value));
const overdue = (days: number | null) => (days === null ? undefined : `Quá hạn ${days} ngày`);

function ticketCard(tickets: Tickets): SummaryCard[] {
  if (!tickets) return [];
  return [
    {
      key: 'tickets',
      label: 'Ticket mở',
      value: String(tickets.open),
      ...(tickets.overdue > 0 ? { note: `${tickets.overdue} quá hạn`, danger: true } : {}),
    },
  ];
}

function contactCard(summary: CommonSummary): SummaryCard[] {
  if (!summary.contact_visible) return [];
  const last = summary.last_contact;
  const ago = last && (last.days === 0 ? 'hôm nay' : `${last.days} ngày trước`);
  return [
    {
      key: 'contact',
      label: 'Lần liên hệ cuối',
      value: last ? formatDate(last.at) : 'Chưa liên hệ',
      note: last ? [last.channel, ago].filter(Boolean).join(' · ') : undefined,
    },
  ];
}

/** Cách hiện một cờ theo khung a8d7: màu và tên nơi bấm vào sẽ mở. Học sinh không có tab Tài chính (nợ ở hồ sơ phụ huynh), «Thiếu nhận xét» mở Điểm danh. */
export function flagView(
  entityType: 'PARENT' | 'STUDENT',
  target: FlagTarget,
): { tone: 'danger' | 'warning'; place: string } {
  const student = entityType === 'STUDENT';
  const place: Record<FlagTarget, string> = {
    finance: student ? 'Hồ sơ phụ huynh' : 'Tài chính',
    tickets: student ? 'Đề nghị & khiếu nại' : 'Ticket',
    upsale: 'Tái tục',
    contacts: 'Dòng thời gian',
    review: student ? 'Điểm danh' : 'Các con',
    attendance: 'Điểm danh',
  };
  const urgent = target === 'finance' || target === 'tickets' || target === 'attendance';
  return { tone: urgent ? 'danger' : 'warning', place: place[target] };
}

export function parentCards(s: ParentSummary): SummaryCard[] {
  const m = s.money;
  return [
    {
      key: 'children',
      label: 'Con đang học',
      value: `${s.studying_names.length} / ${s.children_total}`,
      note: s.studying_names.join(', ') || undefined,
    },
    { key: 'paid', label: 'Tổng đã đóng', value: money(m.paid_total) },
    {
      key: 'debt',
      label: 'Còn nợ',
      value: money(m.debt),
      ...(m.debt !== null && m.overdue_days !== null
        ? { note: overdue(m.overdue_days), danger: true }
        : {}),
    },
    { key: 'balance', label: 'Số dư', value: money(m.balance) },
    ...ticketCard(s.tickets),
    ...contactCard(s),
  ];
}

/** Có ô tiền bị ẩn thì màn hiện câu giải thích (khung KH02_360_an_tien). */
export const hasHiddenMoney = (s: ParentSummary): boolean =>
  s.money.paid_total === null || s.money.debt === null || s.money.balance === null;

const WEEKDAYS = ['Chủ nhật', 'Thứ Hai', 'Thứ Ba', 'Thứ Tư', 'Thứ Năm', 'Thứ Sáu', 'Thứ Bảy'];

export function studentCards(s: StudentSummary): SummaryCard[] {
  const next = s.next_session;
  const day = next ? new Date(`${next.session_date}T00:00:00Z`).getUTCDay() : 0;
  return [
    {
      key: 'class',
      label: 'Lớp đang học',
      value: s.class?.subject_name ?? NONE,
      note: s.class?.code,
    },
    {
      key: 'next',
      label: 'Buổi kế tiếp',
      value: next ? `${WEEKDAYS[day] ?? ''} ${formatDate(next.session_date).slice(0, 5)}` : NONE,
      note: next ? `${next.start_time.slice(0, 5)} · ${next.branch_code}` : undefined,
    },
    {
      key: 'hours',
      label: 'Giờ còn lại',
      value: s.hours_left === null ? NONE : `${formatNumber(s.hours_left)} giờ`,
      ...(s.expiring ? { note: 'Sắp hết giờ', danger: true } : {}),
    },
    {
      key: 'attendance',
      label: 'Chuyên cần',
      value: s.attendance.rate === null ? NONE : `${s.attendance.rate}%`,
      note: `${s.attendance.window_days} ngày gần nhất`,
    },
    {
      key: 'score',
      label: 'Điểm gần nhất',
      value: s.last_score ? formatNumber(s.last_score.score) : NONE,
      note: s.last_score ? formatDate(s.last_score.session_date) : undefined,
    },
    ...(s.care_staff
      ? [
          {
            key: 'care',
            label: 'CSKH phụ trách',
            value: s.care_staff.name,
            note: s.care_staff.branch_code,
          },
        ]
      : []),
    ...contactCard(s),
  ];
}

function staleFlag(s: CommonSummary): SummaryFlag[] {
  if (!s.contact_visible) return [];
  // Chưa liên hệ lần nào thì đếm từ ngày tạo hồ sơ.
  const days = s.last_contact?.days ?? s.days_since_created;
  return days >= s.stale_days
    ? [{ target: 'contacts', label: `Lâu chưa liên hệ · ${days} ngày` }]
    : [];
}

const ticketFlag = (t: Tickets): SummaryFlag[] =>
  t && t.overdue > 0 ? [{ target: 'tickets', label: 'Ticket quá hạn' }] : [];

const reviewFlag = (count: number): SummaryFlag[] =>
  count > 0 ? [{ target: 'review', label: `Thiếu nhận xét · ${count} buổi` }] : [];

export function parentFlags(s: ParentSummary): SummaryFlag[] {
  const days = s.money.overdue_days;
  return [
    ...(days === null ? [] : [{ target: 'finance' as const, label: `Nợ quá hạn ${days} ngày` }]),
    ...ticketFlag(s.tickets),
    ...(s.expiring_names.length > 0
      ? [{ target: 'upsale' as const, label: `Sắp hết giờ · ${s.expiring_names.join(', ')}` }]
      : []),
    ...staleFlag(s),
    ...reviewFlag(s.missing_review),
  ];
}

export function studentFlags(s: StudentSummary): SummaryFlag[] {
  const streak = s.attendance.absent_streak;
  return [
    ...(streak >= s.absence_limit
      ? [{ target: 'attendance' as const, label: `Vắng liên tiếp · ${streak} buổi` }]
      : []),
    ...(s.overdue_days === null
      ? []
      : [{ target: 'finance' as const, label: `Nợ quá hạn ${s.overdue_days} ngày` }]),
    ...ticketFlag(s.tickets),
    ...(s.expiring
      ? [
          {
            target: 'upsale' as const,
            label:
              s.hours_left === null
                ? 'Sắp hết giờ'
                : `Sắp hết giờ · ${formatNumber(s.hours_left)} giờ`,
          },
        ]
      : []),
    ...staleFlag(s),
    ...reviewFlag(s.missing_review),
  ];
}
