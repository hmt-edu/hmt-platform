// Kiểu dữ liệu các hàm đọc ghi danh (migration 113, 114). Giao diện không tính giờ, tiền: chỉ hiện số do hàm cơ sở dữ liệu trả.

export type EnrollmentRow = {
  id: string;
  code: string;
  student_id: string;
  student_name: string;
  student_code: string;
  package_code: string | null;
  package_name: string | null;
  delivery_mode_code: string | null;
  delivery_mode_name: string | null;
  class_id: string | null;
  class_code: string | null;
  /** Mig 1029: lớp đã học của ghi danh Hoàn thành, Dừng không còn ở lớp nào (chỉ để hiện chữ, không phải lớp đang xếp). */
  past_class?: PastClass | null;
  /** Mig 1057: môn, khối, phân loại, trình độ của lớp đang xếp (tên hiển thị lớp ở tab Học tập); chưa có lớp thì null. */
  class_info?: {
    subject_code: string;
    subject_name: string | null;
    grade_code: string;
    class_type_name: string | null;
    private_type_name: string | null;
    level_name: string | null;
  } | null;
  granted_hours: number;
  used_hours: number;
  /** Mig 980 (GD-01 dòng 40): giờ tặng, ngày vào lớp hiện tại, hết giờ dự kiến (lịch buổi thật, thiếu thì Time Table). */
  gifted_hours?: number;
  class_start_date?: string | null;
  /** Mig 1111 (Tester 15:39 25/12): giáo viên, lịch học của lớp đang xếp (tab Học tập hồ sơ học sinh); chưa xếp hay đã rời lớp thì trống. */
  class_teacher_names?: string | null;
  class_schedule?: {
    weekday: number;
    start_time: string;
    end_time: string;
    room_name: string | null;
  }[];
  expected_end?: string | null;
  remaining_hours: number;
  status_code: string;
  status_name: string;
  /** Cờ «Lệch lịch» (mig 784): dòng xếp lớp đang mở chưa vào buổi nào và ngày vào lớp không còn buổi. */
  schedule_off?: boolean;
  schedule_off_reason?: string | null;
  /** Mig 991 (Soi UX Đào tạo dòng 39): cơ sở, môn của ghi danh; khối của lớp đang xếp (chưa có lớp thì null). */
  branch_id?: string;
  branch_code?: string;
  subject_code?: string | null;
  subject_name?: string | null;
  grade_code?: string | null;
  grade_name?: string | null;
  /** Mig 1098 (Q-192): dấu «Cần kiểm giờ» của ghi danh nạp và giờ còn lại đúng file cũ (có thể âm; null khi không nạp hoặc file trống). */
  hours_unknown?: boolean;
  file_hours_left?: number | null;
};
/** Khối kiểm giờ của hồ sơ ghi danh (mig 1098 đọc cột của mig 1097). */
export type HoursCheck = {
  /** Dấu «Cần kiểm giờ» đang bật. */
  needed: boolean;
  /** Giờ còn lại đúng file cũ (có thể âm); null khi file để trống. */
  file_hours_left: number | null;
  checked_at: string | null;
  checked_by_name: string | null;
  checked_note: string | null;
  /** Giờ đầu kỳ đã chốt lúc bấm «Đã kiểm». */
  opening_hours_checked: number | null;
};
export type EnrollmentPage = { total: number; rows: EnrollmentRow[] };

export type EnrollmentRecord = {
  enrollment: {
    id: string;
    code: string;
    legacy_ref: string | null;
    /** Mig 1115: ghi danh nạp từ dữ liệu cũ (mã cũ có thể đã bị che nên không dùng mã làm điều kiện). */
    is_imported?: boolean;
    status_code: string;
    status_name: string;
    student_id: string;
    student_code: string;
    student_name: string;
    parent_id: string;
    parent_code: string;
    parent_name: string;
    package_code: string | null;
    package_name: string | null;
    delivery_mode_code: string | null;
    delivery_mode_name: string | null;
    order_id: string | null;
    order_code: string | null;
    branch_code: string;
    branch_name: string;
    enrolled_on: string;
    start_date: string | null;
    expected_end_date: string | null;
    package_deadline: string | null;
    hold_start?: string | null;
    hold_end?: string | null;
    refund_voucher_code?: string | null;
  };
  hours: {
    granted: number;
    gifted: number;
    used: number;
    /** Mig 980: giờ điều chỉnh và chuyển phí (± ), để Cấp + Tặng − Học ± Điều chỉnh = Còn lại. */
    adjusted?: number;
    remaining: number;
    negative_limit_sessions?: number | null;
    negative_limit_hours?: number | null;
  };
  classes: {
    class_id: string;
    class_code: string;
    start_date: string;
    end_date: string | null;
    end_reason: string | null;
    studied_hours: number;
  }[];
  /** Mig 1029: lớp đã học (Hoàn thành, Dừng không còn ở lớp nào); không có dòng xếp lớp thì là lớp ghi khi nạp dữ liệu cũ, không có ngày. */
  past_class?: PastClass | null;
  /** Mig 1071: giờ «Đã học» ghi trong file cũ trước khi nạp (chỉ ghi danh nạp, khác 0). */
  legacy_studied_hours?: number | null;
  /** Mig 1098 (Q-192): ghi danh nạp có dấu «Cần kiểm giờ» hoặc đã kiểm; ghi danh khác thì null. */
  hours_check?: HoursCheck | null;
  /** Mig 1125: ghi danh nạp Dừng, Hoàn thành mà file cũ còn giờ (> 0): số giờ còn lại của file, chỉ để tra; khác thì null. */
  closed_file_hours_left?: number | null;
  tickets: number;
};

/** Mig 1029: lớp đã học, trả kèm ghi danh Hoàn thành, Dừng không còn dòng xếp lớp đang mở. */
export type PastClass = { class_id: string; class_code: string };

export type LedgerRow = {
  id: string;
  on_date: string;
  entry_type: string;
  entry_name: string;
  class_code: string | null;
  session_no: number | null;
  session_date: string | null;
  receipt_code: string | null;
  adjusted_by: string | null;
  reason_name: string | null;
  note: string | null;
  ticket_code: string | null;
  hours: number;
  balance: number;
};
export type LedgerPage = { total: number; rows: LedgerRow[] };

/** Lớp phù hợp (app.enrollment_matching_classes). */
export type MatchingClass = {
  id: string;
  code: string;
  subject_name: string;
  class_type_name: string;
  level_name: string | null;
  grade_code: string;
  group_id: string | null;
  group_name: string | null;
  /** Hình thức học của lớp (OFF, ONL, OMO); thiếu ở máy chủ cũ. */
  delivery_mode_code?: string;
  schedule_text: string | null;
  teacher_name: string | null;
  seats_left: number | null;
  has_sessions: boolean;
  class_start_date: string;
  weekdays: number[];
  upcoming: { date: string; session_no: number | null }[];
  clash_sessions: number;
  /** Buổi trùng đầu tiên (migration 591); thiếu ở máy chủ cũ. */
  clash_first?: { date: string; start_time: string; end_time: string; class_code: string } | null;
};

export type AssignOptions = {
  enrollment: {
    id: string;
    code: string;
    status_code: string;
    student_id: string;
    student_name: string;
    package_id: string | null;
    delivery_mode_code: string | null;
    /** Môn của ghi danh (migration 931). */
    subject_code?: string | null;
    /** Khối hiện tại của học sinh (mã K02..K12, migration 931); null khi chưa biết. */
    student_grade_code?: string | null;
  };
  /** Nhắc mềm thiếu môn Đại hoặc Hình (migration 591), không chặn. */
  sibling_hint?: {
    have_subject_code: string;
    missing_subject_code: string;
    have_subject_name: string;
    missing_subject_name: string;
  } | null;
  siblings: {
    id: string;
    code: string;
    package_id: string | null;
    package_code: string | null;
    package_name: string | null;
  }[];
  classes: MatchingClass[];
  groups: {
    group_id: string;
    group_name: string | null;
    pairs: { enrollment_id: string; enrollment_code: string; class: MatchingClass }[];
  }[];
};

export type OrderLineClass = {
  line_no: number;
  class_id: string;
  class_code: string;
  enrol_start_date: string;
};
