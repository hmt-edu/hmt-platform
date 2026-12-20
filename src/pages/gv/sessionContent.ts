// Logic thuần của màn GV-06 (Nội dung buổi và BTVN): làm sạch dòng nội dung, so sánh với bản đã lưu, kiểm điều kiện lưu.
// Luật: R-V2-35 (cần ít nhất một dòng nội dung; BTVN trống = buổi này không giao, không có ô tích "không giao").

export type HomeworkMode = 'GIAO' | 'KHONG_GIAO';

export type SessionOverview = {
  session_id: string;
  status_code: string;
  type_code: string;
  /** Form nhận xét của buổi (chụp lúc tạo): TIEU_CHI = 9 tiêu chí, DIEM = form điểm (Kiểm tra các loại, A25). */
  review_form: string;
  type_name: string | null;
  /** Buổi Kiểm tra: cấu hình do vận hành đặt, giáo viên chỉ xem; null nếu chưa đặt. */
  exam: {
    scope_text: string | null;
    max_score: number;
    entry_mode: 'TONG' | 'NHOM';
    max_memory: number;
    max_understand: number;
    max_apply: number;
  } | null;
  class_code: string;
  /** Mã lớp của buổi (mig 767): ngăn kéo nhận xét dùng để đọc số liệu các buổi trước. */
  class_id?: string | null;
  subject_name: string | null;
  session_no: number | null;
  session_date: string;
  start_time: string;
  end_time: string;
  lines: string[];
  homework_text: string | null;
  /** Mig 873 (R-V2-35, 14/12): giáo viên chọn Giao hoặc Không giao BTVN; null = chưa chọn. */
  homework_mode?: HomeworkMode | null;
  /** Nhận xét chung cả lớp (R-GV-21), không bắt buộc; null = chưa viết. */
  class_comment?: string | null;
  /** Đầu màn Buổi dạy; máy chủ chưa trả hoặc buổi chưa gán thì ẩn. */
  room_name?: string | null;
  /** Mig 826: tên lớp và tên cơ sở. */
  class_name?: string | null;
  branch_name?: string | null;
  teacher_name?: string | null;
  assistant_name?: string | null;
  /** Số phiên bản nội dung (Q-243): gửi lại khi lưu để máy chủ từ chối nếu đã có người khác sửa; 0 = chưa có nội dung. */
  content_version: number;
  /** Số ô nhận xét đã chấm; lớn hơn 0 thì màn báo "sửa nội dung sau khi đã chấm" (điểm không đổi). */
  review_scored: number;
  has_content: boolean;
  content_lines: number;
  /** GV-04: số em có mặt cần chấm, số em đã chấm đủ, tên tối đa 10 em còn thiếu. */
  grading_present: number;
  grading_done: number;
  grading_missing: string[];
  /** GV-04: bước chấm BTVN buổi trước. DAU_LOP và KHONG_GIAO: bỏ qua; CAN_CHAM: buổi trước có giao BTVN. */
  prev_homework_state: 'DAU_LOP' | 'KHONG_GIAO' | 'CAN_CHAM';
  /** GV-08 (mig 888): số em CẢ LỚP cần có trạng thái BTVN (khoá `present`), số em đã có, tên tối đa 10 em còn thiếu. */
  homework_present: number;
  homework_done: number;
  /** Mig 892: số em có trạng thái chốt, chỉ để HIỂN THỊ «đã chấm n/N». `homework_done` là điều kiện hoàn tất buổi, đừng dùng để hiển thị. */
  homework_graded?: number;
  homework_missing: string[];
  attendance_total: number;
  attendance_marked: number;
  deadline_at: string;
  pending_reason: string | null;
  /** Mig 825 (màn Buổi dạy): tổng số buổi của lớp và buổi liền trước; buổi đầu lớp thì buổi trước là null, rỗng. */
  total_sessions?: number | null;
  prev_session_no?: number | null;
  prev_session_date?: string | null;
  prev_lines?: string[];
  prev_homework_text?: string | null;
  /** Dấu Đúng hạn/Trễ hạn do hệ thống đóng lúc Done (R-GV-05); null khi chưa Done hoặc buổi Done trước khi có dấu. */
  completion?: { late: boolean; late_hours: number; stamped_at: string } | null;
};

/** Mã form điểm của buổi Kiểm tra (app.class_session.review_form). */
export const EXAM_FORM = 'DIEM';
export const NO_LINES_MESSAGE = 'Cần ít nhất một dòng nội dung.';

/** Bỏ dòng trống, cắt khoảng trắng đầu cuối (khớp app.save_session_content). */
export function cleanLines(lines: string[]): string[] {
  return lines.map((line) => line.trim()).filter((line) => line !== '');
}

/** Ô nhập luôn có ít nhất một dòng để giáo viên gõ vào. */
export function initialLines(saved: string[]): string[] {
  return saved.length > 0 ? [...saved] : [''];
}

export function isDirty(
  saved: { lines: string[]; homework: string | null; mode?: HomeworkMode | null },
  draft: { lines: string[]; homework: string; mode?: HomeworkMode | null },
): boolean {
  const savedLines = cleanLines(saved.lines);
  const draftLines = cleanLines(draft.lines);
  const sameLines =
    savedLines.length === draftLines.length &&
    savedLines.every((line, i) => line === draftLines[i]);
  return (
    !sameLines ||
    (saved.homework ?? '').trim() !== draft.homework.trim() ||
    (saved.mode ?? null) !== (draft.mode ?? null)
  );
}

/** Lỗi chặn nút Lưu; null là lưu được. */
/** Buổi Kiểm tra không đòi dòng nội dung (Q-252). */
export function saveBlocker(lines: string[], reviewForm = 'TIEU_CHI'): string | null {
  if (reviewForm === EXAM_FORM) return null;
  return cleanLines(lines).length === 0 ? NO_LINES_MESSAGE : null;
}

export const NO_HOMEWORK_MODE_MESSAGE = 'Chọn Giao hoặc Không giao BTVN.';
export const GIVE_WITHOUT_TEXT_MESSAGE = 'Nhập nội dung BTVN, hoặc chọn Không giao.';

/**
 * Buổi thường bắt buộc chọn Giao hoặc Không giao BTVN (R-V2-35, mig 873), Giao thì phải có chữ BTVN; buổi Kiểm tra không bắt buộc.
 * Chỉ chặn bước tiếp, không chặn tự lưu (dòng nội dung vẫn được lưu khi chưa chọn).
 */
export function homeworkModeBlocker(
  mode: HomeworkMode | null,
  homework: string,
  reviewForm = 'TIEU_CHI',
): string | null {
  if (reviewForm === EXAM_FORM) return null;
  if (mode === null) return NO_HOMEWORK_MODE_MESSAGE;
  return mode === 'GIAO' && homework.trim() === '' ? GIVE_WITHOUT_TEXT_MESSAGE : null;
}

/** Buổi đã Done, huỷ hoặc bị thay thì giáo viên chỉ xem (R-GV-08). */
export function isContentEditable(statusCode: string): boolean {
  return statusCode === 'NHAP' || statusCode === 'DA_CHOT';
}

export type ConflictCell = {
  key: 'lines' | 'homework' | 'comment';
  label: string;
  mine: string;
  theirs: string;
};

export const CONFLICT_CODE = 'HMT_XUNG_DOT';

/**
 * Hộp «hai người cùng sửa» (khung GV06_xung_dot): các ô bản của bạn khác bản vừa lấy từ máy chủ.
 * Chỉ so sau khi làm sạch dòng trống. Rỗng nghĩa là hai bên giống nhau (không còn gì để chọn).
 */
export function conflictCells(
  mine: { lines: string[]; homework: string; comment?: string },
  theirs: { lines: string[]; homework: string | null; comment?: string },
): ConflictCell[] {
  const out: ConflictCell[] = [];
  const myLines = cleanLines(mine.lines);
  const theirLines = cleanLines(theirs.lines);
  if (myLines.length !== theirLines.length || myLines.some((l, i) => l !== theirLines[i])) {
    out.push({
      key: 'lines',
      label: 'Nội dung buổi',
      mine: myLines.join('; '),
      theirs: theirLines.join('; '),
    });
  }
  const myHomework = mine.homework.trim();
  const theirHomework = (theirs.homework ?? '').trim();
  if (myHomework !== theirHomework) {
    out.push({
      key: 'homework',
      label: 'Bài tập về nhà',
      mine: myHomework,
      theirs: theirHomework,
    });
  }
  const myComment = (mine.comment ?? '').trim();
  const theirComment = (theirs.comment ?? '').trim();
  if (myComment !== theirComment) {
    out.push({
      key: 'comment',
      label: 'Nhận xét chung cả lớp',
      mine: myComment,
      theirs: theirComment,
    });
  }
  return out;
}

/** Dấu Đúng hạn, Trễ hạn để hiện ở thẻ đầu buổi: chỉ buổi Hoàn thành (R-GV-15); buổi chưa xong thì không hiện dù đã có dấu. */
export function shownStamp(o: Pick<SessionOverview, 'status_code' | 'completion'>) {
  return o.status_code === 'DONE' ? (o.completion ?? null) : null;
}
