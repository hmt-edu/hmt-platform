// GV-14 Ticket từ cổng giáo viên: logic thuần của form và danh sách (R-CS-10: giáo viên chỉ tạo và theo dõi; AS-05: ticket giáo viên).
export type TicketCategory = {
  code: string;
  name: string;
  group_code: string;
  group_name: string;
  nature_code: 'HO_TRO' | 'PHAN_ANH' | null;
  requires_student: boolean;
  requires_class: boolean;
  /** Migration 755: mức độ gắn sẵn theo nhóm con; nhóm con Sửa sau Done (bắt buộc buổi và học sinh). */
  default_priority?: string | null;
  edit_target?: 'NHAN_XET' | 'DIEM_DANH' | null;
};

export type TicketClass = {
  id: string;
  code: string;
  subject_name: string | null;
  students: { id: string; name: string }[];
};

export type TicketOptions = { categories: TicketCategory[]; classes: TicketClass[] };

export type TicketRow = {
  id: string;
  code: string;
  title: string;
  ticket_type: 'DN' | 'KN' | 'GV';
  category_name: string | null;
  status_code: string;
  class_code: string | null;
  student_name: string | null;
  created_at: string;
  group_name: string | null;
  priority_code: string;
  resolve_due_at: string | null;
  sla_state: 'QUA_HAN' | 'SAP_QUA_HAN' | 'CHO_DONG' | 'KHONG';
  assignee_name: string | null;
  /** Migration 750: tính chất theo nhóm con; buổi của yêu cầu Sửa sau Done; người gọi mở được chi tiết (R-GV-25). */
  nature_code?: 'HO_TRO' | 'PHAN_ANH' | null;
  session?: { session_id: string; session_no: number | null; session_date: string } | null;
  can_open?: boolean;
};

export type TicketPage = {
  total: number;
  rows: TicketRow[];
  status_counts?: Record<string, number>;
};

/** Chip lọc của khung GV2-06 (máy chủ lọc theo nhóm trạng thái, migration 750). */
export const TICKET_FILTERS = [
  {
    code: 'DANG_MO',
    label: 'Đang mở',
    statuses: ['MOI', 'DA_GIAO', 'DANG_XU_LY', 'CHO_THONG_TIN'],
  },
  { code: 'CHO_THONG_TIN', label: 'Chờ thông tin', statuses: ['CHO_THONG_TIN'] },
  { code: 'CHO_XAC_NHAN', label: 'Đã xử lý, chờ xác nhận', statuses: ['DA_XU_LY'] },
] as const;
export type TicketFilter = (typeof TICKET_FILTERS)[number]['code'];

/** Bảy cột Kanban theo thứ tự luồng (khung GV2-06_kanban_ticket). */
export const KANBAN_STATUSES = [
  'MOI',
  'DA_GIAO',
  'DANG_XU_LY',
  'CHO_THONG_TIN',
  'DA_XU_LY',
  'DA_DONG',
  'DA_HUY',
] as const;

/** Số trên chip = tổng số đếm của các trạng thái thuộc chip. */
export function filterCount(
  code: TicketFilter,
  counts: Record<string, number> | undefined,
): number {
  const f = TICKET_FILTERS.find((x) => x.code === code);
  return (
    (f?.statuses as readonly string[] | undefined)?.reduce(
      (sum, s) => sum + (counts?.[s] ?? 0),
      0,
    ) ?? 0
  );
}

/** Gom dòng theo trạng thái cho Kanban (giữ thứ tự máy chủ trả). */
export function groupByStatus(rows: TicketRow[]): Record<string, TicketRow[]> {
  const out: Record<string, TicketRow[]> = {};
  for (const r of rows) (out[r.status_code] ??= []).push(r);
  return out;
}

/** app.teacher_ticket_detail (migration 749): get_ticket đã che theo R-GV-25 và cờ nút của người xem. */
export type TicketDetail = {
  ticket: TicketRow & {
    description: string | null;
    resolution: string | null;
    cancel_reason: string | null;
    nature_code: 'HO_TRO' | 'PHAN_ANH' | null;
  };
  events: {
    id: string;
    event_type: string;
    from_status: string | null;
    to_status: string | null;
    note: string | null;
    visibility: string;
    created_at: string;
    created_by_name: string | null;
  }[];
  /** Buổi gắn với yêu cầu (migration 750, 755): null nếu không gắn buổi. */
  session?: { session_id: string; session_no: number | null; session_date: string } | null;
  viewer: {
    created_by_name: string | null;
    is_creator: boolean;
    can_reply: boolean;
    can_confirm: boolean;
  };
};

/** Nhóm con «Nhờ liên hệ phụ huynh» (nhóm Học sinh, migration 728): nút «Nhờ CSKH liên hệ» mở form Tạo yêu cầu điền sẵn nhóm con này. */
export const ASK_CSKH_CATEGORY = 'GV_01_10';
export function askCskhUrl(classId: string, studentId: string, from = 'ho-so'): string {
  return `/gv/ho-tro/tao?class_id=${classId}&student_id=${studentId}&nhom_con=${ASK_CSKH_CATEGORY}&tu=${from}`;
}

/** Tên màn đã mở form Tạo yêu cầu (tham số «tu»), cho câu «Điền sẵn từ …» (GV2-06_tao_yeu_cau). */
const PREFILL_SOURCE: Record<string, string> = {
  'ho-so': 'Hồ sơ học sinh',
  lop: 'Lớp học',
  'bao-cao': 'Báo cáo',
};
export function prefillTitle(source: string | null): string {
  const name = source ? PREFILL_SOURCE[source] : undefined;
  return name ? `Điền sẵn từ ${name}.` : 'Điền sẵn từ màn thầy cô vừa mở.';
}

/** Thanh 5 bước của chi tiết yêu cầu (GV2-06_chi_tiet_ticket). Chờ thông tin là nhánh phụ của Đang xử lý; Đã huỷ là nhánh riêng (không tô bước nào). */
export const TICKET_STAGE_CODES = ['MOI', 'DA_GIAO', 'DANG_XU_LY', 'DA_XU_LY', 'DA_DONG'] as const;
export function ticketStageCurrent(status: string): string {
  return status === 'CHO_THONG_TIN' ? 'DANG_XU_LY' : status;
}

/** «Buổi 3 · 28/11/2026» (ngày yyyy-mm-dd từ máy chủ). */
export function sessionLabel(s: { session_no: number | null; session_date: string }): string {
  const [y, m, d] = s.session_date.split('-');
  return `${s.session_no ? `Buổi ${s.session_no} · ` : ''}${d}/${m}/${y}`;
}

const TYPE_NAMES = { DN: 'Đề nghị', KN: 'Khiếu nại', GV: 'Ticket giáo viên' } as const;
const STATUS_NAMES: Record<string, string> = {
  MOI: 'Mới',
  DA_GIAO: 'Đã giao',
  DANG_XU_LY: 'Đang xử lý',
  CHO_THONG_TIN: 'Chờ thông tin',
  DA_XU_LY: 'Đã xử lý',
  DA_DONG: 'Đã đóng',
  DA_HUY: 'Đã huỷ',
};

export function typeName(t: TicketRow['ticket_type']): string {
  return TYPE_NAMES[t];
}

/** Màu chip trạng thái (artifact GV14a): đang xử lý cam, chờ thông tin xanh dương, đã xử lý xanh lá, đóng xám. */
export function statusTone(code: string): 'brand' | 'info' | 'success' | 'neutral' {
  if (code === 'CHO_THONG_TIN') return 'info';
  if (code === 'DA_XU_LY') return 'success';
  if (code === 'DA_DONG') return 'neutral';
  return 'brand';
}

export function statusName(code: string): string {
  return STATUS_NAMES[code] ?? code;
}

/** Tính chất tự gắn theo nhóm con, chỉ đọc (canvas GV14): Cần hỗ trợ, Phản ánh; nhóm Khác chưa xếp thì "Chưa xếp". */
export function natureText(code: TicketCategory['nature_code'] | undefined): string {
  if (code === 'HO_TRO') return 'Cần hỗ trợ';
  if (code === 'PHAN_ANH') return 'Phản ánh';
  return 'Chưa xếp';
}

export type FormError = Partial<
  Record<'group' | 'category' | 'class' | 'session' | 'student' | 'description' | 'title', string>
>;

/** Kiểm nhập cơ bản (máy chủ kiểm lại): nhóm, nhóm con, tiêu đề, mô tả; lớp và học sinh theo nhóm con. */
export function validateTicket(d: {
  groupCode: string;
  category: TicketCategory | undefined;
  classId: string;
  studentId: string;
  title: string;
  description: string;
  sessionId?: string;
}): FormError {
  const e: FormError = {};
  if (d.groupCode === '') e.group = 'Chọn nhóm.';
  if (d.category === undefined) e.category = 'Chọn nhóm con.';
  if (d.title.trim() === '') e.title = 'Nhập tiêu đề.';
  if (d.description.trim() === '') e.description = 'Mô tả là bắt buộc.';
  if (d.category?.requires_class === true && d.classId === '')
    e.class = 'Nhóm con này bắt buộc chọn lớp.';
  if (d.category?.requires_student === true && d.studentId === '')
    e.student = 'Nhóm con này bắt buộc chọn học sinh.';
  // Sửa sau Done (C-30-03): cần lớp, buổi và học sinh; máy chủ kiểm lại.
  if (d.category?.edit_target) {
    if (d.classId === '') e.class = 'Nhóm con này bắt buộc chọn lớp.';
    if ((d.sessionId ?? '') === '') e.session = 'Nhóm con này bắt buộc chọn buổi.';
    if (d.studentId === '') e.student = 'Nhóm con này bắt buộc chọn học sinh.';
  }
  return e;
}

/** Danh sách nhóm (không trùng) theo thứ tự xuất hiện của nhóm con. */
export function groupsOf(categories: TicketCategory[]): { code: string; name: string }[] {
  const seen = new Map<string, string>();
  for (const c of categories) if (!seen.has(c.group_code)) seen.set(c.group_code, c.group_name);
  return [...seen].map(([code, name]) => ({ code, name }));
}

/** Dòng «Nhóm › Nhóm con» dưới tiêu đề (khung GV2-06). */
export function categoryPath(r: Pick<TicketRow, 'group_name' | 'category_name'>): string | null {
  const parts = [r.group_name, r.category_name].filter((x): x is string => !!x);
  return parts.length > 0 ? parts.join(' › ') : null;
}

/** «Lớp · Buổi n · dd/mm · Học sinh» (khung GV2-06 cột «Lớp, buổi, học sinh»). Buổi có khi yêu cầu gắn buổi (migration 750). */
export function scopeText(
  r: Pick<TicketRow, 'class_code' | 'student_name' | 'session'>,
): string | null {
  const s = r.session;
  const lesson = s
    ? [
        s.session_no ? `Buổi ${s.session_no}` : null,
        `${s.session_date.slice(8, 10)}/${s.session_date.slice(5, 7)}`,
      ] // allow-number: cắt chuỗi yyyy-mm-dd
        .filter((x): x is string => !!x)
        .join(' · ')
    : null;
  const parts = [r.class_code, lesson, r.student_name].filter((x): x is string => !!x);
  return parts.length > 0 ? parts.join(' · ') : null;
}

/** Câu trợ giúp dưới ô Học sinh: liệt kê nhóm con bắt buộc chọn học sinh (lấy từ danh mục, không viết cứng). */
export function studentRequiredHint(categories: TicketCategory[]): string | null {
  const names = categories
    .filter((c) => c.requires_student || c.edit_target)
    .map((c) => `«${c.name}»`);
  return names.length > 0 ? `Bắt buộc với nhóm con ${names.join(', ')}.` : null;
}
