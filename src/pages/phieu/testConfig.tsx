// Cấu hình màn Phiếu kiểm tra cho khuôn danh sách K1 (TS-16): cột, lọc nhanh, trường lọc nâng cao, trường nhóm.
// Mọi lọc, nhóm làm ở máy chủ nên cấu hình không có hàm `test`/`value` chạy ở trình duyệt.
import { formatDateTime, formatDateTimeWeekday, formatNumber } from '../../lib/format';
import type { AccessView } from '../../nav/access';
import type { ListConfig, ListState } from '../../list/types';
import { Code, Tag, type TagTone } from '../../ui/Data';
import type { LeadCatalogs } from '../lead/useCatalogs';
import { STATUS_LABEL, TEST_STATUSES, type TestRow, type TestStatus } from './testTypes';
import { FromLink } from '../../layout/FromLink';
import { formatPhone } from '../lead/leadFormat';

export const TEST_SCREEN_CODE = 'TS-16';

/** Trạng thái ban đầu: xem tuần này (bản vẽ TS16), chưa lọc gì khác. */
export const EMPTY_TEST_STATE: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: [],
  columns: [],
  dateField: 'time',
  datePreset: 'week',
};

export const TEST_TONE: Record<TestStatus, TagTone> = {
  DRAFT: 'neutral',
  TESTING: 'info',
  TEACHER_REVIEW: 'warning',
  COMPLETED: 'success',
  CANCELLED: 'neutral',
};

/** Cột trên bảng → khoá trong kết quả `export_student_tests`. Thêm cột thì thêm dòng ở đây (có kiểm thử). */
export const TEST_EXPORT_KEYS: Record<string, string> = {
  code: 'code',
  student: 'student_name',
  parent: 'parent_name',
  status: 'status',
  time: 'scheduled_at',
  subject: 'subject',
  mode: 'mode',
  owner: 'owner',
  score: 'score',
  grader: 'grader',
  level: 'level',
  test_branch: 'test_branch',
  creator: 'created_by',
  opportunity: 'opportunity',
  branch: 'branch',
  created_branch: 'created_branch',
  exam: 'exam_name',
  suggested_level: 'suggested_level',
  suggested_framework: 'suggested_framework',
  opp_stage: 'opp_stage',
  opp_substage: 'opp_substage',
  grade: 'grade',
  room: 'room',
  birth_year: 'student_birth_year',
  created: 'created_at',
  cancel_reason: 'cancel_reason',
};

export function buildTestConfig(
  catalogs: LeadCatalogs,
  access: AccessView,
  people: { value: string; label: string }[],
  /** Phòng cho ô lọc «Phòng» (máy chủ lọc theo `room_id`); trống thì không hiện ô lọc. */
  rooms: { value: string; label: string }[] = [],
): ListConfig<TestRow> {
  const name = (catalog: string, code: string) => catalogs.name(catalog, code) ?? code;
  const optionalName = (catalog: string, code: string | null) =>
    code ? name(catalog, code) : <span className="text-fg-muted">—</span>;
  return {
    screenCode: TEST_SCREEN_CODE,
    title: 'Phiếu Test',
    searchPlaceholder: 'Tìm tên, SĐT, mã (cả mã cũ)…',
    // Tám cột đầu hiện mặc định (F-26-05); các cột sau bật ở nút «Cột».
    columns: [
      // Soi UX TS dòng 42: mã PKT bấm được như tên học sinh.
      {
        key: 'code',
        label: 'Mã PKT',
        locked: true,
        render: (r) => (
          <FromLink to={`/crm/phieu-kiem-tra/${r.id}`} className="text-link hover:underline">
            <Code>{r.code}</Code>
          </FromLink>
        ),
      },
      {
        key: 'student',
        label: 'Học sinh',
        locked: true,
        primary: true,
        render: (r) => (
          <FromLink
            to={`/crm/phieu-kiem-tra/${r.id}`}
            className="font-medium text-link hover:underline"
          >
            {r.student_name}
          </FromLink>
        ),
      },
      // Soi UX TS dòng 42: sale gọi nhắc test cần biết phụ huynh mà không phải mở từng phiếu.
      {
        key: 'parent',
        label: 'Phụ huynh',
        render: (r) => (
          <span className="flex flex-col">
            <span>{r.parent_name}</span>
            {r.parent_phone && (
              <span className="tabular text-caption text-fg-muted">
                {formatPhone(r.parent_phone)}
              </span>
            )}
          </span>
        ),
      },
      {
        key: 'status',
        label: 'Trạng thái',
        render: (r) => <Tag tone={TEST_TONE[r.status_code]}>{STATUS_LABEL[r.status_code]}</Tag>,
      },
      {
        key: 'time',
        label: 'Ngày giờ test',
        sortable: true,
        render: (r) => <span className="tabular">{formatDateTimeWeekday(r.scheduled_at)}</span>,
      },
      { key: 'subject', label: 'Môn', render: (r) => name('SUBJECT', r.subject_code) },
      {
        key: 'mode',
        label: 'Hình thức',
        // Soi UX TS dòng 42: nhường chỗ mặc định cho cột Phụ huynh (sale gọi nhắc test); bật lại ở nút Cột.
        defaultVisible: false,
        render: (r) => name('TEST_MODE', r.mode_code),
      },
      { key: 'owner', label: 'Người phụ trách', render: (r) => r.owner_name ?? '' },
      {
        key: 'score',
        label: 'Điểm',
        render: (r) =>
          r.score === null ? (
            <span className="text-fg-muted">—</span>
          ) : (
            <span className="tabular">{formatNumber(r.score)}</span>
          ),
      },
      {
        key: 'grader',
        label: 'GV chấm',
        defaultVisible: false,
        render: (r) => r.grader_name ?? <span className="text-fg-muted">—</span>,
      },
      {
        key: 'level',
        label: 'Cấp độ',
        defaultVisible: false,
        render: (r) => name('TEST_LEVEL', r.level_code),
      },
      {
        key: 'test_branch',
        label: 'Cơ sở test',
        defaultVisible: false,
        render: (r) => r.test_branch_code,
      },
      {
        key: 'creator',
        label: 'Người tạo',
        defaultVisible: false,
        render: (r) => r.created_by_name ?? '',
      },
      {
        key: 'opportunity',
        label: 'Cơ hội gốc',
        defaultVisible: false,
        render: (r) => (
          <FromLink to={`/crm/co-hoi/${r.opportunity_id}`} className="text-link hover:underline">
            {r.opportunity_code}
          </FromLink>
        ),
      },
      // `branch_code` là cơ sở của cơ hội (`branch_id`), không phải cơ sở tạo phiếu (`created_branch_id`).
      {
        key: 'branch',
        label: 'Cơ sở cơ hội',
        defaultVisible: false,
        render: (r) => r.branch_code,
      },
      {
        key: 'created_branch',
        label: 'Cơ sở tạo phiếu',
        defaultVisible: false,
        render: (r) => r.created_branch_code,
      },
      {
        key: 'exam',
        label: 'Đề test',
        defaultVisible: false,
        render: (r) => r.exam_name ?? <span className="text-fg-muted">—</span>,
      },
      {
        key: 'suggested_level',
        label: 'Trình độ đề xuất',
        defaultVisible: false,
        render: (r) => optionalName('LEVEL', r.suggested_level_code),
      },
      {
        key: 'suggested_framework',
        label: 'Phân loại đề xuất',
        defaultVisible: false,
        render: (r) => optionalName('FRAMEWORK_LEVEL', r.suggested_framework_code),
      },
      {
        key: 'opp_stage',
        label: 'Stage cơ hội',
        defaultVisible: false,
        render: (r) => name('OPP_STAGE', r.opportunity_stage_code),
      },
      {
        key: 'opp_substage',
        label: 'Sub-stage cơ hội',
        defaultVisible: false,
        render: (r) => optionalName('OPP_SUBSTAGE', r.opportunity_substage_code),
      },
      {
        key: 'grade',
        label: 'Khối',
        defaultVisible: false,
        render: (r) => name('GRADE', r.grade_code),
      },
      {
        key: 'room',
        label: 'Phòng',
        defaultVisible: false,
        render: (r) => r.room_name ?? <span className="text-fg-muted">—</span>,
      },
      {
        key: 'birth_year',
        label: 'Năm sinh',
        defaultVisible: false,
        render: (r) =>
          r.student_birth_year === null ? (
            <span className="text-fg-muted">—</span>
          ) : (
            <span className="tabular">{r.student_birth_year}</span>
          ),
      },
      {
        key: 'created',
        label: 'Ngày tạo',
        defaultVisible: false,
        render: (r) => <span className="tabular">{formatDateTime(r.created_at)}</span>,
      },
      {
        key: 'cancel_reason',
        label: 'Lý do huỷ',
        defaultVisible: false,
        render: (r) => optionalName('TEST_CANCEL_REASON', r.cancel_reason_code),
      },
    ],
    quickGroups: [
      {
        key: 'mine',
        label: 'Của tôi',
        options: [
          { value: 'creator', label: 'Tôi tạo' },
          { value: 'owner', label: 'Tôi phụ trách' },
          { value: 'grader', label: 'Tôi chấm bài' },
        ],
      },
      {
        key: 'when',
        label: 'Thời gian',
        options: [
          { value: 'overdue', label: 'Quá giờ', hint: 'phiếu Nháp đã quá giờ test, chưa bắt đầu' },
          { value: 'today', label: 'Hôm nay' },
          { value: 'upcoming', label: 'Sắp tới', hint: 'từ ngày mai trở đi' },
        ],
      },
      {
        key: 'status',
        label: 'Trạng thái',
        options: [
          { value: 'draft', label: STATUS_LABEL.DRAFT },
          { value: 'testing', label: STATUS_LABEL.TESTING },
          { value: 'review', label: STATUS_LABEL.TEACHER_REVIEW },
          { value: 'done', label: STATUS_LABEL.COMPLETED },
          { value: 'cancelled', label: STATUS_LABEL.CANCELLED },
        ],
      },
    ],
    filterFields: [
      {
        key: 'status',
        label: 'Trạng thái',
        type: 'multi',
        options: TEST_STATUSES.map((code) => ({ value: code, label: STATUS_LABEL[code] })),
      },
      { key: 'subject', label: 'Môn', type: 'multi', options: catalogs.options('SUBJECT') },
      { key: 'mode', label: 'Hình thức', type: 'multi', options: catalogs.options('TEST_MODE') },
      { key: 'level', label: 'Cấp độ', type: 'multi', options: catalogs.options('TEST_LEVEL') },
      { key: 'grade', label: 'Khối', type: 'multi', options: catalogs.options('GRADE') },
      ...(access.seesAllBranches
        ? [
            {
              key: 'test_branch',
              label: 'Cơ sở test',
              type: 'select' as const,
              ops: ['eq' as const],
              options: access.teachingBranches.map((b) => ({
                value: b.id,
                label: `${b.code} ${b.name}`,
              })),
            },
            {
              key: 'branch',
              label: 'Cơ sở cơ hội',
              type: 'select' as const,
              ops: ['eq' as const],
              options: access.teachingBranches.map((b) => ({
                value: b.id,
                label: `${b.code} ${b.name}`,
              })),
            },
            {
              key: 'created_branch',
              label: 'Cơ sở tạo phiếu',
              type: 'select' as const,
              ops: ['eq' as const],
              options: access.teachingBranches.map((b) => ({
                value: b.id,
                label: `${b.code} ${b.name}`,
              })),
            },
          ]
        : []),
      ...(rooms.length > 0
        ? [
            {
              key: 'room',
              label: 'Phòng',
              type: 'select' as const,
              ops: ['eq' as const],
              options: rooms,
            },
          ]
        : []),
      { key: 'owner', label: 'Người phụ trách', type: 'select', ops: ['eq'], options: people },
      { key: 'grader', label: 'GV chấm', type: 'select', ops: ['eq'], options: people },
      { key: 'creator', label: 'Người tạo', type: 'select', ops: ['eq'], options: people },
      { key: 'exam', label: 'Đề test', type: 'text' },
      {
        key: 'suggested_level',
        label: 'Trình độ đề xuất',
        type: 'multi',
        options: catalogs.options('LEVEL'),
      },
      {
        key: 'suggested_framework',
        label: 'Phân loại đề xuất',
        type: 'multi',
        options: catalogs.options('FRAMEWORK_LEVEL'),
      },
      {
        key: 'cancel_reason',
        label: 'Lý do huỷ',
        type: 'multi',
        options: catalogs.options('TEST_CANCEL_REASON'),
      },
      {
        key: 'opp_stage',
        label: 'Stage cơ hội',
        type: 'multi',
        options: catalogs.options('OPP_STAGE'),
      },
      {
        key: 'opp_substage',
        label: 'Sub-stage cơ hội',
        type: 'multi',
        options: catalogs.options('OPP_SUBSTAGE'),
      },
      { key: 'time', label: 'Ngày giờ test', type: 'date' },
      { key: 'created', label: 'Ngày tạo', type: 'date' },
    ],
    groupFields: [
      { key: 'status', label: 'Trạng thái', value: (r) => r.status_code },
      { key: 'subject', label: 'Môn', value: (r) => r.subject_code },
      { key: 'mode', label: 'Hình thức', value: (r) => r.mode_code },
      { key: 'level', label: 'Cấp độ', value: (r) => r.level_code },
      { key: 'owner', label: 'Người phụ trách', value: (r) => r.owner_id },
      { key: 'grader', label: 'GV chấm', value: (r) => r.grader_id ?? '' },
      { key: 'test_branch', label: 'Cơ sở test', value: (r) => r.test_branch_code },
      // Mig 773: nhóm đếm ở máy chủ (student_test_group_counts); `value` chỉ để khuôn chung biết khoá của dòng.
      { key: 'grade', label: 'Khối', value: (r) => r.grade_code },
      { key: 'branch', label: 'Cơ sở cơ hội', value: (r) => r.branch_code },
      { key: 'created_branch', label: 'Cơ sở tạo phiếu', value: (r) => r.created_branch_code },
      { key: 'room', label: 'Phòng', value: (r) => r.room_id ?? '' },
      { key: 'creator', label: 'Người tạo', value: (r) => r.created_by_name ?? '' },
      { key: 'exam', label: 'Đề test', value: (r) => r.exam_name ?? '' },
      {
        key: 'suggested_level',
        label: 'Trình độ đề xuất',
        value: (r) => r.suggested_level_code ?? '',
      },
      {
        key: 'suggested_framework',
        label: 'Phân loại đề xuất',
        value: (r) => r.suggested_framework_code ?? '',
      },
      { key: 'cancel_reason', label: 'Lý do huỷ', value: (r) => r.cancel_reason_code ?? '' },
      { key: 'opp_stage', label: 'Stage cơ hội', value: (r) => r.opportunity_stage_code },
      {
        key: 'opp_substage',
        label: 'Sub-stage cơ hội',
        value: (r) => r.opportunity_substage_code ?? '',
      },
      // Mig 899: có ô chọn mức Ngày, Tuần, Tháng, Quý, Năm như Lead và Cơ hội (mức Tuần thay trường «Tuần test» cũ).
      { key: 'test_at', label: 'Ngày test', dateLevel: true, value: () => '' },
      { key: 'created_at', label: 'Ngày tạo', dateLevel: true, value: () => '' },
    ],
    dateFields: [
      { key: 'time', label: 'Ngày giờ test' },
      { key: 'created', label: 'Ngày tạo' },
    ],
    views: ['list', 'kanban', 'calendar'],
  };
}
