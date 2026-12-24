// Kiểu dữ liệu màn «Điểm danh»: khớp app.attendance_board (migration 714, 903, 1079).
export type BoardRow = {
  session_id: string;
  student_id: string;
  student_code: string;
  student_name: string;
  session_date: string;
  start_time: string;
  end_time: string;
  class_id: string;
  class_code: string;
  subject_name: string;
  grade_code: string | null;
  parent_name: string;
  /** Chỉ có khi người xem có Phụ huynh · Xem. */
  parent_phone: string | null;
  teacher_name: string | null;
  /** Người phụ trách chăm sóc của lớp. */
  cskh_name: string | null;
  /** Buổi đã Done: khoá cột Vận hành và Liên hệ phụ huynh. */
  locked: boolean;
  ops_status_code: string | null;
  teacher_status_code: string | null;
  teacher_marked_at: string | null;
  contact_reason_code: string | null;
  contact_reason_name: string | null;
  ops_note: string | null;
  /** Ghi chú giáo viên gõ ở bước Điểm danh: vận hành chỉ xem (R-DD-05, migration 903). */
  teacher_note: string | null;
  /** Lý do đi muộn, vắng giáo viên chọn: vận hành chỉ xem (R-DD-08, migration 904). */
  teacher_reason_name?: string | null;
  /**
   * «Ghi chú gửi giáo viên» do vận hành nhập (mig 872). Không nằm trong app.attendance_board: màn đọc thêm một lần cho cả trang rồi ghép vào dòng.
   * undefined = chưa đọc được, không cho sửa (kẻo ghi đè ghi chú đang có).
   */
  ops_visible_note?: string | null | undefined;
  /** Khoá nhóm tầng một, hai, ba theo trường đang nhóm (null khi không nhóm tầng đó; k3 có từ mig 1079). */
  k1: string | null;
  k2: string | null;
  k3?: string | null;
};
export type GroupCount = {
  k1: string | null;
  k2: string | null;
  k3?: string | null;
  count: number;
};
export type Board = {
  from: string;
  to: string;
  total: number;
  rows: BoardRow[];
  groups: GroupCount[];
  summary: {
    present: number;
    late: number;
    absent: number;
    unmarked: number;
    mismatch: number;
    not_in_class: number;
  };
  classes: { id: string; code: string }[];
  teachers: { id: string; name: string }[];
  owners: { id: string; name: string }[];
};
export type BoardFilters = {
  from: string;
  to: string;
  branch_id?: string;
  class_id?: string;
  teacher_id?: string;
  cskh_id?: string;
  quick: string[];
  group: string[];
};
