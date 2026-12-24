// YC-01 Yêu cầu buổi (khuôn K03, mig 994; Soi UX Đào tạo dòng 122, 81): cột như bảng cũ (Mã, Loại, Học sinh, Lớp, Ngày giờ, Ngày đề nghị,
// Người tạo, Tình trạng, Xử lý) thêm Cơ sở. Lọc nhanh Tình trạng, Loại; Filters Cơ sở, Ngày buổi; Group By Loại, Tình trạng, Cơ sở, Lớp ở máy chủ.
import type { ReactNode } from 'react';
import { formatDateWeekday } from '../../lib/format';
import type { ListConfig } from '../../list/types';
import type { AccessView } from '../../nav/access';
import { Tag } from '../../ui/Data';
import { REQUEST_KINDS, REQUEST_STATUSES } from './requestFilters';
import {
  kindName,
  statusName,
  statusTone,
  targetText,
  whenText,
  type RequestRow,
} from './requestLogic';

export const REQUEST_SCREEN_CODE = 'YC-01';
const MUTED = <span className="text-fg-muted">—</span>;

export function buildRequestConfig(
  access: AccessView,
  actions: (r: RequestRow) => ReactNode,
): ListConfig<RequestRow> {
  const columns: ListConfig<RequestRow>['columns'] = [
    {
      key: 'code',
      label: 'Mã',
      locked: true,
      primary: true,
      sortable: true,
      render: (r) => <span className="font-medium whitespace-nowrap">{r.code}</span>,
    },
    { key: 'kind', label: 'Loại', render: (r) => kindName(r.kind) },
    // Soi UX 2 (SOI2_YC01_co_yeu_cau): Lớp đứng trước Học sinh.
    {
      key: 'class',
      label: 'Lớp',
      render: (r) => <span className="whitespace-nowrap">{r.class_code}</span>,
    },
    { key: 'target', label: 'Học sinh', render: (r) => targetText(r) },
    {
      key: 'when',
      label: 'Ngày giờ',
      sortable: true,
      render: (r) => <span className="whitespace-nowrap">{whenText(r)}</span>,
    },
    // Soi UX Đào tạo 165: ngày có thứ như cột Ngày giờ.
    {
      key: 'created',
      label: 'Ngày đề nghị',
      render: (r) => <span className="whitespace-nowrap">{formatDateWeekday(r.created_at)}</span>,
    },
    { key: 'creator', label: 'Người tạo', render: (r) => r.created_by_name ?? MUTED },
    ...(access.seesAllBranches
      ? [{ key: 'branch', label: 'Cơ sở', render: (r: RequestRow) => r.branch_code ?? MUTED }]
      : []),
    {
      key: 'status',
      label: 'Tình trạng',
      render: (r) => (
        <span>
          <Tag tone={statusTone(r.status_code)}>{statusName(r.status_code)}</Tag>
          {r.status_code === 'TU_CHOI' && r.reject_note && (
            <span className="block text-caption text-fg-muted">{r.reject_note}</span>
          )}
        </span>
      ),
    },
    // Soi UX Đào tạo dòng 165: ghim phải để Duyệt, Từ chối, Huỷ yêu cầu luôn thấy ở màn 1280 và 1440.
    { key: 'actions', label: 'Xử lý', pinnedEnd: true, render: (r) => actions(r) },
  ];
  return {
    screenCode: REQUEST_SCREEN_CODE,
    title: 'Yêu cầu buổi',
    searchPlaceholder: 'Tìm mã yêu cầu hoặc mã lớp…',
    columns,
    // Mặc định hiện đủ cột như bảng cũ, nhất là «Tình trạng» và «Xử lý» (nút Duyệt, Từ chối, Huỷ); ẩn bớt ở nút «Cột».
    defaultMaxColumns: columns.length,
    quickGroups: [
      {
        key: 'status',
        label: 'Tình trạng',
        options: REQUEST_STATUSES.map((s) => ({ value: s, label: statusName(s) })),
      },
      {
        key: 'kind',
        label: 'Loại',
        single: true,
        options: REQUEST_KINDS.map((k) => ({ value: k, label: kindName(k) })),
      },
    ],
    filterFields: [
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
      {
        key: 'session_date',
        label: 'Ngày buổi',
        type: 'date' as const,
        ops: ['from' as const, 'to' as const],
      },
    ],
    // Mig 994: nhóm đếm ở máy chủ (session_request_group_counts); `value` chỉ để khuôn chung biết khoá của dòng.
    groupFields: [
      { key: 'kind', label: 'Loại', value: (r) => r.kind },
      { key: 'status', label: 'Tình trạng', value: (r) => r.status_code },
      ...(access.seesAllBranches
        ? [{ key: 'branch', label: 'Cơ sở', value: (r: RequestRow) => r.branch_code ?? '' }]
        : []),
      { key: 'class', label: 'Lớp', value: (r) => r.class_id },
    ],
    dateFields: [],
    views: ['list'],
  };
}
