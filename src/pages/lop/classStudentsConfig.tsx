// Cấu hình màn Học sinh của lớp (LOP-09, khuôn K03 danh sách): cột theo canvas 9933 khung LOP09. Tìm, lọc, sắp xếp, phân trang ở máy chủ.
import { FromLink } from '../../layout/FromLink';
import { PLACEMENT_LEFT, placementLabel } from './placementLabel';
import { formatDate, formatNumber } from '../../lib/format';
import type { ListConfig } from '../../list/types';
import { Tag } from '../../ui/Data';
import { HOURS_CHECK_QUICK_VALUE } from '../ghi-danh/enrollFilters';
import { legacyHoldLabel } from '../ghi-danh/useLegacyHoldFrom';
import type { ClassStudentRow } from './classStudents';
import { isExpiring } from './classRecordTabsLogic';

export const CLASS_STUDENTS_SCREEN_CODE = 'LOP-09';

type Option = { value: string; label: string };

/** Dòng đã rời lớp: có ngày rời, hoặc ghi danh Dừng nạp thiếu ngày dừng (máy chủ trả left, mig MIGSO). */
export const hasLeftClass = (r: Pick<ClassStudentRow, 'end_date' | 'left'>): boolean =>
  r.end_date !== null || r.left === true;

/** «Tình trạng» của dòng xếp lớp: nhãn chung (placementLabel, dòng 152): Đã xếp lớp / Đang học / Đã rời lớp; ghi danh Bảo lưu… giữ tên tình trạng. */
export function studentStateLabel(
  r: Pick<ClassStudentRow, 'end_date' | 'enrollment_status' | 'start_date' | 'left'>,
  statusName: (code: string) => string | undefined,
  legacyHoldFrom?: string | null,
): string {
  if (hasLeftClass(r)) return PLACEMENT_LEFT;
  // Mig 990: Bảo lưu nạp từ dữ liệu cũ, chưa có bảo lưu thật (thường không có ngày).
  if (r.enrollment_status === 'BAO_LUU' && legacyHoldFrom !== undefined)
    return legacyHoldLabel(legacyHoldFrom, formatDate);
  if (r.start_date && (r.enrollment_status === 'DA_XEP_LOP' || r.enrollment_status === 'DANG_HOC'))
    return placementLabel({ start_date: r.start_date, end_date: r.end_date }, r.enrollment_status);
  return statusName(r.enrollment_status) ?? r.enrollment_status;
}

/** Số cột hiện sẵn của màn Học sinh của lớp: đủ mọi cột, kể cả Giờ còn và Hết giờ dự kiến. */
const CLASS_STUDENTS_DEFAULT_COLUMNS = 10; // allow-number: giới hạn hiển thị của màn, không phải số nghiệp vụ

export function buildClassStudentsConfig(opts: {
  /** Tên lớp nối sau tiêu đề (canvas LOP09: «Học sinh của lớp · Đại số 9 · cơ bản A»); chưa tải xong thì chỉ có tiêu đề. */
  classLabel?: string | undefined;
  modes: Option[];
  modeName: (code: string | null) => string;
  statusName: (code: string) => string | undefined;
  /** Mig 990: «bảo lưu từ ngày» theo dữ liệu cũ của ghi danh (theo id ghi danh). */
  legacyHoldFrom?: (enrollmentId: string) => string | null | undefined;
}): ListConfig<ClassStudentRow> {
  return {
    screenCode: CLASS_STUDENTS_SCREEN_CODE,
    title: opts.classLabel ? `Học sinh của lớp · ${opts.classLabel}` : 'Học sinh của lớp',
    searchPlaceholder: 'Tìm tên, mã học sinh, mã ghi danh…',
    // Soi UX Đào tạo dòng 25 (Chat 21:16): Giờ còn và Hết giờ dự kiến hiện sẵn (việc chính của màn là xem em nào sắp hết giờ);
    // mặc định 8 cột chung làm hai cột cuối bị ẩn.
    defaultMaxColumns: CLASS_STUDENTS_DEFAULT_COLUMNS,
    columns: [
      {
        key: 'code',
        label: 'Mã học sinh',
        locked: true,
        // Soi UX LOP-03 (dòng 26): mã, tên học sinh mở hồ sơ học sinh; ghi danh mở ghi danh (thẻ a, mở tab mới được).
        render: (r) => (
          <FromLink
            className="tabular text-link hover:underline"
            to={`/crm/hoc-sinh/${r.student_id}`}
          >
            {r.student_code}
          </FromLink>
        ),
      },
      {
        key: 'name',
        label: 'Học sinh',
        locked: true,
        primary: true,
        render: (r) => (
          <FromLink
            className="font-medium text-link hover:underline"
            to={`/crm/hoc-sinh/${r.student_id}`}
          >
            {r.full_name}
          </FromLink>
        ),
      },
      {
        key: 'enrollment',
        label: 'Ghi danh',
        render: (r) => (
          <FromLink className="text-link hover:underline" to={`/crm/ghi-danh/${r.enrollment_id}`}>
            {r.enrollment_code}
          </FromLink>
        ),
      },
      { key: 'branch', label: 'Cơ sở phụ trách', render: (r) => r.branch_code ?? '' },
      {
        key: 'mode',
        label: 'Hình thức học',
        render: (r) => opts.modeName(r.delivery_mode_code),
      },
      {
        key: 'start',
        label: 'Ngày vào',
        sortable: true,
        render: (r) => (
          <span className="tabular">{r.start_date ? formatDate(r.start_date) : ''}</span>
        ),
      },
      {
        key: 'end',
        label: 'Ngày rời',
        // Soi UX Đào tạo dòng 151: ô trống để trắng (luật chung), không «—».
        render: (r) => <span className="tabular">{r.end_date ? formatDate(r.end_date) : ''}</span>,
      },
      {
        key: 'state',
        label: 'Tình trạng',
        render: (r) => (
          <Tag tone={hasLeftClass(r) ? 'neutral' : 'success'}>
            {studentStateLabel(r, opts.statusName, opts.legacyHoldFrom?.(r.enrollment_id))}
          </Tag>
        ),
      },
      {
        key: 'hours',
        label: 'Giờ còn',
        numeric: true,
        sortable: true,
        // Mig 980: giờ còn ≤ ngưỡng upsale thì tô cảnh báo.
        // Mig 1098 (Q-192): ghi danh nạp chưa kiểm giờ có nhãn cạnh số giờ còn.
        render: (r) => (
          <span className="inline-flex items-center gap-2 whitespace-nowrap">
            {r.hours_unknown && <Tag tone="warning">Cần kiểm giờ</Tag>}
            {isExpiring(r) ? (
              <Tag tone="warning">{formatNumber(r.hours_left)}</Tag>
            ) : (
              formatNumber(r.hours_left)
            )}
          </span>
        ),
      },
      {
        key: 'expected_end',
        label: 'Hết giờ dự kiến',
        render: (r) =>
          hasLeftClass(r) ? (
            ''
          ) : (
            <span className="tabular">
              {r.expected_end ? formatDate(r.expected_end) : r.hours_left > 0 ? 'Chưa có lịch' : ''}
            </span>
          ),
      },
    ],
    quickGroups: [
      {
        key: 'state',
        label: 'Tình trạng',
        options: [
          { value: 'DANG_HOC', label: 'Chưa rời lớp' },
          { value: 'DA_ROI', label: PLACEMENT_LEFT },
        ],
      },
      { key: 'delivery', label: 'Hình thức học', options: opts.modes },
      // Mig 1112 (Q-192, Chat 16:18): lọc nhanh như danh sách Ghi danh.
      {
        key: 'hcheck',
        label: 'Giờ',
        options: [{ value: HOURS_CHECK_QUICK_VALUE, label: 'Cần kiểm giờ' }],
      },
    ],
    filterFields: [],
    // Canvas LOP09: nhóm Tình trạng, Cơ sở phụ trách, Hình thức học (máy chủ đếm, migration 614).
    groupFields: [
      {
        key: 'state',
        label: 'Tình trạng',
        value: (r) => (hasLeftClass(r) ? 'DA_ROI' : 'DANG_HOC'),
      },
      { key: 'branch', label: 'Cơ sở phụ trách', value: (r) => r.branch_code ?? '' },
      { key: 'delivery', label: 'Hình thức học', value: (r) => r.delivery_mode_code ?? '' },
    ],
    dateFields: [],
    views: ['list'],
  };
}
