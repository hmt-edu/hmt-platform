// Cấu hình màn Cơ hội cho khuôn danh sách K1: cột, lọc nhanh, trường lọc nâng cao, trường nhóm (TS-07).
// Mọi lọc, nhóm làm ở máy chủ nên cấu hình không có hàm `test`/`value` chạy ở trình duyệt.
import { staffFilterFields, type StaffFilterOptions } from '../../features/assign/useRecordStaff';
import { formatDate, formatDateTime } from '../../lib/format';
import type { AccessView } from '../../nav/access';
import { Code, Tag } from '../../ui/Data';
import type { GroupField, ListConfig, ListState } from '../../list/types';
import { appointmentTag, codeAndName, formatPhone } from '../lead/leadFormat';
import { narrowSourceFilter, type LeadCatalogs } from '../lead/useCatalogs';
import { leadOppGroupFields } from '../lead/leadGroupFields';
import { withCode } from '../lead/csv';
import type { ExportRow } from '../lead/leadTypes';
import type { OpportunityRow } from './oppTypes';
import { FromLink } from '../../layout/FromLink';

export const OPP_SCREEN_CODE = 'TS-07';

/** Trạng thái ban đầu: chưa lọc, chưa nhóm, ô Ngày dùng "Ngày tạo". */
export const EMPTY_OPP_STATE: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: [],
  columns: [],
  dateField: 'created',
  datePreset: '',
};

/**
 * Trạng thái khi mở màn Cơ hội (anh Trường 18/12, đợt 7 việc 2): có sẵn chip «Tôi phụ trách», mọi vai trò, bỏ được.
 * Bộ lọc Favorites người dùng đặt làm mặc định thắng (useDefaultFavorite). Mở từ nút «Cơ hội» của một Lead thì không gắn chip.
 */
export const INITIAL_OPP_STATE: ListState = {
  ...EMPTY_OPP_STATE,
  quick: { care: ['active'], mine: ['owner'] },
};

/** Nhãn gắn trên dòng và thẻ của cơ hội đã dừng (khi lọc «Tất cả» hoặc «Dừng chăm sóc»). */
export const LOST_LABEL = 'Dừng chăm sóc';

/**
 * «Chăm sóc» luôn có đúng một lựa chọn (anh Trường 19/12): bỏ chip, xoá hết bộ lọc, hay áp Favorites lưu từ trước (chưa có khoá này)
 * thì về `fallback`: Đang chăm sóc ở màn chung; Tất cả khi mở từ một Lead, để không giấu cơ hội đã dừng của lead đó.
 */
export function withCare(state: ListState, fallback: 'active' | 'all'): ListState {
  if ((state.quick.care ?? []).length > 0) return state;
  return { ...state, quick: { care: [fallback], ...withoutCare(state.quick) } };
}

function withoutCare(quick: ListState['quick']): ListState['quick'] {
  return Object.fromEntries(Object.entries(quick).filter(([key]) => key !== 'care'));
}

/**
 * Câu gợi ý khi lọc, tìm ra 0 cơ hội mà «Chăm sóc» chưa phải «Tất cả»: khách cần tìm có thể đã dừng (hoặc đang) chăm sóc,
 * đừng để người dùng tưởng mất khách (Ra soát, Chat 13:33 19/12).
 */
export function careEmptyHint(state: ListState): string | undefined {
  return careFilter(state).care_status
    ? 'Không thấy? Thử chọn Tất cả ở bộ lọc Chăm sóc.'
    : undefined;
}

/** Lọc nhanh «Chăm sóc» → khoá `care_status` của bốn hàm Cơ hội (mig 897). «Tất cả» thì không gửi khoá. */
export function careFilter(state: ListState): { care_status?: ('active' | 'lost')[] } {
  const picked = state.quick.care ?? [];
  if (picked.includes('lost')) return { care_status: ['lost'] };
  if (picked.includes('active')) return { care_status: ['active'] };
  return {};
}

/** Lọc nhanh «Tạo trực tiếp» → khoá `direct_only` của bốn hàm Cơ hội (lead_id trống, R-CRM-01). */
export function directFilter(state: ListState): { direct_only?: true } {
  return (state.quick.origin ?? []).includes('direct') ? { direct_only: true } : {};
}

/** Tên hiển thị của cơ hội: phụ huynh và học sinh (cơ hội chưa lưu môn, lớp). */
/**
 * Soi UX TS dòng 31: tên Sub-stage thường lặp tên Stage («Đồng ý tham gia test, đã xếp lớp…»).
 * Cột Sub-stage chỉ ghi phần sau tên Stage; trùng hẳn tên Stage thì chỉ ghi mã.
 */
export function substageShort(
  code: string,
  name: string | undefined,
  stageName: string | undefined,
): string {
  if (!name) return code;
  if (stageName && name === stageName) return code;
  if (stageName && name.startsWith(`${stageName}, `))
    return `${code} · ${name.slice(stageName.length + 2)}`;
  return `${code} · ${name}`;
}

export function oppTitle(row: { parent_name: string; student_name: string | null }): string {
  return row.student_name ? `${row.student_name} · ${row.parent_name}` : row.parent_name;
}

/** Mốc thời gian của cơ hội (lọc khoảng ngày và chọn nhanh ở ô «Ngày»). Ngày tạo đứng đầu = mặc định. */
const OPP_DATE_FIELDS = [
  { key: 'created', label: 'Ngày tạo' },
  { key: 'assigned', label: 'Ngày giao' },
  { key: 'updated', label: 'Cập nhật lần cuối' },
  { key: 'stage_changed', label: 'Ngày chuyển giai đoạn' },
  { key: 'last_activity', label: 'Hoạt động gần nhất' },
  { key: 'next', label: 'Lịch hẹn kế tiếp' },
  { key: 'test', label: 'Ngày test' },
  { key: 'order_closed', label: 'Ngày chốt đơn (Sheet cũ)' },
];

/** Năm sinh trong hộp lọc: máy chủ chỉ nhận số, chữ thì trước đây bị bỏ qua mà không báo (Ra soát V1, 19/12). */
function yearError(value: string): string | undefined {
  return /^[0-9]{4}$/.test(value) ? undefined : 'Nhập năm đủ bốn chữ số, ví dụ 2012.';
}

/** Trường nhóm riêng của Cơ hội (mig 893); máy chủ đếm nên `value` chỉ để khuôn biết khoá. */
const OPP_EXTRA_GROUP_FIELDS: GroupField<OpportunityRow>[] = [
  { key: 'self_rating', label: 'Học lực', value: () => '' },
  { key: 'skip_reason', label: 'Lý do bỏ qua test', value: () => '' },
  { key: 'origin', label: 'Cách tạo', value: () => '' },
  { key: 'info_missing', label: 'Thiếu thông tin học sinh', value: () => '' },
  { key: 'test_status', label: 'Trạng thái phiếu test', value: () => '' },
  { key: 'test_level', label: 'Trình độ đề xuất', value: () => '' },
  // Mig 897.
  { key: 'care_status', label: 'Chăm sóc', value: () => '' },
  { key: 'stop_reason_group', label: 'Nhóm lý do dừng chăm sóc', value: () => '' },
  { key: 'stop_reason', label: 'Lý do dừng chăm sóc', value: () => '' },
  { key: 'opportunity_kind', label: 'Loại cơ hội', value: () => '' },
  { key: 'assigned_at', label: 'Ngày giao', dateLevel: true, value: () => '' },
  { key: 'updated_at', label: 'Cập nhật lần cuối', dateLevel: true, value: () => '' },
  { key: 'stage_changed_at', label: 'Ngày chuyển giai đoạn', dateLevel: true, value: () => '' },
  { key: 'last_activity_at', label: 'Hoạt động gần nhất', dateLevel: true, value: () => '' },
  { key: 'test_at', label: 'Ngày test', dateLevel: true, value: () => '' },
  {
    key: 'external_order_closed_on',
    label: 'Ngày chốt đơn (Sheet cũ)',
    dateLevel: true,
    value: () => '',
  },
];

/** Cột trên bảng → khoá trong kết quả `export_opportunities`. Thêm cột thì thêm dòng ở đây (có kiểm thử). */
export const OPP_EXPORT_KEYS: Record<string, string> = {
  code: 'code',
  opportunity: 'student_name',
  parent: 'parent_name',
  phone: 'parent_phone',
  study_mode: 'study_mode',
  stage: 'stage',
  substage: 'substage',
  source_type: 'source_type',
  source: 'source',
  medium: 'channel',
  owner: 'owner',
  branch: 'branch',
  next: 'next_appointment_at',
  created: 'created_at',
  assigned: 'assigned_at',
  stage_changed: 'stage_changed_at',
  last_activity: 'last_activity_at',
  stop_reason_group: 'stop_reason_group',
  stop_reason: 'stop_reason',
  birth_year: 'student_birth_year',
  school: 'school',
  need: 'need',
  campaign: 'campaign',
  supporter: 'supporter',
  lead: 'lead',
  kind: 'opportunity_kind',
};

/** Chữ của cột «Loại cơ hội», dùng chung cho bảng và file xuất. */
export function opportunityKindLabel(kind: ExportRow[string] | undefined): string {
  return kind === 'RENEW' ? 'Tái khai thác' : 'Mới';
}

/** Một dòng của `export_opportunities` → giá trị các ô trong file, viết như ô tương ứng trên bảng. */
export function oppExportRow(r: ExportRow): ExportRow {
  const at = (value: ExportRow[string] | undefined) => (value ? formatDateTime(String(value)) : '');
  const stage = withCode(r.stage_code, r.stage);
  return {
    ...r,
    // Cơ hội đã gộp hiện «Đã gộp», đã dừng chăm sóc thì kèm nhãn.
    stage:
      r.record_status === 'DA_GOP'
        ? 'Đã gộp'
        : r.care_status === 'lost'
          ? `${stage} (${LOST_LABEL})`
          : stage,
    substage: withCode(r.substage_code, r.substage),
    opportunity_kind: opportunityKindLabel(r.opportunity_kind),
    next_appointment_at: at(r.next_appointment_at),
    created_at: at(r.created_at),
    assigned_at: at(r.assigned_at),
    stage_changed_at: at(r.stage_changed_at),
    last_activity_at: at(r.last_activity_at),
  };
}

export function buildOppConfig(
  catalogs: LeadCatalogs,
  access: AccessView,
  /** Số cơ hội tạo trực tiếp theo bộ lọc đang xem (máy chủ đếm); chưa có thì không ghi số. */
  directTotal?: number,
  staff?: StaffFilterOptions,
): ListConfig<OpportunityRow> {
  const stageLabel = (code: string) => codeAndName(code, catalogs.name('OPP_STAGE', code));
  const withCode = (catalog: string) =>
    catalogs.options(catalog).map((o) => ({ value: o.value, label: `${o.value} ${o.label}` }));
  const now = new Date();
  return {
    screenCode: OPP_SCREEN_CODE,
    title: 'Cơ hội',
    searchPlaceholder: 'Tìm tên, SĐT, mã (cả mã cũ)…',
    columns: [
      { key: 'code', label: 'Mã', locked: true, render: (r) => <Code>{r.code}</Code> },
      {
        key: 'opportunity',
        label: 'Cơ hội',
        locked: true,
        primary: true,
        sortable: true,
        render: (r) => (
          // Soi UX TS dòng 61: «Chưa có học sinh» cùng màu liên kết nhìn như tên một em; chữ thay thế xám nghiêng, vẫn bấm mở được.
          <FromLink
            to={`/crm/co-hoi/${r.id}`}
            className={
              r.student_name
                ? 'font-medium text-link hover:underline'
                : 'text-fg-muted italic hover:underline'
            }
          >
            {r.student_name ?? 'Chưa có học sinh'}
          </FromLink>
        ),
      },
      { key: 'parent', label: 'Phụ huynh', render: (r) => r.parent_name },
      // Rà dữ liệu thật 23/12: SĐT không gãy dòng («0833 336 / 898»).
      {
        key: 'phone',
        label: 'SĐT',
        render: (r) => (
          <span className="whitespace-nowrap tabular">{formatPhone(r.parent_phone)}</span>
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
        render: (r) =>
          r.record_status === 'DA_GOP' ? (
            <Tag>Đã gộp</Tag>
          ) : (
            <span className="inline-flex flex-wrap gap-1">
              <Tag>{stageLabel(r.stage_code)}</Tag>
              {r.care_status === 'lost' && <Tag tone="warning">{LOST_LABEL}</Tag>}
            </span>
          ),
      },
      {
        key: 'substage',
        label: 'Sub-stage',
        render: (r) =>
          r.record_status === 'DA_GOP' ? (
            r.merged_into_code ? (
              `vào ${r.merged_into_code}`
            ) : (
              <span className="text-fg-muted">—</span>
            )
          ) : r.substage_code ? (
            // Rà dữ liệu thật 23/12: Sub-stage dài làm dòng cao gấp đôi; một dòng, rê chuột thấy đủ.
            <span
              className="block max-w-56 truncate"
              title={codeAndName(r.substage_code, catalogs.name('OPP_SUBSTAGE', r.substage_code))}
            >
              {substageShort(
                r.substage_code,
                catalogs.name('OPP_SUBSTAGE', r.substage_code),
                catalogs.name('OPP_STAGE', r.stage_code),
              )}
            </span>
          ) : (
            <span className="text-fg-muted">—</span>
          ),
      },
      {
        key: 'source_type',
        label: 'Source',
        // Soi UX TS dòng 31: nhường chỗ cho Sale phụ trách, Lịch hẹn kế tiếp (vẫn bật được ở nút Cột).
        defaultVisible: false,
        render: (r) => catalogs.name('SOURCE_TYPE', r.source_type_code) ?? r.source_type_code,
      },
      {
        key: 'source',
        label: 'Channel',
        // Soi UX TS dòng 31: nhường chỗ cho Sale phụ trách, Lịch hẹn kế tiếp (vẫn bật được ở nút Cột).
        defaultVisible: false,
        render: (r) => catalogs.name('SOURCE', r.source_code) ?? r.source_code,
      },
      {
        key: 'medium',
        label: 'Medium',
        defaultVisible: false,
        render: (r) =>
          r.channel_code ? (
            (catalogs.name('SOURCE_CHANNEL', r.channel_code) ?? r.channel_code)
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
        label: 'Ngày tạo',
        numeric: true,
        sortable: true,
        render: (r) => formatDate(r.created_at),
      },
      // Ba mốc thời gian: bật ở nút «Cột».
      {
        key: 'assigned',
        label: 'Ngày giao',
        defaultVisible: false,
        numeric: true,
        render: (r) => formatDate(r.assigned_at),
      },
      {
        key: 'stage_changed',
        label: 'Ngày chuyển giai đoạn',
        defaultVisible: false,
        numeric: true,
        render: (r) => formatDate(r.stage_changed_at),
      },
      {
        key: 'last_activity',
        label: 'Hoạt động gần nhất',
        defaultVisible: false,
        numeric: true,
        render: (r) => formatDate(r.last_activity_at),
      },
      {
        key: 'stop_reason_group',
        label: 'Nhóm lý do dừng',
        defaultVisible: false,
        render: (r) => r.stop_reason_group ?? <span className="text-fg-muted">—</span>,
      },
      {
        key: 'stop_reason',
        label: 'Lý do dừng',
        defaultVisible: false,
        render: (r) => r.stop_reason ?? <span className="text-fg-muted">—</span>,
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
      {
        key: 'lead',
        label: 'Lead gốc',
        defaultVisible: false,
        render: (r) => r.lead_code ?? <span className="text-fg-muted">—</span>,
      },
      {
        key: 'kind',
        label: 'Loại cơ hội',
        defaultVisible: false,
        render: (r) => opportunityKindLabel(r.opportunity_kind),
      },
    ],
    quickGroups: [
      {
        key: 'care',
        label: 'Chăm sóc',
        single: true,
        options: [
          { value: 'active', label: 'Đang chăm sóc' },
          { value: 'lost', label: LOST_LABEL },
          { value: 'all', label: 'Tất cả' },
        ],
      },
      {
        key: 'mine',
        label: 'Của tôi',
        options: [
          { value: 'owner', label: 'Tôi phụ trách' },
          { value: 'support', label: 'Tôi hỗ trợ' },
        ],
      },
      // Soi UX 22/12 (TS-L5 dòng 30): «cơ hội L5 của tôi» không phải vào Lọc nâng cao.
      { key: 'stage', label: 'Stage', options: withCode('OPP_STAGE') },
      {
        key: 'origin',
        label: 'Cách tạo',
        options: [
          {
            value: 'direct',
            label: directTotal === undefined ? 'Tạo trực tiếp' : `Tạo trực tiếp (${directTotal})`,
            hint: 'cơ hội không qua lead',
          },
        ],
      },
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
        options: [{ value: 'merged', label: 'Hiện cả cơ hội đã gộp (chỉ xem, không sửa được)' }],
      },
    ],
    filterFields: [
      { key: 'stage', label: 'Stage', type: 'multi', options: withCode('OPP_STAGE') },
      { key: 'substage', label: 'Sub-stage', type: 'multi', options: withCode('OPP_SUBSTAGE') },
      ...staffFilterFields<OpportunityRow>(staff),
      {
        key: 'source_type',
        label: 'Source',
        type: 'multi',
        // Có cả loại «Renew …» (Tái khai thác) và loại đã Ngừng kèm nhãn, để lọc được mọi cơ hội.
        options: catalogs.filterOptions('SOURCE_TYPE'),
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
      // Lọc đủ trường (mig 893, việc 7.2c).
      {
        key: 'origin',
        label: 'Cách tạo',
        type: 'multi',
        options: [
          { value: 'DIRECT', label: 'Tạo trực tiếp' },
          { value: 'LEAD', label: 'Từ lead' },
        ],
      },
      {
        key: 'opportunity_kind',
        label: 'Loại cơ hội',
        type: 'multi',
        options: [
          { value: 'NEW', label: 'Mới' },
          { value: 'RENEW', label: 'Tái khai thác' },
        ],
      },
      {
        key: 'stop_reason_group',
        label: 'Nhóm lý do dừng chăm sóc',
        type: 'multi',
        options: catalogs.filterOptions('OPP_STOP_REASON_GROUP'),
      },
      {
        key: 'stop_reason',
        label: 'Lý do dừng chăm sóc',
        type: 'multi',
        options: catalogs.filterOptions('OPP_STOP_REASON'),
      },
      { key: 'school', label: 'Trường', type: 'text', ops: ['contains'] },
      { key: 'need', label: 'Nhu cầu', type: 'text', ops: ['contains'] },
      { key: 'goal', label: 'Mục tiêu', type: 'text', ops: ['contains'] },
      { key: 'self_rating', label: 'Học lực', type: 'text', ops: ['contains'] },
      {
        key: 'birth_year_from',
        label: 'Năm sinh từ',
        type: 'text',
        ops: ['eq'],
        validate: yearError,
      },
      {
        key: 'birth_year_to',
        label: 'Năm sinh đến',
        type: 'text',
        ops: ['eq'],
        validate: yearError,
      },
      { key: 'birth', label: 'Ngày sinh học sinh', type: 'date' },
      {
        key: 'skip_reason',
        label: 'Lý do bỏ qua test',
        type: 'multi',
        // Gồm cả mục Ngừng (Q-127): dữ liệu nạp cũ mang lý do đã ngừng dùng.
        options: catalogs.filterOptions('TEST_SKIP_REASON'),
      },
      {
        key: 'info_missing',
        label: 'Thiếu thông tin học sinh',
        type: 'select',
        ops: ['eq'],
        options: [
          { value: 'yes', label: 'Có' },
          { value: 'no', label: 'Không' },
        ],
      },
      {
        key: 'test_status',
        label: 'Trạng thái phiếu test',
        type: 'multi',
        options: catalogs.options('TEST_STATUS'),
      },
      {
        key: 'test_level',
        label: 'Trình độ đề xuất',
        type: 'multi',
        options: catalogs.filterOptions('LEVEL'),
      },
      ...OPP_DATE_FIELDS.map((f) => ({ ...f, type: 'date' as const })),
    ],
    groupFields: [...leadOppGroupFields<OpportunityRow>(), ...OPP_EXTRA_GROUP_FIELDS],
    dateFields: OPP_DATE_FIELDS,
    views: ['list', 'kanban'],
  };
}
