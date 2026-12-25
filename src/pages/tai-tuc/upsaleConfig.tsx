// Cấu hình danh sách phiếu tái tục cho khuôn K03: TT-01. Cột (anh Trường chốt 27/11): Phiếu, Học sinh, Phụ huynh, Môn, Lớp, Giờ còn, Hết giờ dự kiến, Phụ trách,
// Liên hệ gần nhất, Giai đoạn, Xử lý; Ghi danh (n), Campaign, Sub-stage ẩn sẵn. Phụ huynh, Môn (của lớp), Liên hệ gần nhất: máy chủ trả từ mig 710. Lọc, sắp xếp, phân trang ở máy chủ.
import { formatDate, formatNumber } from '../../lib/format';
import type { AccessView } from '../../nav/access';
import { Tag, type TagTone } from '../../ui/Data';
import { Button } from '../../ui/Button';
import type { ListConfig } from '../../list/types';
import type { LeadCatalogs } from '../lead/useCatalogs';
import { upsaleEndText, type UpsaleRow } from './upsaleTypes';
import { FromLink } from '../../layout/FromLink';

export const UPSALE_SCREEN_CODE = 'TT-01';

const MUTED = <span className="text-fg-muted">—</span>;

/** Chữ một dòng, dài thì «…», rê chuột thấy đủ (như danh sách ticket #1891). Soi UX CSKH dòng 49: dòng không gãy đôi, cột Xử lý không bị cắt. */
// Chat 21:57 25/12 (TT-01): thu chữ để bảng 11 cột hẹp lại (đo staging: 1393 px, khung 986 ở 1280, 1146 ở 1440); không ẩn cột,
// phần còn tràn thì cuộn ngang, cột Xử lý ghim có nền đặc và bóng mép trái (Data.tsx).
const oneLine = (text: string, width = 'max-w-32') => (
  <span className={`block ${width} truncate`} title={text}>
    {text}
  </span>
);

const STAGE_TONE: Record<string, TagTone> = {
  L1: 'info',
  L2: 'info',
  L3: 'warning',
  L4: 'warning',
  L5: 'neutral',
  L6: 'success',
  L7: 'success',
  L8: 'success',
};
export const upsaleStageTone = (code: string): TagTone => STAGE_TONE[code] ?? 'neutral';

export function buildUpsaleConfig(
  catalogs: LeadCatalogs,
  access: AccessView,
  onAssign: (row: UpsaleRow) => void,
): ListConfig<UpsaleRow> {
  const stageOptions = catalogs.filterOptions('UPSALE_STAGE');
  const canAssign = access.can('UPSALE', 'GIAO_VIEC');
  const config: ListConfig<UpsaleRow> = {
    screenCode: UPSALE_SCREEN_CODE,
    title: 'Tái tục',
    searchPlaceholder: 'Tìm mã phiếu, tên học sinh hoặc mã lớp…',
    columns: [
      {
        key: 'code',
        label: 'Phiếu',
        locked: true,
        primary: true,
        // Soi UX CSKH vòng hai dòng 4: mã là liên kết (Tab tới, Enter mở) và không gãy dòng, như danh sách ticket.
        render: (r) => (
          <FromLink
            to={`/crm/tai-tuc/${r.id}`}
            className="font-medium whitespace-nowrap text-link hover:underline"
          >
            {r.code}
          </FromLink>
        ),
      },
      {
        key: 'student',
        label: 'Học sinh',
        // Tên một dòng «…»; nhãn Rủi ro vắng đứng cạnh, không bị cắt.
        render: (r) => (
          <span className="flex items-center gap-1 whitespace-nowrap">
            {oneLine(r.student_name)}
            {r.risk_flag ? <Tag tone="danger">Rủi ro vắng</Tag> : null}
          </span>
        ),
      },
      {
        key: 'parent',
        label: 'Phụ huynh',
        render: (r) => (r.parent_name ? oneLine(r.parent_name) : MUTED),
      },
      {
        key: 'subject',
        label: 'Môn',
        // Code E 16:53: «Tiếng Anh» gãy hai dòng làm dòng cao 53px; tên môn ngắn nên giữ một dòng.
        render: (r) =>
          r.subject_code ? (
            <span className="whitespace-nowrap">
              {catalogs.name('SUBJECT', r.subject_code) ?? r.subject_code}
            </span>
          ) : (
            MUTED
          ),
      },
      // Mã lớp dài (CS9-2627-TOAN-K09-CB-A-002) một dòng «…», rê thấy đủ.
      { key: 'class', label: 'Lớp', render: (r) => oneLine(r.class_code, 'max-w-40') },
      {
        key: 'hours',
        label: 'Giờ còn',
        // Soi UX TT-01: số giờ kiểu Việt («35,85»), như mọi ô giờ khác.
        render: (r) => (r.hours_left === null ? MUTED : formatNumber(r.hours_left)),
      },
      {
        key: 'end',
        label: 'Hết giờ dự kiến',
        render: (r) => {
          const t = upsaleEndText(r.hours_left, r.expected_end_date, formatDate);
          return t ? <span className="whitespace-nowrap">{t}</span> : MUTED;
        },
      },
      { key: 'owner', label: 'Phụ trách', render: (r) => oneLine(r.owner_name ?? 'chưa giao') },
      {
        key: 'last-contact',
        label: 'Liên hệ gần nhất',
        render: (r) => (r.last_contact ? formatDate(r.last_contact.at) : MUTED),
      },
      {
        key: 'stage',
        label: 'Giai đoạn',
        // Code E 16:53: nhãn dài («L8 Hoàn thành tái tục») đẩy bảng tràn nên cột Xử lý ghim che đuôi; nhãn tối đa 7rem, «…», rê thấy đủ.
        render: (r) => {
          const text =
            `${r.stage_code} ${catalogs.name('UPSALE_STAGE', r.stage_code) ?? ''}`.trim();
          return (
            <span className="whitespace-nowrap">
              <Tag tone={upsaleStageTone(r.stage_code)} dot>
                <span className="block max-w-28 truncate" title={text}>
                  {text}
                </span>
              </Tag>
            </span>
          );
        },
      },
      {
        key: 'enrollments',
        label: 'Ghi danh (n)',
        defaultVisible: false,
        render: (r) => r.enrollment_count,
      },
      {
        key: 'campaign',
        label: 'Campaign',
        defaultVisible: false,
        render: (r) => r.campaign_label ?? MUTED,
      },
      {
        key: 'substage',
        label: 'Sub-stage',
        defaultVisible: false,
        render: (r) =>
          r.substage_code
            ? (catalogs.name('UPSALE_SUBSTAGE', r.substage_code) ?? r.substage_code)
            : MUTED,
      },
      {
        key: 'actions',
        label: 'Xử lý',
        // Soi UX CSKH dòng 49 (staging 24/12): ở ~1512 px bảng cuộn ngang, cột này bị cắt mép; ghim phải như YC-01 Xử lý.
        pinnedEnd: true,
        render: (r) =>
          canAssign && r.stage_code !== 'L5' && r.stage_code !== 'L8' ? (
            <Button
              onClick={(e) => {
                e.stopPropagation();
                onAssign(r);
              }}
            >
              Giao
            </Button>
          ) : (
            MUTED
          ),
      },
    ],
    quickGroups: [
      { key: 'stage', label: 'Giai đoạn', options: stageOptions },
      {
        key: 'owner',
        label: 'Phụ trách',
        options: [
          { value: 'mine', label: 'Của tôi' },
          { value: 'unassigned', label: 'Chưa giao' },
        ],
      },
      { key: 'risk', label: 'Rủi ro', options: [{ value: 'risk', label: 'Rủi ro vắng nhiều' }] },
      // 983 (Soi UX TT-01): phiếu chưa đóng (không ở Không tái tục, chưa đóng đủ ở L8).
      { key: 'open', label: 'Tình trạng', options: [{ value: 'open', label: 'Đang mở' }] },
    ],
    filterFields: [
      {
        key: 'month',
        label: 'Campaign (tháng hết giờ, YYYY-MM)',
        type: 'text',
        ops: ['eq'],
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
    ],
    // Group By ở máy chủ (K1_nhom): giai đoạn, nhóm con, đợt tái tục, phụ trách, cơ sở (khi xem nhiều cơ sở).
    groupFields: [
      { key: 'stage', label: 'Giai đoạn', value: (r) => r.stage_code },
      { key: 'substage', label: 'Sub-stage', value: (r) => r.substage_code ?? '' },
      { key: 'campaign', label: 'Campaign', value: (r) => r.campaign_label ?? '' },
      { key: 'owner', label: 'Phụ trách', value: (r) => r.owner_id ?? '' },
      ...(access.seesAllBranches
        ? [{ key: 'branch', label: 'Cơ sở', value: (r: UpsaleRow) => r.branch_code }]
        : []),
    ],
    dateFields: [],
    views: ['list', 'kanban'],
  };
  // Soi UX CSKH dòng 20 (kiểm staging 23/12): khai báo 11 cột hiện mặc định nhưng khuôn chỉ lấy 8 đầu (DEFAULT_MAX_COLUMNS),
  // nên Liên hệ gần nhất, Giai đoạn, Xử lý bị cắt. Hiện đủ các cột không đặt defaultVisible: false (như Đối soát, Thu tiền).
  return {
    ...config,
    defaultMaxColumns: config.columns.filter((c) => c.defaultVisible !== false).length,
  };
}
