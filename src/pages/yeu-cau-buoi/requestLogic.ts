// Yêu cầu buổi (BUOI-08 tạo, BUOI-10 danh sách và duyệt): kiểu dữ liệu và hàm thuần. Máy chủ quyết quyền, trạng thái, tính mọi con số (app.list_session_requests,
// app.save_session_request...); trang chỉ đặt chữ và kiểm lỗi nhập cơ bản. Lát đầu: chỉ loại Củng cố (R-BUOI-04).
import { formatDateWeekday } from '../../lib/format';

export type RequestKind = 'CUNG_CO' | 'BO_TRO' | 'HOC_BU';
export type RequestStatus = 'NHAP' | 'CHO_DUYET' | 'DA_DUYET' | 'TU_CHOI' | 'HUY';

export type RequestRow = {
  id: string;
  code: string;
  kind: RequestKind;
  status_code: RequestStatus;
  class_id: string;
  class_code: string;
  /** Mig 994. */
  branch_code?: string | null;
  subject_name: string | null;
  student_count: number;
  /** Tên các em được chọn (yêu cầu bổ trợ); rỗng với củng cố (cả lớp). */
  student_names: string[];
  teacher_name: string | null;
  /** Lý do học bù (R-BUOI-03); null với loại khác. */
  reason: string | null;
  session_date: string;
  start_time: string;
  end_time: string;
  room_name: string | null;
  note: string | null;
  created_at: string;
  created_by_name: string | null;
  reject_reason_code: string | null;
  reject_note: string | null;
  created_session_id: string | null;
  can_approve: boolean;
};
export type RequestPage = { total: number; rows: RequestRow[] };

const STATUS_NAMES: Record<RequestStatus, string> = {
  NHAP: 'Nháp',
  CHO_DUYET: 'Chờ duyệt',
  DA_DUYET: 'Đã duyệt',
  TU_CHOI: 'Từ chối',
  HUY: 'Huỷ',
};

/** Tên tình trạng cho người đọc (tên tạm trong code vì luật lõi R-BUOI-04: các bước cố định). */
export function statusName(code: RequestStatus): string {
  return STATUS_NAMES[code];
}

export type TagTone = 'neutral' | 'info' | 'warning' | 'success' | 'danger';
/** Màu theo tình trạng; luôn kèm chữ, không chỉ dùng màu. */
export function statusTone(code: RequestStatus): TagTone {
  switch (code) {
    case 'CHO_DUYET':
      return 'warning';
    case 'DA_DUYET':
      return 'success';
    case 'TU_CHOI':
      return 'danger';
    default:
      return 'neutral';
  }
}

/** "Củng cố", "Bổ trợ" hoặc "Học bù". */
export function kindName(kind: RequestKind): string {
  if (kind === 'BO_TRO') return 'Bổ trợ';
  return kind === 'HOC_BU' ? 'Học bù' : 'Củng cố';
}

/** Cột Học sinh: củng cố là cả lớp ("Cả lớp Đại số 9 (4 em)", R-BUOI-04); bổ trợ liệt kê tên các em được chọn (R-BUOI-05). */
export function targetText(
  r: Pick<RequestRow, 'kind' | 'subject_name' | 'class_code' | 'student_count' | 'student_names'>,
): string {
  if (r.kind !== 'CUNG_CO') return r.student_names.join(', ');
  return `Cả lớp ${r.subject_name ?? r.class_code} (${r.student_count} học sinh)`;
}

/** "dd/mm/yyyy · 18:00–19:30" */
/** «T3 17/11/2026 · 18:00–19:30»: ngày có thứ (HMT-11; Soi UX Đào tạo dòng 161, câu đầu hộp Duyệt và cột Ngày giờ). */
export function whenText(r: Pick<RequestRow, 'session_date' | 'start_time' | 'end_time'>): string {
  return `${formatDateWeekday(r.session_date)} · ${r.start_time.slice(0, 5)}–${r.end_time.slice(0, 5)}`; // allow-number: cắt hh:mm:ss
}

export type DraftError = Partial<Record<'class' | 'date' | 'start' | 'end', string>>;

/**
 * Bỏ lỗi của các ô vừa được điền (Soi UX Đào tạo dòng 169): lỗi chỉ đặt khi bấm Gửi/Lưu, nên khi người dùng gõ
 * hoặc chọn ngày từ «Lịch lớp», gợi ý khung trống thì lỗi cũ của ô đó phải mất ngay. Không có lỗi nào bị bỏ thì trả lại chính đối tượng cũ.
 */
export function clearFieldErrors<E extends Partial<Record<string, string>>>(
  errors: E,
  keys: readonly (keyof E)[],
): E {
  if (!keys.some((k) => errors[k] !== undefined)) return errors;
  const next = { ...errors };
  for (const k of keys) delete next[k];
  return next;
}

/** Kiểm nhập cơ bản ở form (máy chủ kiểm lại): lớp, ngày, giờ, giờ kết thúc sau giờ bắt đầu. Rỗng nghĩa là hợp lệ. */
export function validateDraft(d: {
  classId: string;
  date: string;
  start: string;
  end: string;
}): DraftError {
  const e: DraftError = {};
  if (d.classId === '') e.class = 'Chọn lớp.';
  if (d.date === '') e.date = 'Chọn ngày buổi củng cố.';
  if (d.start === '') e.start = 'Nhập giờ bắt đầu.';
  if (d.end === '') e.end = 'Nhập giờ kết thúc.';
  else if (d.start !== '' && d.end <= d.start) e.end = 'Giờ kết thúc phải sau giờ bắt đầu.';
  return e;
}

export type SupportError = Partial<
  Record<'students' | 'date' | 'start' | 'end' | 'teacher', string>
>;

/** Kiểm nhập cơ bản của form học bổ trợ (máy chủ kiểm lại): ít nhất một em, ngày, giờ, giáo viên, giờ kết thúc sau giờ bắt đầu. */
export function validateSupport(d: {
  studentIds: string[];
  date: string;
  start: string;
  end: string;
  teacherId: string;
}): SupportError {
  const e: SupportError = {};
  if (d.studentIds.length === 0) e.students = 'Chọn ít nhất một học sinh cần bổ trợ.';
  if (d.date === '') e.date = 'Chọn ngày buổi bổ trợ.';
  if (d.start === '') e.start = 'Nhập giờ bắt đầu.';
  if (d.end === '') e.end = 'Nhập giờ kết thúc.';
  else if (d.start !== '' && d.end <= d.start) e.end = 'Giờ kết thúc phải sau giờ bắt đầu.';
  if (d.teacherId === '') e.teacher = 'Chọn giáo viên.';
  return e;
}

export type MakeupError = SupportError & { reason?: string };

/** Kiểm nhập form học bù (máy chủ kiểm lại): như bổ trợ nhưng giáo viên không bắt buộc và LÝ DO bắt buộc (R-BUOI-03). */
export function validateMakeup(d: {
  studentIds: string[];
  date: string;
  start: string;
  end: string;
  reason: string;
}): MakeupError {
  const e: MakeupError = validateSupport({ ...d, teacherId: 'x' });
  delete e.teacher;
  if (e.date) e.date = 'Chọn ngày buổi học bù.';
  if (d.studentIds.length === 0) e.students = 'Chọn ít nhất một học sinh học bù.';
  if (d.reason.trim() === '') e.reason = 'Nhập lý do học bù.';
  return e;
}

const NUMBERED_STATUSES = ['NHAP', 'DA_CHOT', 'DONE', 'HUY_CO_PHI'];

/**
 * BUOI-08 xem trước (R-BUOI-04): các buổi đứng sau giờ chèn sẽ tăng một số buổi khi yêu cầu được duyệt.
 * Chỉ để xem; máy chủ đánh số lại (app.renumber_class_sessions).
 */
export function shiftedSessions<
  S extends {
    session_no: number | null;
    session_date: string;
    start_time: string;
    status_code: string;
  },
>(sessions: S[], date: string, start: string): (S & { session_no: number })[] {
  if (date === '' || start === '') return [];
  const at = `${date} ${start}`;
  return sessions
    .filter(
      (s): s is S & { session_no: number } =>
        s.session_no !== null &&
        NUMBERED_STATUSES.includes(s.status_code) &&
        `${s.session_date} ${s.start_time.slice(0, start.length)}` > at,
    )
    .sort((a, b) => a.session_no - b.session_no);
}

/** Buổi vắng gần nhất của từng em trong lớp (class_last_absences, mig 1065), đổi thành bảng tra theo id học sinh. */
export function lastAbsenceMap(
  rows: { student_id: string; session_date: string }[] | undefined,
): Map<string, string> {
  return new Map((rows ?? []).map((r) => [r.student_id, r.session_date]));
}

/**
 * Bước phòng trước khi duyệt yêu cầu buổi (G21, mig 1093). Câu chặn của máy chủ đã nói cách sửa («Chọn phòng khác.»), nên chỉ nối «Không duyệt được.» (Tester 17:2x).
 * Có câu chặn luật phòng (room_block) thì không duyệt được (máy chủ cũng chặn);
 * chỉ có câu nhắc sĩ số (room_note) thì hỏi lại rồi vẫn duyệt được. Máy chủ chưa có mig 1093 (thiếu room_block) thì giữ cách cũ: hỏi lại.
 */
export type RoomApproveStep =
  { kind: 'ok' } | { kind: 'block'; text: string } | { kind: 'confirm'; lines: string[] };

export function roomApproveStep(clash: {
  room_clash: string[];
  room_block?: string[];
  room_note?: string[];
}): RoomApproveStep {
  if (clash.room_block === undefined) {
    return clash.room_clash.length > 0
      ? { kind: 'confirm', lines: clash.room_clash }
      : { kind: 'ok' };
  }
  if (clash.room_block.length > 0) {
    return {
      kind: 'block',
      text: `${clash.room_block.join(' ')} Không duyệt được.`,
    };
  }
  const notes = clash.room_note ?? [];
  return notes.length > 0 ? { kind: 'confirm', lines: notes } : { kind: 'ok' };
}
