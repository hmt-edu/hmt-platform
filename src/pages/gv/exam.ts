// Logic thuần của màn GV-07K (Chấm kiểm tra): tình trạng bài từng em, điểm tổng, kiểm giới hạn, bản nháp, lô lưu.
// Luật: R-V2-20 (mig 905, Q-58: chỉ Điểm tổng; tình trạng Đã làm bài, Kiểm tra bù, Vắng; ô trống là chưa chấm, khác điểm 0),
// R-GV-04 (em vắng không nhập điểm, không tự nhận 0).
import type { IconName } from '../../ui/icons';

/** Tình trạng bài kiểm tra của một em; máy chủ suy từ điểm danh khi thầy cô chưa chọn. */
export type ExamStatus = 'DA_LAM' | 'KIEM_TRA_BU' | 'VANG';
export const EXAM_STATUSES: { code: ExamStatus; label: string; icon: IconName }[] = [
  { code: 'DA_LAM', label: 'Đã làm bài', icon: 'check' },
  { code: 'KIEM_TRA_BU', label: 'Kiểm tra bù', icon: 'clock' },
  { code: 'VANG', label: 'Vắng', icon: 'minusCircle' },
];

export type ExamConfig = { scope_text: string | null; max_score: number };

export type ExamScore = { total: number | null; graded: boolean };

export type ExamStudent = {
  student_id: string;
  full_name: string;
  is_trial: boolean;
  attendance_code: string | null;
  attendance_name: string | null;
  exam_status_code: ExamStatus;
  score: ExamScore | null;
  comment: string | null;
  improvement: string | null;
};

export type ExamSheet = {
  session: {
    session_id: string;
    status_code: string;
    type_code: string;
    review_form: string;
    session_no: number | null;
    session_date: string;
    start_time: string;
    end_time: string;
    class_code: string;
    subject_name: string | null;
  };
  exam: ExamConfig | null;
  students: ExamStudent[];
};

/** Bản nháp một em: điểm là chuỗi để ô trống ≠ 0. */
export type ExamDraft = { status: ExamStatus; total: string; comment: string };
export type ExamDrafts = Record<string, ExamDraft>;

export const isMarked = (s: ExamStudent): boolean => s.attendance_code !== null;

/** Số kiểu Việt Nam: «8,5». */
export const scoreLabel = (n: number): string => String(n).replace('.', ',');

export function initialDraft(s: ExamStudent): ExamDraft {
  const total = s.score?.total;
  return {
    status: s.exam_status_code,
    total: total === null || total === undefined ? '' : scoreLabel(total),
    comment: s.comment ?? '',
  };
}

/** Đọc số người dùng gõ (chấp nhận dấu phẩy thập phân). null nếu trống hoặc không phải số. */
export function parseScore(value: string): number | null {
  const t = value.trim().replace(',', '.');
  if (t === '') return null;
  const n = Number(t);
  return Number.isFinite(n) ? n : null;
}

export type Entry = { total: number | null; error: string | null; empty: boolean };

/** Điểm và lỗi của một bản nháp. Em không làm bài thì không có điểm, không có lỗi. */
export function entryOf(draft: ExamDraft, exam: ExamConfig): Entry {
  if (draft.status !== 'DA_LAM' || draft.total.trim() === '')
    return { total: null, error: null, empty: true };
  const n = parseScore(draft.total);
  if (n === null || n < 0 || n > exam.max_score) {
    return {
      total: null,
      error: `Điểm phải từ 0 đến ${scoreLabel(exam.max_score)}. Ô này chưa được lưu.`,
      empty: false,
    };
  }
  return { total: n, error: null, empty: false };
}

/** Đổi tình trạng: em không làm bài thì bỏ điểm. */
export function withStatus(draft: ExamDraft, status: ExamStatus): ExamDraft {
  return { ...draft, status, total: status === 'DA_LAM' ? draft.total : '' };
}

function changes(s: ExamStudent, d: ExamDraft) {
  const base = initialDraft(s);
  return {
    status: d.status !== base.status,
    // Chữ không đọc được là số («abc») cũng là đã đổi, không coi như ô trống.
    total:
      d.status === 'DA_LAM' &&
      (parseScore(base.total) !== parseScore(d.total) ||
        (base.total.trim() === '') !== (d.total.trim() === '')),
    comment: base.comment.trim() !== d.comment.trim(),
  };
}

export function isRowDirty(s: ExamStudent, d: ExamDraft): boolean {
  const c = changes(s, d);
  return c.status || c.total || c.comment;
}

export type ExamSave = {
  scores: { student_id: string; total?: number | null; status_code?: ExamStatus }[];
  notes: { student_id: string; comment: string; improvement: string }[];
};

/** Lô lưu: chỉ phần đã đổi. Ô điểm sai chỉ giữ lại đúng ô đó; tình trạng, nhận xét của em đó và các em khác vẫn lưu. */
export function buildExamSave(sheet: ExamSheet, drafts: ExamDrafts): ExamSave {
  const save: ExamSave = { scores: [], notes: [] };
  const exam = sheet.exam;
  if (!exam) return save;
  for (const s of sheet.students) {
    const d = drafts[s.student_id];
    if (!d || !isMarked(s)) continue;
    const c = changes(s, d);
    const e = entryOf(d, exam);
    const sendTotal = c.total && e.error === null;
    if (c.status || sendTotal) {
      save.scores.push({
        student_id: s.student_id,
        // Máy chủ chỉ nhận «về chưa chấm» khi kèm tình trạng Đã làm bài.
        ...(c.status || (sendTotal && e.empty) ? { status_code: d.status } : {}),
        ...(sendTotal ? { total: e.total } : {}),
      });
    }
    if (c.comment) {
      // Định hướng cải thiện không còn trên màn: gửi lại giá trị cũ để không mất dữ liệu.
      save.notes.push({
        student_id: s.student_id,
        comment: d.comment,
        improvement: s.improvement ?? '',
      });
    }
  }
  return save;
}

export const hasSave = (save: ExamSave): boolean => save.scores.length + save.notes.length > 0;

export function anyDirty(sheet: ExamSheet, drafts: ExamDrafts): boolean {
  return sheet.students.some((s) => {
    const d = drafts[s.student_id];
    return d !== undefined && isMarked(s) && isRowDirty(s, d);
  });
}

export type ExamCounts = {
  graded: number;
  empty: number;
  invalid: number;
  makeup: number;
  absent: number;
  unmarked: number;
  /** Số em Đã làm bài: mẫu số của «Đã chấm x / y». */
  total: number;
};

/** Đếm theo bản nháp để chip đổi ngay khi nhập. Em chưa điểm danh đếm riêng, không vào mẫu số. */
export function examCounts(sheet: ExamSheet, drafts: ExamDrafts): ExamCounts {
  const n: ExamCounts = {
    graded: 0,
    empty: 0,
    invalid: 0,
    makeup: 0,
    absent: 0,
    unmarked: 0,
    total: 0,
  };
  if (!sheet.exam) return n;
  for (const s of sheet.students) {
    const d = drafts[s.student_id] ?? initialDraft(s);
    if (!isMarked(s)) n.unmarked += 1;
    else if (d.status === 'KIEM_TRA_BU') n.makeup += 1;
    else if (d.status === 'VANG') n.absent += 1;
    else {
      n.total += 1;
      const e = entryOf(d, sheet.exam);
      if (e.error) n.invalid += 1;
      else if (e.empty) n.empty += 1;
      else n.graded += 1;
    }
  }
  return n;
}

/** Lý do chưa đánh dấu xong được; null khi đã đủ. */
export function gradingBlocked(n: ExamCounts): string | null {
  if (n.unmarked > 0) return `Còn ${n.unmarked} em chưa điểm danh.`;
  const left = n.empty + n.invalid;
  return left > 0 ? `Còn ${left} em làm bài chưa có điểm hợp lệ.` : null;
}

/** Buổi Kiểm tra Đã chốt, đã đặt cấu hình thì chấm được; Done chỉ xem. */
export function isExamEditable(statusCode: string, exam: ExamConfig | null): boolean {
  return statusCode === 'DA_CHOT' && exam !== null;
}
