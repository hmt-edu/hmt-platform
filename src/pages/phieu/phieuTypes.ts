// Kiểu dữ liệu màn Phiếu nghiệp vụ (CSN-05, CSN-06): khớp app.list_ticket_tasks và app.get_ticket_task (migration 260).
import type { TaskTransfer } from './transferSummary';
export type TaskRow = {
  id: string;
  code: string;
  task_type: string;
  status_code: string;
  level: number;
  level_total: number;
  next_role: string | null;
  /** Tên người duyệt dự kiến của cấp đang chờ (migration 428); null thì hiện tên vai. */
  next_approver?: string | null;
  ticket_id: string;
  ticket_code: string;
  student_name: string | null;
  branch_code: string;
  created_at: string;
  /** Hạn xử lý của ticket gốc (migration 355). */
  due_at?: string | null;
};
export type TaskPage = { total: number; rows: TaskRow[] };
export type TaskFilters = Record<string, unknown>;

export type TaskEvent = {
  id: string;
  event_type: 'TAO' | 'TRINH' | 'DUYET' | 'TU_CHOI' | 'THUC_HIEN' | 'HUY';
  from_status: string | null;
  to_status: string | null;
  note: string | null;
  created_at: string;
  created_by_name: string | null;
};

export type TaskDetail = {
  id: string;
  code: string;
  task_type: string;
  status_code: string;
  reason: string;
  payload: {
    entity?: string;
    changes?: Record<string, string>;
    /** Mig 982: giá trị hồ sơ lúc tạo phiếu Cập nhật hồ sơ, đúng các khoá của changes. */
    before?: Record<string, unknown>;
    months?: number;
    start_date?: string;
    return_date?: string;
    kind_code?: string;
    dest_branch_id?: string;
    enrollment_id?: string;
    /** Phiếu Chuyển lớp: lớp mới; mọi phiếu có lý do danh mục: mã lý do. */
    to_class_id?: string;
    reason_code?: string;
    note?: string;
    stop_date?: string;
    money_mode?: string;
    /** Phiếu Hoàn học phí: hình thức hoàn (TOAN_BO, MOT_PHAN) và số giờ hoàn (chỉ khi một phần). */
    kind?: string;
    hours?: number;
    /** Phiếu Chuyển phí: đơn nhận (tham khảo) và phụ huynh nhận số dư. */
    order_id?: string;
    to_parent_id?: string;
    /** Phiếu Đổi lịch: hành động, buổi hoặc lớp, ngày và giờ mới. */
    action?: string;
    session_id?: string;
    class_id?: string;
    date?: string;
    start?: string;
    end?: string;
  };
  result: {
    entity?: string;
    before?: Record<string, unknown> | null;
    changes?: Record<string, string>;
  } | null;
  level: number;
  level_total: number;
  levels: string[];
  reject_reason: string | null;
  cancel_reason: string | null;
  branch_id: string;
  branch_code: string;
  created_at: string;
  submitted_at: string | null;
  approved_at: string | null;
  executed_at: string | null;
  created_by_name: string | null;
  can_approve: boolean;
  is_creator: boolean;
  next_approver?: string | null;
};
export type TaskRecord = {
  task: TaskDetail;
  ticket: {
    id: string;
    code: string;
    title: string;
    status_code: string;
    student_name: string | null;
  };
  events: TaskEvent[];
  /** Chỉ phiếu Chuyển lớp: tóm tắt lớp cho hộp Duyệt (migration 634). */
  transfer?: TaskTransfer | null;
};

export const TASK_TYPE_LABEL: Record<string, string> = {
  CAP_NHAT_HO_SO: 'Cập nhật hồ sơ',
  DOI_LICH: 'Đổi lịch, học bù',
  CHUYEN_LOP: 'Chuyển lớp',
  BAO_LUU: 'Bảo lưu, tiếp tục học',
  DUNG_HOC: 'Dừng học',
  HOAN_PHI: 'Hoàn học phí',
  CHUYEN_PHI: 'Chuyển phí',
};
export const TASK_STATUS_LABEL: Record<string, string> = {
  NHAP: 'Nháp',
  CHO_DUYET: 'Chờ duyệt',
  DA_DUYET: 'Đã duyệt',
  DA_THUC_HIEN: 'Đã thực hiện',
  TU_CHOI: 'Từ chối',
  DA_HUY: 'Đã huỷ',
};
export const LEVEL_ROLE_LABEL: Record<string, string> = {
  QUAN_LY_CO_SO: 'Trưởng cơ sở',
  QUAN_LY_CO_SO_DICH: 'Trưởng cơ sở mới',
  KE_TOAN: 'Kế toán (toàn công ty)', // Chat 15:47 22/12 (b): kế toán duyệt chung mọi cơ sở
};
export const TASK_FIELD_LABEL: Record<string, string> = {
  full_name: 'Họ tên phụ huynh',
  address: 'Địa chỉ',
  relative_name: 'Người thân',
  school: 'Trường',
  school_type: 'Loại trường',
  grade: 'Khối',
  goal: 'Mục tiêu',
  gender: 'Giới tính',
};
