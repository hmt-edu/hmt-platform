// Kiểu dữ liệu các hàm đọc cụm Buổi A (migration 120): app.session_list, app.session_record, app.session_ops_sheet, app.absent_today_list.

export type SessionRow = {
  id: string;
  session_date: string;
  start_time: string;
  end_time: string;
  class_id: string;
  class_code: string;
  subject_name: string;
  branch_code: string;
  session_no: number | null;
  type_code: string;
  type_name: string;
  teacher_name: string | null;
  room_name: string | null;
  status_code: string;
  status_name: string;
  note: string | null;
  /** Nhãn buổi do máy chủ tính (app.session_labels, migration 723), `text` đã là tiếng Việt. */
  labels?: SessionLabel[];
  /** null: buổi Nháp, Huỷ (chưa có học sinh). */
  /** `class_report_exported_at`: cờ mức buổi «Đã xuất báo cáo lớp» (migration 731, 732); null = chưa xuất; không có khoá = máy chủ chưa trả cờ.
   *  Số đếm theo app.session_progress (migration 732): review_total = số em có mặt; exported_* = phiếu từng em đã xuất (R-V2-38);
   *  homework_* chỉ khác 0 khi homework_state = CAN_CHAM. */
  progress?: SessionProgress | null;
  /** Hạn hoàn tất (migration 751): buổi Đã chốt, Done; khác thì null. */
  complete_due_at?: string | null;
};
export type SessionLabel = {
  code: string;
  text: string;
  tone: 'info' | 'warning' | 'danger' | 'success' | 'neutral';
};
export type SessionProgress = {
  class_report_exported_at?: string | null;
  attendance_done?: number;
  attendance_total?: number;
  review_done?: number;
  review_total?: number;
  is_exam?: boolean;
  homework_state?: string | null;
  homework_done?: number;
  /** Mig 892: số đã chấm để hiển thị (khác `homework_done` = đủ trạng thái để hoàn tất buổi). */
  homework_graded?: number;
  homework_total?: number;
  exported_done?: number;
  exported_total?: number;
  /** Người xuất báo cáo lớp gần nhất (migration 732). */
  class_report_exported_by_name?: string | null;
  /** Hạn xuất báo cáo lớp: giờ kết thúc + teacher_parent_send_due_hours (app.session_labels). */
  class_report_due_at?: string | null;
};
export type SessionPage = { total: number; rows: SessionRow[] };

export type RecordStudent = {
  student_id: string;
  student_code: string;
  full_name: string;
  is_trial: boolean;
  enrollment_code: string | null;
  ops_status_code: string | null;
  ops_status_name: string | null;
  teacher_status_code: string | null;
  teacher_status_name: string | null;
  mismatch: boolean;
  /** Giờ đã trừ của em cho buổi này (sổ giờ); null khi buổi chưa Done hoặc không trừ giờ. */
  hours_deducted?: number | null;
};
export type SessionRecord = {
  session: {
    id: string;
    status_code: string;
    status_name: string;
    type_code: string;
    type_name: string;
    session_no: number | null;
    session_date: string;
    start_time: string;
    end_time: string;
    class_id: string;
    class_code: string;
    class_type_code: string;
    subject_name: string;
    branch_code: string;
    branch_name: string;
    teacher_name: string | null;
    assistant_name: string | null;
    room_name: string | null;
    start_lesson: string | null;
    cancel_reason_code: string | null;
    cancel_reason_name: string | null;
    cancel_note: string | null;
    branch_id: string;
    teacher_id: string | null;
    assistant_id: string | null;
  };
  pending_reason: string | null;
  complete_deadline: string | null;
  /** Migration 751: hạn hoàn tất cho cả Đã chốt và Done, nhãn và tiến độ (cùng hàm với danh sách). Không có khoá = máy chủ cũ. */
  complete_due_at?: string | null;
  labels?: SessionLabel[];
  progress?: SessionProgress | null;
  listed: boolean;
  students: RecordStudent[];
  excluded: { student_id: string; student_code: string; full_name: string; reason_code: string }[];
  reviews: {
    student_id: string;
    full_name: string;
    comment: string | null;
    teacher_status_code: string | null;
  }[];
};

export type OpsStudent = {
  student_id: string;
  student_code: string;
  full_name: string;
  ops_status_code: string | null;
  contact_reason_code: string | null;
  ops_note: string | null;
  teacher_status_code: string | null;
};
export type OpsSheet = {
  session: {
    id: string;
    status_code: string;
    session_no: number | null;
    session_date: string;
    start_time: string;
    end_time: string;
    class_id: string;
    class_code: string;
    subject_name: string;
  };
  statuses: { code: string; name: string }[];
  reasons: { code: string; name: string; requires_note: boolean }[];
  listed: boolean;
  students: OpsStudent[];
};

export type AbsentRow = {
  session_id: string;
  student_id: string;
  student_name: string;
  class_code: string;
  subject_name: string;
  session_date: string;
  start_time: string;
  kind: 'VANG' | 'CHUA_DEN';
  ops_status_code: string | null;
  effective_status_code: string | null;
  contact_reason_code: string | null;
  contact_reason_name: string | null;
  ops_note: string | null;
};
export type AbsentPage = { total: number; rows: AbsentRow[] };

export type CancelPreview = {
  added_session_no: number | null;
  added_date: string | null;
  /** R-LOP-08 (08/12/2026): người dạy của buổi sẽ thêm đã có buổi chồng giờ (buổi vẫn thêm, chưa có người đó). */
  staff_clash?: string[];
};
export type MoveOptions = {
  current_room_id: string | null;
  rooms: { id: string; code: string; name: string }[];
};
export type MoveCheck = {
  room_clash: string[];
  /** Mig 1093: câu chặn của luật phòng học (lưu sẽ bị từ chối). Thiếu (máy chủ cũ) thì coi như rỗng. */
  room_block?: string[];
  /** Mig 1093: câu nhắc sĩ số vượt số chỗ của phòng (không chặn). */
  room_note?: string[];
  teacher_clash: string[];
  /** Mig 944: ngày chọn đã qua (khác ngày cũ, trước hôm nay giờ Việt Nam): máy chủ chặn khi lưu. */
  past_date?: boolean;
  /** Mig 944: câu cảnh báo khi ngày chọn trước ngày khai giảng của lớp (chỉ cảnh báo); không thì null. */
  before_start?: string | null;
};
export type PendingRow = {
  id: string;
  class_code: string;
  subject_name: string;
  session_no: number | null;
  session_date: string;
  start_time: string;
  teacher_name: string | null;
  deadline: string;
  /** Âm = đã quá hạn. */
  minutes_left: number;
  reason: string | null;
};
export type PendingPage = { total: number; rows: PendingRow[] };

/** Cách hoàn tất, cờ Thiếu nhận xét, điều còn thiếu và các lượt nhập thay (app.session_done_info). */
export type DoneInfo = {
  done_mode: 'TU_DONG' | 'TAY' | 'HANG_LOAT' | null;
  done_by_name: string | null;
  done_reason: string | null;
  missing_review: boolean;
  missing: string[];
  proxies: { kind: string; reason: string; by_name: string | null; at: string }[];
};
export type FinishResult = { done: boolean; missing: string[] };
export type BulkFinishResult = {
  done: string[];
  skipped: { session_id: string; class_code: string; session_no: number | null; reason: string }[];
};

/** Xem trước Done hàng loạt (app.bulk_finish_sessions_preview, mig 965): buổi sẽ hoàn thành và buổi bị loại, không ghi gì. */
export type BulkFinishPreview = {
  ready: { session_id: string; class_code: string; session_no: number | null }[];
  skipped: BulkFinishResult['skipped'];
};
