// Cấu hình màn Lead cho khuôn danh sách K1: cột, lọc nhanh, trường lọc nâng cao, trường nhóm (TS-01).
// Mọi lọc, nhóm làm ở máy chủ nên cấu hình không có hàm `test`/`value` chạy ở trình duyệt.
import { staffFilterFields, type StaffFilterOptions } from '../../features/assign/useRecordStaff';
import { formatDate } from '../../lib/format';
import type { AccessView } from '../../nav/access';
import { Code, Tag } from '../../ui/Data';
import type { ListConfig, ListState } from '../../list/types';
import { appointmentTag, codeAndName, formatPhone } from './leadFormat';
import { leadOppGroupFields } from './leadGroupFields';
import type { LeadRow } from './leadTypes';
import { narrowSourceFilter, type LeadCatalogs } from './useCatalogs';
import { FromLink } from '../../layout/FromLink';

export const LEAD_SCREEN_CODE = 'TS-01';

/** Trạng thái ban đầu: chưa lọc, chưa nhóm, ô Ngày dùng "Ngày tạo". */
export const EMPTY_LEAD_STATE: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: [],
  columns: [],
  dateField: 'created',
  datePreset: '',
};

/** Cột trên bảng → khoá trong kết quả `export_leads`. Thêm cột thì thêm dòng ở đây (có kiểm thử). */
export const LEAD_EXPORT_KEYS: Record<string, string> = {
  code: 'code',
  parent: 'parent_name',
  phone: 'parent_phone',
  student: 'student_name',
  source_type: 'source_type',
  source: 'source',
  medium: 'channel',
  study_mode: 'study_mode',
  stage: 'stage',
  reason: 'cancel_reason',
  substage: 'substage',
  owner: 'owner',
  branch: 'branch',
  next: 'next_appointment_at',
  created: 'created_at',
  birth_year: 'student_birth_year',
  school: 'school',
  need: 'need',
  campaign: 'campaign',
  supporter: 'supporter',
};

export function buildLeadConfig(
  catalogs: LeadCatalogs,
  access: AccessView,
  options: {
    trash?: boolean;
    importBatches?: { value: string; label: string }[] | undefined;
    staff?: StaffFilterOptions | undefined;
  } = {},
): ListConfig<LeadRow> {
  const stageLabel = (code: string) => codeAndName(code, catalogs.name('LEAD_STAGE', code));
  const withCode = (catalog: string) =>
    catalogs.options(catalog).map((o) => ({ value: o.value, label: `${o.value} ${o.label}` }));
  const now = new Date();
  return {
    screenCode: LEAD_SCREEN_CODE,
    title: 'Lead',
    searchPlaceholder: 'Tìm tên, SĐT, mã (cả mã cũ)…',
    columns: [
      {
        key: 'code',
        label: 'Mã',
        locked: true,
        // Soi UX TS-01 dòng 2: bật nhiều cột thì bảng cuộn ngang, cột Mã ghim trái (cách ghim cột của #1853).
        pinned: true,
        sortable: true,
        render: (r) => <Code>{r.code}</Code>,
      },
      {
        key: 'parent',
        label: 'Phụ huynh',
        locked: true,
        primary: true,
        sortable: true,
        render: (r) => (
          <FromLink to={`/crm/lead/${r.id}`} className="font-medium text-link hover:underline">
            {r.parent_name}
          </FromLink>
        ),
      },
      // Rà dữ liệu thật 23/12: SĐT không gãy dòng.
      {
        key: 'phone',
        label: 'SĐT',
        render: (r) => (
          <span className="whitespace-nowrap tabular">{formatPhone(r.parent_phone)}</span>
        ),
      },
      {
        key: 'student',
        label: 'Học sinh',
        render: (r) => r.student_name ?? <span className="text-fg-muted">—</span>,
      },
      {
        key: 'source_type',
        defaultVisible: false,
        label: 'Source',
        render: (r) => catalogs.name('SOURCE_TYPE', r.source_type_code) ?? r.source_type_code,
      },
      {
        key: 'source',
        label: 'Channel',
        // Kiểm staging 23/12 (TS dòng 2): «Facebook / Ads» gãy hai dòng ở bộ cột mặc định; tên kênh ngắn, giữ một dòng.
        render: (r) => (
          <span className="whitespace-nowrap">
            {catalogs.name('SOURCE', r.source_code) ?? r.source_code}
          </span>
        ),
      },
      {
        key: 'medium',
        defaultVisible: false,
        label: 'Medium',
        render: (r) =>
          r.channel_code ? (
            (catalogs.name('SOURCE_CHANNEL', r.channel_code) ?? r.channel_code)
          ) : (
            <span className="text-fg-muted">—</span>
          ),
      },
      {
        key: 'study_mode',
        defaultVisible: false,
        label: 'Hình thức học',
        render: (r) =>
          r.study_mode_code ? (
            (catalogs.name('STUDY_MODE', r.study_mode_code) ?? r.study_mode_code)
          ) : (
            <span className="text-fg-muted">—</span>
          ),
      },
      {
        key: 'stage',
        label: 'Stage',
        sortable: true,
        render: (r) =>
          r.record_status === 'DA_GOP' ? (
            <Tag>Đã gộp</Tag>
          ) : r.record_status === 'DA_HUY' ? (
            <Tag tone="danger">Đã huỷ</Tag>
          ) : (
            <Tag>{stageLabel(r.stage_code)}</Tag>
          ),
      },
      // Chỉ có khi đang xem «Thùng rác»: vì sao lead nằm ở đó.
      ...(options.trash
        ? [
            {
              key: 'reason',
              label: 'Lý do',
              render: (r: LeadRow) =>
                r.record_status === 'DA_GOP'
                  ? `Đã gộp vào ${r.merged_into_code ?? ''}`
                  : (r.cancel_reason ?? ''),
            },
          ]
        : []),
      {
        key: 'substage',
        defaultVisible: false,
        label: 'Sub-stage',
        render: (r) =>
          r.record_status === 'DA_GOP' ? (
            r.merged_into_code ? (
              `vào ${r.merged_into_code}`
            ) : (
              <span className="text-fg-muted">—</span>
            )
          ) : r.substage_code ? (
            codeAndName(r.substage_code, catalogs.name('LEAD_SUBSTAGE', r.substage_code))
          ) : (
            <span className="text-fg-muted">—</span>
          ),
      },
      { key: 'owner', label: 'Sale phụ trách', render: (r) => r.owner_name ?? '' },
      { key: 'branch', defaultVisible: false, label: 'Cơ sở', render: (r) => r.branch_code },
      {
        key: 'next',
        label: 'Lịch hẹn kế tiếp',
        sortable: true,
        render: (r) => {
          if (r.record_status === 'DA_GOP') return <span className="text-fg-muted">—</span>;
          const tag = appointmentTag(r.next_appointment_at, now);
          return (
            <Tag tone={tag.tone} dot>
              {tag.label}
            </Tag>
          );
        },
      },
      {
        key: 'created',
        defaultVisible: false,
        label: 'Ngày tạo',
        numeric: true,
        sortable: true,
        render: (r) => formatDate(r.created_at),
      },
      {
        key: 'birth_year',
        label: 'Năm sinh',
        defaultVisible: false,
        render: (r) => r.student_birth_year ?? <span className="text-fg-muted">—</span>,
      },
      {
        key: 'school',
        label: 'Trường',
        defaultVisible: false,
        render: (r) => r.school ?? <span className="text-fg-muted">—</span>,
      },
      {
        key: 'need',
        label: 'Nhu cầu',
        defaultVisible: false,
        render: (r) => r.need ?? <span className="text-fg-muted">—</span>,
      },
      {
        key: 'campaign',
        label: 'Campaign',
        defaultVisible: false,
        render: (r) => r.campaign_name ?? <span className="text-fg-muted">—</span>,
      },
      {
        key: 'supporter',
        label: 'Sale hỗ trợ',
        defaultVisible: false,
        render: (r) => r.supporter_name ?? <span className="text-fg-muted">—</span>,
      },
    ],
    quickGroups: [
      { key: 'mine', label: 'Của tôi', options: [{ value: 'owner', label: 'Tôi phụ trách' }] },
      // Soi UX 22/12 (TS-L5 dòng 7): «lead C1 của tôi» từ 8 bấm qua Lọc nâng cao còn 2 bấm.
      { key: 'stage', label: 'Stage', options: withCode('LEAD_STAGE') },
      // Soi UX 22/12 (TS-01 dòng 7, phần còn lại): Lọc nhanh «Sale phụ trách» như điều kiện Sale phụ trách của Lọc nâng cao.
      { key: 'owner', label: 'Sale phụ trách', options: options.staff?.owners ?? [] },
      {
        key: 'appt',
        label: 'Lịch hẹn',
        options: [
          { value: 'overdue', label: 'Quá hạn', hint: 'lịch hẹn kế tiếp trước đầu ngày hôm nay' },
          { value: 'today', label: 'Hôm nay' },
          { value: 'upcoming', label: 'Sắp tới', hint: 'từ ngày mai trở đi' },
          { value: 'none', label: 'Chưa có lịch hẹn' },
        ],
      },
      {
        key: 'status',
        label: 'Trạng thái bản ghi',
        // Soi UX TS dòng 10: tick cả hai thì không rõ kết quả (Thùng rác đã gồm Đã gộp). Chỉ chọn một: không chọn là lead Đang dùng.
        single: true,
        options: [
          { value: 'active', label: 'Chỉ lead đang dùng', hint: 'như khi không chọn gì' },
          {
            value: 'merged',
            label: 'Gồm cả lead đã gộp',
            hint: 'lead đã gộp chỉ xem, không sửa được',
          },
          { value: 'trash', label: 'Chỉ Thùng rác', hint: 'chỉ lead Đã gộp và Đã huỷ' },
        ],
      },
    ],
    filterFields: [
      { key: 'stage', label: 'Stage', type: 'multi', options: withCode('LEAD_STAGE') },
      { key: 'substage', label: 'Sub-stage', type: 'multi', options: withCode('LEAD_SUBSTAGE') },
      ...staffFilterFields<LeadRow>(options.staff),
      {
        key: 'source_type',
        label: 'Source',
        type: 'multi',
        options: catalogs.options('SOURCE_TYPE'),
      },
      {
        key: 'source',
        label: 'Channel',
        type: 'multi',
        options: catalogs.options('SOURCE'),
        narrow: (conditions) =>
          narrowSourceFilter(catalogs, catalogs.options('SOURCE'), conditions, 'source'),
      },
      {
        key: 'channel',
        label: 'Medium',
        type: 'multi',
        // Q-127: bộ lọc liệt kê cả kênh đã Ngừng, kèm nhãn (ngừng), để lọc dữ liệu cũ.
        options: catalogs.filterOptions('SOURCE_CHANNEL'),
        narrow: (conditions) =>
          narrowSourceFilter(
            catalogs,
            catalogs.filterOptions('SOURCE_CHANNEL'),
            conditions,
            'channel',
          ),
      },
      {
        key: 'study_mode',
        label: 'Hình thức học',
        type: 'multi',
        options: catalogs.options('STUDY_MODE'),
      },
      {
        key: 'campaign',
        label: 'Campaign',
        type: 'select',
        ops: ['eq'],
        options: catalogs.campaigns,
      },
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
      // Chỉ hiện khi đã có lần nhập từ file.
      ...(options.importBatches?.length
        ? [
            {
              key: 'import_batch',
              label: 'Lần nhập',
              type: 'select' as const,
              ops: ['eq' as const],
              options: options.importBatches,
            },
          ]
        : []),
      { key: 'created', label: 'Ngày tạo', type: 'date' },
    ],
    groupFields: leadOppGroupFields<LeadRow>(),
    dateFields: [{ key: 'created', label: 'Ngày tạo' }],
    views: ['list', 'kanban'],
  };
}
