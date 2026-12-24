// Cấu hình các màn danh sách cụm Ghi danh cho khuôn K03: GD-01 Ghi danh, GD-04 Sổ giờ. Cột và chữ theo canvas GD01, GD04.
// Lọc, sắp xếp, phân trang làm ở máy chủ nên cấu hình không có hàm `test` chạy ở trình trình duyệt. Giao diện không tính giờ: số do hàm DB trả.

import { formatDate, formatNumber } from '../../lib/format';
import type { AccessView } from '../../nav/access';
import { Tag, type TagTone } from '../../ui/Data';
import type { ListConfig } from '../../list/types';
import type { LeadCatalogs } from '../lead/useCatalogs';
import type { EnrollmentRow, LedgerRow } from './enrollTypes';
import { FromLink } from '../../layout/FromLink';
import { HOURS_CHECK_QUICK_VALUE, OFF_QUICK_VALUE } from './enrollFilters';
import { pastClassLabel } from './enrollLogic';

export const ENROLL_SCREEN_CODE = 'GD-01';
export const LEDGER_SCREEN_CODE = 'GD-04';

const MUTED = <span className="text-fg-muted">—</span>;

const STATUS_TONE: Record<string, TagTone> = {
  CHO_XEP_LOP: 'warning',
  DA_XEP_LOP: 'info',
  DANG_HOC: 'success',
  BAO_LUU: 'neutral',
  HOAN_THANH: 'neutral',
  CHUYEN_LOP: 'neutral',
  DUNG: 'neutral',
  HOAN_PHI: 'neutral',
};
export const statusTone = (code: string): TagTone => STATUS_TONE[code] ?? 'neutral';

import { hourMinutesTitle, hourText } from './hourMinutes';
const hours = (n: number) => <span title={hourMinutesTitle(n)}>{hourText(n)}</span>;

export function buildEnrollConfig(
  catalogs: LeadCatalogs,
  access: AccessView,
  /** Mở hộp Xếp lớp (GD-03) ngay trên dòng Chờ xếp lớp; chỉ truyền khi có quyền Ghi danh · Sửa. */
  onAssign?: (row: EnrollmentRow) => void,
  /** Số ghi danh đang lệch lịch (chip «Lệch lịch» kèm số); chưa biết thì chip không có số. */
  offCount?: number,
  /** Số ghi danh nạp còn dấu «Cần kiểm giờ» (mig 1098, Q-192); chưa biết thì chip không có số. */
  hoursCheckCount?: number,
): ListConfig<EnrollmentRow> {
  const statusOptions = catalogs.filterOptions('ENROLLMENT_STATUS');
  const subjectOptions = catalogs.filterOptions('SUBJECT');
  const gradeOptions = catalogs.filterOptions('GRADE');
  return {
    screenCode: ENROLL_SCREEN_CODE,
    title: 'Ghi danh',
    searchPlaceholder: 'Tìm mã ghi danh, tên học sinh…',
    columns: [
      {
        key: 'code',
        label: 'Mã',
        locked: true,
        primary: true,
        sortable: true,
        render: (r) => (
          <FromLink to={`/crm/ghi-danh/${r.id}`} className="font-medium text-link hover:underline">
            {r.code}
          </FromLink>
        ),
      },
      { key: 'student', label: 'Học sinh', sortable: true, render: (r) => r.student_name },
      // Soi UX GD-01 dòng 43: ghi danh nạp, thử phần lớn không có gói nên cột ẩn sẵn, bật ở «Cột».
      {
        key: 'package',
        defaultVisible: false,
        label: 'Gói',
        render: (r) => r.package_code ?? MUTED,
      },
      {
        key: 'mode',
        defaultVisible: false,
        label: 'Hình thức học',
        render: (r) => r.delivery_mode_name ?? MUTED,
      },
      {
        key: 'class',
        label: 'Lớp',
        // Nút «Xếp lớp» nằm trong cột Lớp, không thêm cột riêng: cột thứ chín bị ẩn mặc định (DEFAULT_MAX_COLUMNS).
        render: (r) =>
          r.class_code ? (
            <span className="inline-flex items-center gap-2 whitespace-nowrap">
              {r.class_code}
              {r.schedule_off && <Tag tone="warning">Lệch lịch</Tag>}
            </span>
          ) : (
            <span className="inline-flex items-center gap-2 whitespace-nowrap">
              {/* Mig 1029: Hoàn thành, Dừng không còn ở lớp nào thì hiện lớp đã học (chữ mờ, chỉ để tra). */}
              <span className="text-fg-muted">
                {r.past_class ? pastClassLabel(r.past_class.class_code) : 'chưa có lớp'}
              </span>
              {onAssign && r.status_code === 'CHO_XEP_LOP' && (
                <button
                  type="button"
                  className="focus-ring tap text-link hover:underline"
                  onClick={() => onAssign(r)}
                >
                  Xếp lớp
                </button>
              )}
            </span>
          ),
      },
      // Soi UX Đào tạo dòng 39 (mig 991): Cơ sở, Môn, Khối (khối của lớp đang xếp). Khung GD01 không vẽ nên ẩn mặc định, bật ở «Cột».
      {
        key: 'branch',
        label: 'Cơ sở',
        defaultVisible: false,
        render: (r) => r.branch_code ?? MUTED,
      },
      {
        key: 'subject',
        label: 'Môn',
        defaultVisible: false,
        render: (r) => r.subject_name ?? MUTED,
      },
      {
        key: 'grade',
        label: 'Khối',
        defaultVisible: false,
        render: (r) => r.grade_name ?? MUTED,
      },
      { key: 'granted', label: 'Giờ cấp', numeric: true, render: (r) => hours(r.granted_hours) },
      // Mig 980 (Soi UX GD-01 dòng 40): bật ở «Cột».
      {
        key: 'gifted',
        defaultVisible: false,
        label: 'Giờ tặng',
        numeric: true,
        render: (r) => hours(r.gifted_hours ?? 0),
      },
      { key: 'used', label: 'Đã học', numeric: true, render: (r) => hours(r.used_hours) },
      {
        key: 'remaining',
        label: 'Còn lại',
        numeric: true,
        sortable: true,
        // Mig 1098 (Q-192): ghi danh nạp chưa kiểm giờ có nhãn ngay cạnh số giờ còn lại.
        render: (r) =>
          r.hours_unknown ? (
            <span className="inline-flex items-center gap-2 whitespace-nowrap">
              <Tag tone="warning">Cần kiểm giờ</Tag>
              {hours(r.remaining_hours)}
            </span>
          ) : (
            hours(r.remaining_hours)
          ),
      },
      // Mig 1098 (Q-192): giờ còn lại đúng như file cũ (có thể âm), để đối với sổ giờ; bật ở «Cột».
      {
        key: 'file_hours',
        defaultVisible: false,
        label: 'Giờ theo file cũ',
        numeric: true,
        render: (r) =>
          r.file_hours_left === null || r.file_hours_left === undefined
            ? MUTED
            : hours(r.file_hours_left),
      },
      {
        key: 'class_start',
        defaultVisible: false,
        label: 'Ngày vào lớp',
        render: (r) => (r.class_start_date ? formatDate(r.class_start_date) : MUTED),
      },
      {
        key: 'expected_end',
        defaultVisible: false,
        label: 'Hết giờ dự kiến',
        render: (r) =>
          r.expected_end
            ? formatDate(r.expected_end)
            : r.remaining_hours > 0 && r.class_id
              ? 'Chưa có lịch'
              : MUTED,
      },
      {
        key: 'status',
        label: 'Tình trạng',
        render: (r) => (
          <Tag tone={statusTone(r.status_code)} dot>
            {r.status_name}
          </Tag>
        ),
      },
    ],
    quickGroups: [
      { key: 'status', label: 'Tình trạng', options: statusOptions },
      {
        key: 'off',
        label: 'Lịch',
        options: [
          {
            value: OFF_QUICK_VALUE,
            label: offCount === undefined ? 'Lệch lịch' : `Lệch lịch ${offCount}`,
          },
        ],
      },
      {
        key: 'hcheck',
        label: 'Giờ',
        options: [
          {
            value: HOURS_CHECK_QUICK_VALUE,
            label:
              hoursCheckCount === undefined ? 'Cần kiểm giờ' : `Cần kiểm giờ ${hoursCheckCount}`,
          },
        ],
      },
    ],
    filterFields: [
      { key: 'status', label: 'Tình trạng', type: 'multi', options: statusOptions },
      { key: 'subject', label: 'Môn', type: 'multi', options: subjectOptions },
      { key: 'grade', label: 'Khối', type: 'multi', options: gradeOptions },
      ...(access.seesAllBranches
        ? [
            {
              key: 'branch',
              label: 'Cơ sở',
              type: 'select' as const,
              ops: ['eq' as const],
              options: access.teachingBranches.map((b) => ({
                value: b.id,
                label: `${b.code} ${b.name}`,
              })),
            },
          ]
        : []),
    ],
    // Group By ở máy chủ (Kho #17, F65): hình thức học, lớp hiện tại, tình trạng; giá trị đọc từ dòng chỉ để khoá nhóm, nhãn do máy chủ trả.
    groupFields: [
      { key: 'mode', label: 'Hình thức học', value: (r) => r.delivery_mode_code ?? '' },
      { key: 'class', label: 'Lớp', value: (r) => r.class_id ?? '' },
      { key: 'status', label: 'Tình trạng', value: (r) => r.status_code },
      { key: 'branch', label: 'Cơ sở', value: (r) => r.branch_id ?? '' },
      { key: 'subject', label: 'Môn', value: (r) => r.subject_code ?? '' },
      { key: 'grade', label: 'Khối', value: (r) => r.grade_code ?? '' },
    ],
    dateFields: [],
    views: ['list'],
  };
}

/** GD-04 Sổ giờ: chỉ thêm, không sửa (R-GD-04). Dòng chuyển phí nêu nguồn "Phiếu chuyển phí" kèm mã ticket (R-GD-18), ticket chưa có thì để trống. */
export function buildLedgerConfig(): ListConfig<LedgerRow> {
  const signed = (n: number) => `${n > 0 ? '+' : n < 0 ? '−' : ''}${formatNumber(Math.abs(n))}`;
  return {
    screenCode: LEDGER_SCREEN_CODE,
    title: 'Sổ giờ',
    searchPlaceholder: 'Tìm trong sổ giờ…',
    columns: [
      {
        key: 'date',
        label: 'Ngày',
        locked: true,
        primary: true,
        render: (r) => formatDate(r.on_date),
      },
      { key: 'type', label: 'Loại', render: (r) => r.entry_name },
      { key: 'class', label: 'Lớp', render: (r) => r.class_code ?? MUTED },
      {
        key: 'session',
        label: 'Buổi',
        render: (r) => (r.session_no ? `Buổi ${r.session_no}` : MUTED),
      },
      { key: 'receipt', label: 'Phiếu thu', render: (r) => r.receipt_code ?? MUTED },
      { key: 'ticket', label: 'Mã ticket', render: (r) => r.ticket_code ?? MUTED },
      { key: 'by', label: 'Người điều chỉnh', render: (r) => r.adjusted_by ?? MUTED },
      { key: 'reason', label: 'Lý do', render: (r) => r.note ?? r.reason_name ?? MUTED },
      { key: 'hours', label: 'Giờ +/−', numeric: true, render: (r) => signed(r.hours) },
      {
        key: 'balance',
        label: 'Số dư (giờ)',
        numeric: true,
        render: (r) => formatNumber(r.balance),
      },
    ],
    quickGroups: [],
    filterFields: [],
    groupFields: [],
    dateFields: [],
    views: ['list'],
  };
}
