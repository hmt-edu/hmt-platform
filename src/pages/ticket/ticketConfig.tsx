// Cấu hình danh sách ticket cho khuôn K03: CS-01 (canvas CSN-01). Cột và chữ theo canvas CSN01 (mã, tiêu đề, loại, người gửi, nhóm con, cơ sở, mức độ,
// người phụ trách, trạng thái, hạn). Lọc nhanh: Loại, Hạn (Quá hạn, Sắp quá hạn, Chờ đóng), Trạng thái, Của tôi. Lọc, sắp xếp, phân trang làm ở máy chủ.
import { formatDateTime } from '../../lib/format';
import type { AccessView } from '../../nav/access';
import { FromLink } from '../../layout/FromLink';
import { Tag, type TagTone } from '../../ui/Data';
import type { ListConfig } from '../../list/types';
import type { LeadCatalogs } from '../lead/useCatalogs';
import type { TicketRow } from './ticketTypes';

export const TICKET_SCREEN_CODE = 'CS-01';

const MUTED = <span className="text-fg-muted">—</span>;

export const TYPE_LABEL: Record<string, string> = {
  DN: 'Đề nghị',
  KN: 'Khiếu nại',
  GV: 'Ticket giáo viên',
};

const STATUS_TONE: Record<string, TagTone> = {
  MOI: 'info',
  DA_GIAO: 'info',
  DANG_XU_LY: 'warning',
  CHO_THONG_TIN: 'neutral',
  DA_XU_LY: 'success',
  DA_DONG: 'neutral',
  DA_HUY: 'neutral',
};
export const ticketStatusTone = (code: string): TagTone => STATUS_TONE[code] ?? 'neutral';

const PRIORITY_TONE: Record<string, TagTone> = {
  KHAN: 'danger',
  CAO: 'warning',
  THUONG: 'neutral',
  THAP: 'neutral',
};

/** Cột «Hạn» (canvas CSN-01): Quá hạn, Sắp quá hạn, Chờ đóng, Trong hạn; ticket đã xử lý, đóng, huỷ không tính hạn. */
function slaCell(status: string, sla: string) {
  if (['DA_XU_LY', 'DA_DONG', 'DA_HUY'].includes(status) && sla !== 'CHO_DONG') return MUTED;
  if (sla === 'QUA_HAN') return <Tag tone="danger">Quá hạn</Tag>;
  if (sla === 'SAP_QUA_HAN') return <Tag tone="warning">Sắp quá hạn</Tag>;
  if (sla === 'CHO_DONG') return <Tag tone="warning">Chờ đóng</Tag>;
  return <Tag tone="success">Trong hạn</Tag>;
}

/** Chữ một dòng, dài thì «…», rê chuột thấy đủ (cột tên trong bảng ticket). */
function OneLine({ text }: { text: string }) {
  return (
    <span className="block max-w-40 truncate" title={text}>
      {text}
    </span>
  );
}

export function groupCell(group: string | null | undefined, category: string | null | undefined) {
  const parts = [group, category].filter((x): x is string => Boolean(x));
  if (parts.length === 0) return MUTED;
  return parts[0] === parts[1] ? parts[0] : parts.join(' · ');
}

export function buildTicketConfig(
  catalogs: LeadCatalogs,
  access: AccessView,
): ListConfig<TicketRow> {
  const statusOptions = catalogs.filterOptions('TICKET_STATUS');
  const priorityOptions = catalogs.filterOptions('TICKET_PRIORITY');
  const nameOf = (catalog: string, code: string) =>
    catalogs.filterOptions(catalog).find((o) => o.value === code)?.label ?? code;
  return {
    screenCode: TICKET_SCREEN_CODE,
    title: 'Tất cả ticket',
    searchPlaceholder: 'Tìm mã hoặc tiêu đề ticket…',
    columns: [
      {
        key: 'code',
        label: 'Mã',
        locked: true,
        primary: true,
        // Soi UX CSKH 22/12 dòng 6, 40: mã là liên kết (bàn phím Tab tới, Enter mở) và không bẻ dòng.
        render: (r) => (
          <FromLink
            to={`/crm/ticket/${r.id}`}
            className="font-medium whitespace-nowrap text-link hover:underline"
          >
            {r.code}
          </FromLink>
        ),
      },
      // Soi UX CSKH dòng 6: Tiêu đề, Nhóm · Nhóm con một dòng (cắt «…», rê chuột hiện đủ) để một màn thấy nhiều ticket hơn.
      {
        key: 'title',
        label: 'Tiêu đề',
        render: (r) => (
          <span className="block max-w-64 truncate" title={r.title}>
            {r.title}
          </span>
        ),
      },
      {
        key: 'type',
        label: 'Loại',
        // Soi UX chat-soi (23/12): «Ticket giáo viên» một dòng, không gãy giữa chữ.
        render: (r) => (
          <span className="whitespace-nowrap">{TYPE_LABEL[r.ticket_type] ?? r.ticket_type}</span>
        ),
      },
      // Canvas CSN-01: một cột «Nhóm · Nhóm con»; nhóm con trùng tên nhóm (hoặc thiếu một vế) thì chỉ hiện một vế.
      {
        key: 'group',
        label: 'Nhóm · Nhóm con',
        render: (r) => {
          const text = groupCell(r.group_name, r.category_name);
          return typeof text === 'string' ? (
            <span className="block max-w-48 truncate" title={text}>
              {text}
            </span>
          ) : (
            text
          );
        },
      },
      // Soi UX CSKH dòng 6 (kiểm staging 23/12): tên học sinh, người xử lý dài thì cắt «…» (rê thấy đủ), không bẻ 2–3 dòng làm dòng cao.
      {
        key: 'student',
        label: 'Học sinh',
        render: (r) => (r.student_name ? <OneLine text={r.student_name} /> : MUTED),
      },
      {
        key: 'priority',
        label: 'Mức độ',
        render: (r) => (
          <Tag tone={PRIORITY_TONE[r.priority_code] ?? 'neutral'}>
            {nameOf('TICKET_PRIORITY', r.priority_code)}
          </Tag>
        ),
      },
      {
        key: 'status',
        label: 'Trạng thái',
        render: (r) => (
          <Tag tone={ticketStatusTone(r.status_code)} dot>
            {nameOf('TICKET_STATUS', r.status_code)}
          </Tag>
        ),
      },
      {
        key: 'assignee',
        label: 'Người xử lý',
        render: (r) => <OneLine text={r.assignee_name ?? 'Chưa giao'} />,
      },
      // Canvas CSN-01: cột «Hạn» chỉ hiện tình trạng hạn (không gộp ngày); ngày hạn ở cột riêng «Hạn xử lý» (ẩn mặc định).
      {
        key: 'sla',
        label: 'Hạn',
        render: (r) => slaCell(r.status_code, r.sla_state),
      },
      // Kiểm staging 23/12: bật cột này thì đứng cạnh «Hạn» với tên gần trùng; tên nói rõ đây là ngày giờ.
      {
        key: 'due',
        label: 'Ngày giờ hạn',
        defaultVisible: false,
        // Soi UX CSKH dòng 6: ngày giờ một dòng («24/12/2026 14:57»), không gãy giữa ngày và giờ.
        render: (r) => (
          <span className="whitespace-nowrap">{formatDateTime(r.resolve_due_at)}</span>
        ),
      },
      {
        key: 'sender',
        label: 'Người gửi',
        defaultVisible: false,
        render: (r) => r.sender_name ?? MUTED,
      },
      // Soi UX CS-01: người xem nhiều cơ sở cần biết ticket của cơ sở nào nên cột hiện mặc định; người một cơ sở thì ẩn.
      {
        key: 'branch',
        label: 'Cơ sở',
        defaultVisible: access.seesAllBranches,
        render: (r) => r.branch_code,
      },
      { key: 'created', label: 'Tạo lúc', render: (r) => formatDateTime(r.created_at) },
    ],
    quickGroups: [
      {
        key: 'type',
        label: 'Loại',
        options: [
          { value: 'DN', label: 'Đề nghị' },
          { value: 'KN', label: 'Khiếu nại' },
          { value: 'GV', label: 'Giáo viên' },
        ],
      },
      // Lọc theo tình trạng hạn (cột «Hạn»), không theo ngày: cùng tên với cột.
      {
        key: 'sla',
        label: 'Hạn',
        options: [
          { value: 'QUA_HAN', label: 'Quá hạn' },
          { value: 'SAP_QUA_HAN', label: 'Sắp quá hạn' },
          { value: 'CHO_DONG', label: 'Chờ đóng' },
        ],
      },
      { key: 'status', label: 'Trạng thái', options: statusOptions },
      { key: 'mine', label: 'Của tôi', options: [{ value: 'mine', label: 'Ticket của tôi' }] },
    ],
    filterFields: [
      { key: 'priority', label: 'Mức độ', type: 'select', ops: ['eq'], options: priorityOptions },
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
    groupFields: [
      { key: 'type', label: 'Loại', value: (r) => r.ticket_type },
      { key: 'group', label: 'Nhóm', value: (r) => r.group_name ?? '' },
      { key: 'priority', label: 'Mức độ', value: (r) => r.priority_code },
      { key: 'status', label: 'Trạng thái', value: (r) => r.status_code },
      { key: 'assignee', label: 'Người xử lý', value: (r) => r.assignee_name ?? '' },
      ...(access.seesAllBranches
        ? [{ key: 'branch', label: 'Cơ sở', value: (r: TicketRow) => r.branch_code }]
        : []),
    ],
    dateFields: [],
    views: ['list', 'kanban'],
  };
}
