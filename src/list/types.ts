// Khuôn danh sách (K1), Kanban (K2), Calendar (K5): kiểu dữ liệu cấu hình.
// Khung KHÔNG biết nghiệp vụ nào: mỗi màn truyền cấu hình (cột, bộ lọc nhanh, trường lọc nâng cao, trường
// nhóm) từ đặc tả của phân hệ đó. Không viết cứng bộ lọc của màn nào trong khung này.
import type { ReactNode } from 'react';

export type ViewMode = 'list' | 'kanban' | 'calendar';

/** Một lựa chọn trong nhóm lọc nhanh (tick). */
export type QuickOption<Row> = {
  value: string;
  label: string;
  /** Giải thích ngắn dưới nhãn ("lịch hẹn kế tiếp đã quá hạn, chưa xong"). */
  hint?: string | undefined;
  /** Dùng khi lọc ngay trong trình duyệt (màn nhỏ, mẫu); màn dữ liệu lớn lọc ở máy chủ theo `state`. */
  test?: ((row: Row) => boolean) | undefined;
};

/** Nhóm lọc nhanh: cùng nhóm là HOẶC, khác nhóm là VÀ (R-CRM-07). */
export type QuickGroup<Row> = {
  key: string;
  label: string;
  /** Chỉ chọn một: bấm lựa chọn khác thì thay lựa chọn cũ (ví dụ «Chăm sóc» ở Cơ hội). */
  single?: boolean | undefined;
  options: QuickOption<Row>[];
};

export type FieldType = 'text' | 'select' | 'multi' | 'date';

/** Trường dùng cho lọc nâng cao. */
export type FilterField<Row> = {
  key: string;
  label: string;
  type: FieldType;
  options?: { value: string; label: string }[] | undefined;
  /**
   * Ô lọc phụ thuộc: thu hẹp lựa chọn theo các điều kiện khác đang có trong hộp (ví dụ Channel theo Source đã chọn).
   * Trả `undefined` khi chưa điều kiện nào chi phối: dùng nguyên `options`.
   */
  narrow?:
    ((conditions: Condition[]) => { value: string; label: string }[] | undefined) | undefined;
  /** Chỉ cho các phép so sánh này (mặc định mọi phép của kiểu trường): dùng khi máy chủ không hiểu hết các phép. */
  ops?: Operator[] | undefined;
  /** Trường chữ có khuôn riêng (ví dụ năm): trả câu báo khi giá trị sai; hộp lọc báo ngay ở ô và chưa áp dụng. */
  validate?: ((value: string) => string | undefined) | undefined;
  /** Lấy giá trị của dòng (chuỗi; trường nhiều giá trị thì chuỗi chuẩn hoá). Chỉ dùng khi lọc trong trình duyệt. */
  get?: ((row: Row) => string) | undefined;
};

export type Operator = 'contains' | 'eq' | 'ne' | 'in' | 'from' | 'to';

export type Condition = {
  id: string;
  field: string;
  op: Operator;
  value: string | string[];
};

/** Cột của danh sách. Cột `locked` luôn hiện (Mã, tên bản ghi). */
export type ColumnDef<Row> = {
  key: string;
  label: string;
  render: (row: Row) => ReactNode;
  locked?: boolean | undefined;
  /** Cột khoá đứng CUỐI thay vì đầu (cột thao tác «⋯»): vẫn luôn hiện, không kéo được (Soi UX Cấu hình dòng 2, Chat 22:07 23/12). */
  pinEnd?: boolean | undefined;
  /** Cột làm tiêu đề thẻ khi bảng thành danh sách thẻ trên điện thoại. */
  primary?: boolean | undefined;
  defaultVisible?: boolean | undefined;
  numeric?: boolean | undefined;
  sortable?: boolean | undefined;
  /** Ghim trái khi bảng cuộn ngang (xem Column.pinned trong ui/Data). */
  pinned?: boolean | undefined;
  /** Ghim phải khi bảng cuộn ngang (xem Column.pinnedEnd trong ui/Data). */
  pinnedEnd?: boolean | 'always' | undefined;
};

/** Mức gom của trường ngày ở Group By: theo ngày, tuần, tháng, quý hoặc năm (mig 890, 893, p_date_levels). */
export type GroupDateLevel = 'ngay' | 'tuan' | 'thang' | 'quy' | 'nam';

/** Trường dùng để nhóm (Group By), số cấp tối đa theo cấu hình màn. */
export type GroupField<Row> = {
  key: string;
  label: string;
  /** Trường ngày: khi chọn, bảng hiện thêm ô chọn mức gom Ngày/Tuần/Tháng/Quý/Năm (mặc định Tháng). */
  dateLevel?: boolean | undefined;
  /** Giá trị nhóm của dòng; chuỗi rỗng = "Chưa có". */
  value: (row: Row) => string;
  /** Tên hiển thị của giá trị nhóm (mặc định chính giá trị). */
  valueLabel?: ((value: string) => string) | undefined;
};

/** Toàn bộ trạng thái của một màn danh sách. Lưu nguyên khối vào bộ lọc yêu thích (app.saved_filter.filters). */
export type ListState = {
  search: string;
  quick: Record<string, string[]>;
  conditions: Condition[];
  group: string[];
  /** Mức gom của từng trường ngày đang nhóm; thiếu thì Tháng. */
  groupDateLevels?: Record<string, GroupDateLevel> | undefined;
  /** Thứ tự và tập cột đang hiện; rỗng = mặc định của cấu hình. */
  columns: string[];
  /** Trường ngày dùng cho ô "Ngày tạo" và mốc thời gian. */
  dateField: string;
  datePreset: string;
};

export type ListConfig<Row> = {
  /** Mã màn (QT-01, TS-07…), khoá của bộ lọc yêu thích. */
  screenCode: string;
  title: string;
  searchPlaceholder: string;
  columns: ColumnDef<Row>[];
  quickGroups: QuickGroup<Row>[];
  filterFields: FilterField<Row>[];
  groupFields: GroupField<Row>[];
  /** Các trường ngày chọn được ở ô "Ngày tạo" (tên trường + nhãn). */
  dateFields: { key: string; label: string; get?: ((row: Row) => Date | null) | undefined }[];
  /** Kiểu xem màn này hỗ trợ (danh sách luôn có). */
  views: ViewMode[];
  /**
   * Số cột hiện mặc định tối đa của riêng màn này, khi canvas của màn vẽ nhiều hơn DEFAULT_MAX_COLUMNS (ví dụ BUOI-01 theo GV2-08).
   * Không đặt thì dùng DEFAULT_MAX_COLUMNS. Cột canvas không vẽ thì đặt `defaultVisible: false` ở cột.
   */
  defaultMaxColumns?: number | undefined;
  /**
   * Mốc nhanh của ô khoảng ngày riêng cho màn này (khoá như `datePresetRange`); không đặt thì dùng DATE_PRESETS chung.
   * Lịch dạy GV (anh Trường 08/12): Tuần này, Tuần sau, Tuần trước, Tháng này, Tháng sau; kiểu Lịch không có «Tất cả thời gian».
   */
  datePresets?: readonly { key: string; label: string }[] | undefined;
  /** Số cấp Group By tối đa của màn này; không đặt thì MAX_GROUP_LEVELS (hai cấp, K1_nhom). Lịch dạy GV bỏ giới hạn (anh Trường 04/12); 1 thì bấm trường khác là đổi (Lớp của tôi, Hỗ trợ). */
  maxGroupLevels?: number | undefined;
};

export const OPERATORS_BY_TYPE: Record<FieldType, { op: Operator; label: string }[]> = {
  text: [
    { op: 'contains', label: 'chứa' },
    { op: 'eq', label: 'là' },
  ],
  select: [
    { op: 'eq', label: 'là' },
    { op: 'ne', label: 'khác' },
  ],
  multi: [{ op: 'in', label: 'là một trong' }],
  date: [
    { op: 'from', label: 'từ ngày' },
    { op: 'to', label: 'đến ngày' },
  ],
};
