// GV-05 Điểm danh: kiểu dữ liệu hai hàm app.teacher_attendance_sheet, app.save_attendance_teacher và các hàm thuần của bảng nháp.
// Luật nghiệp vụ (ai ghi được, buổi nào, phát hiện hai người cùng sửa) do máy chủ quyết; giao diện chỉ giữ bản nháp tới khi bấm Lưu (không tự lưu).

export type AttendanceStatus = { code: string; name: string };

/** Lý do đi muộn, vắng (danh mục, mig 904); `requires_note`: mục bắt buộc ghi chú («Khác», R-HT-04). */
export type AttendanceReason = { code: string; name: string; requires_note: boolean };

/** Chỉ em Đi muộn hoặc Vắng mới có lý do (R-DD-08): có trạng thái và không phải Có mặt. Máy chủ kiểm lại. */
export function allowsReason(status: string | null): boolean {
  return status !== null && status !== 'CO_MAT';
}

export type AttendanceStudent = {
  student_id: string;
  student_code: string;
  full_name: string;
  is_trial: boolean;
  teacher_status_code: string | null;
  teacher_marked_at: string | null;
  /** Trạng thái phía vận hành: giáo viên chỉ xem (R-DD-05). */
  ops_status_code: string | null;
  has_review: boolean;
  /** «Ghi chú gửi giáo viên» của vận hành: giáo viên chỉ xem (S05, R-DD-05; mig 872). */
  ops_visible_note?: string | null;
  /** Ghi chú của giáo viên cho em trong buổi: giáo viên sửa (mig 872). */
  teacher_note?: string | null;
  /** Lý do đi muộn, vắng giáo viên đã chọn; tên đi kèm để mục đã Ngừng vẫn hiện đúng (mig 904). */
  teacher_reason_code?: string | null;
  teacher_reason_name?: string | null;
};

export type AttendanceSheet = {
  session: {
    id: string;
    status_code: string;
    type_code: string;
    session_no: number | null;
    session_date: string;
    start_time: string;
    end_time: string;
    class_code: string;
    subject_name: string | null;
    class_type_name: string | null;
    level_name: string | null;
  };
  statuses: AttendanceStatus[];
  /** Lý do còn dùng để chọn; máy chủ chưa trả khoá này thì màn chỉ có ô ghi chú như trước. */
  reasons?: AttendanceReason[];
  /** Giờ gần nhất vận hành tự tích ô điểm danh trong buổi; null khi chưa tích ô nào. */
  ops_synced_at?: string | null;
  listed: boolean;
  /** Số em bị loại khỏi buổi lúc chốt, theo lý do (R-GIO-03); máy chủ chưa trả khoá này thì coi như rỗng. */
  excluded?: AttendanceExcluded[];
  students: AttendanceStudent[];
};

/**
 * Chip xanh cạnh tên em ở danh sách Buổi dạy (artifact S03 dòng 5 «Xin nghỉ ốm (phụ huynh báo)»; Chat 23:30 15/12): chỉ hiện khi
 * vận hành đã ghi em Vắng có phép (R-DD-05, giáo viên chỉ xem). Chữ là «Ghi chú gửi giáo viên» của vận hành (mig 872); vận hành
 * chưa ghi chú thì dùng tên trạng thái. Không dùng lý do liên hệ phụ huynh: giáo viên không được thấy (R-GV-13).
 * Giáo viên cũng đã tích Vắng có phép mà vận hành không ghi chú thì không hiện chip này: chip trạng thái của giáo viên đã ghi đúng
 * chữ đó, hiện thêm là hai chip «Vắng có phép» trùng nhau (Tester 10:09 18/12).
 */
export function opsExcusedText(
  student: Pick<AttendanceStudent, 'ops_status_code' | 'ops_visible_note' | 'teacher_status_code'>,
  statuses: AttendanceStatus[],
): string | null {
  if (student.ops_status_code !== 'VANG_CO_PHEP') return null;
  const note = student.ops_visible_note?.trim();
  if (note) return note;
  if (student.teacher_status_code === student.ops_status_code) return null;
  return statuses.find((x) => x.code === student.ops_status_code)?.name ?? null;
}

export type AttendanceExcluded = { reason_code: string; count: number };

/** Câu «vì sao» của từng lý do bị loại (mã của app.session_attendance.excluded_reason, mig 304; luật lõi R-GIO-03). */
const EXCLUDED_TEXT: Record<string, (n: number) => string> = {
  HET_GIO: (n) => `${n} học sinh đã hết giờ học.`,
  BAO_LUU: (n) => `${n} học sinh đang bảo lưu.`,
  KET_THUC: (n) => `${n} học sinh đã kết thúc khoá.`,
  CHUA_TOI_NGAY_VAO: (n) => `${n} học sinh chưa tới ngày vào lớp.`,
};

export type EmptySheetNotice = { title: string; lines: string[] };

/**
 * Buổi đã chốt mà không còn em nào để điểm danh (anh Trường 09:14, 09:47; Chat 09:48 15/12): trả lời đủ ba câu của giáo viên: có chuyện
 * gì, vì sao (số em theo từng lý do), giờ làm gì. Phân biệt lớp chưa ai ghi danh với lớp có em nhưng mọi em bị loại. Không cho hoàn
 * tất buổi 0 em (anh chốt 09:47): Vận hành huỷ buổi và xếp học lại.
 */
export function emptySheetNotice(excluded: AttendanceExcluded[] | undefined): EmptySheetNotice {
  const rows = (excluded ?? []).filter((x) => x.count > 0);
  if (rows.length === 0) {
    return {
      title: 'Lớp chưa có học sinh ghi danh',
      lines: ['Liên hệ Vận hành để thêm học sinh vào lớp.'],
    };
  }
  return {
    title: 'Không có học sinh nào điểm danh được cho buổi này',
    lines: [
      ...rows.map(
        (x) =>
          EXCLUDED_TEXT[x.reason_code]?.(x.count) ?? `${x.count} học sinh không có trong buổi này.`,
      ),
      'Buổi này cần Vận hành xử lý: huỷ buổi và xếp học lại. Liên hệ Vận hành cơ sở.',
    ],
  };
}

export type AttendanceConflict = {
  student_id: string;
  full_name: string;
  current_status_code: string | null;
  marked_by_name: string | null;
  marked_at: string | null;
};

export type SaveResult = { saved: number; conflicts: AttendanceConflict[] };

/** Bản nháp: chỉ các ô đã đổi so với máy chủ. Giá trị null = xoá về "chưa điểm danh". */
export type Draft = Record<string, string | null>;

export type SaveEntry = { student_id: string; status_code: string; base_marked_at: string | null };

/** Trạng thái đang hiện của một em: bản nháp nếu có, không thì bản đã lưu. */
export function effectiveStatus(student: AttendanceStudent, draft: Draft): string | null {
  return student.student_id in draft
    ? (draft[student.student_id] ?? null)
    : student.teacher_status_code;
}

/** Đặt một ô; đặt lại đúng giá trị đã lưu thì bỏ khỏi bản nháp (không còn "chưa lưu"). */
export function setDraft(draft: Draft, student: AttendanceStudent, code: string | null): Draft {
  const next = { ...draft };
  if (code === student.teacher_status_code) delete next[student.student_id];
  else next[student.student_id] = code;
  return next;
}

/** "Đã điểm danh 3/4": số em có trạng thái (kể cả bản nháp) trên tổng số em. */
export function countMarked(students: AttendanceStudent[], draft: Draft): number {
  return students.filter((s) => effectiveStatus(s, draft) !== null).length;
}

/** Nút "Cả lớp có mặt" (R-GV-20): đặt mọi em còn trống thành `code`. Em đã có trạng thái giữ nguyên. */
export function fillRemaining(students: AttendanceStudent[], draft: Draft, code: string): Draft {
  let next = draft;
  for (const s of students) {
    if (effectiveStatus(s, next) === null) next = setDraft(next, s, code);
  }
  return next;
}

/** «↺ Làm lại» (artifact S05): đưa mọi em về «chưa điểm danh»; em chưa có trạng thái giữ nguyên. */
export function clearAll(students: AttendanceStudent[], draft: Draft): Draft {
  let next = draft;
  for (const s of students) next = setDraft(next, s, null);
  return next;
}

/**
 * R-V2-36: đổi em đã có điểm nhận xét từ Có mặt, Đi muộn sang Vắng thì hỏi trước.
 * `absentCodes`: các trạng thái "Vắng" (từ danh mục: mã bắt đầu bằng VANG).
 */
export function needsAbsenceConfirm(
  student: AttendanceStudent,
  draft: Draft,
  newCode: string | null,
): boolean {
  if (!student.has_review || newCode === null || !isAbsent(newCode)) return false;
  const current = effectiveStatus(student, draft);
  return current !== null && !isAbsent(current);
}

export function isAbsent(code: string): boolean {
  return code.startsWith('VANG');
}

/** Danh sách gửi máy chủ: ô đã đổi kèm giờ ghi lúc mở màn (để máy chủ phát hiện người khác vừa sửa). */
export function buildEntries(
  students: AttendanceStudent[],
  draft: Draft,
  baseMarked: Record<string, string | null>,
): SaveEntry[] {
  return students
    .filter((s) => s.student_id in draft)
    .map((s) => ({
      student_id: s.student_id,
      status_code: draft[s.student_id] ?? '',
      base_marked_at: baseMarked[s.student_id] ?? null,
    }));
}

/** Tên người vừa sửa cho nút "Lấy của …": một tên chung thì ghi tên, nhiều người thì ghi chung. */
export function otherEditorLabel(conflicts: AttendanceConflict[]): string {
  const names = Array.from(new Set(conflicts.map((c) => c.marked_by_name).filter(Boolean)));
  return names.length === 1 ? `Lấy của ${names[0]}` : 'Lấy của người kia';
}

/** "Đại số 9 · cơ bản A · Buổi 5": môn, loại lớp kèm trình độ, số buổi. */
export function sheetTitle(session: AttendanceSheet['session']): string {
  const type = session.level_name
    ? `${session.class_type_name ?? ''} ${session.level_name}`.trim()
    : session.class_type_name;
  return [session.subject_name, type, session.session_no ? `Buổi ${session.session_no}` : null]
    .filter(Boolean)
    .join(' · ');
}

/** "24/10 18:00–19:30". */
export function sheetWhen(session: AttendanceSheet['session']): string {
  const [, m, d] = session.session_date.split('-');
  return `${d}/${m} ${session.start_time.slice(0, 5)}–${session.end_time.slice(0, 5)}`;
}
