// Cấu hình màn Số dư khách hàng (TC-14) cho khuôn danh sách K03: cột, lọc nhanh, trường lọc. Lọc, phân trang làm ở máy chủ.
// Chỉ xem. Nút «Cấn vào đơn mới» (TC-16) làm sau cùng Code C, nên chưa có ở đây.
import { formatDate, formatNumber } from '../../lib/format';
import type { AccessView } from '../../nav/access';
import type { ListConfig, ListState } from '../../list/types';
import type { BalanceRow } from './balanceTypes';
import { FromLink } from '../../layout/FromLink';
import { Tag } from '../../ui/Data';

export const BALANCE_SCREEN_CODE = 'TC-14';

export const EMPTY_BALANCE_STATE: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: [],
  columns: [],
  dateField: '',
  datePreset: '',
};

export function buildBalanceConfig(access: AccessView): ListConfig<BalanceRow> {
  return {
    screenCode: BALANCE_SCREEN_CODE,
    title: 'Số dư khách hàng',
    searchPlaceholder: 'Tìm tên, mã, số điện thoại phụ huynh…',
    columns: [
      {
        key: 'parent',
        label: 'Phụ huynh',
        locked: true,
        primary: true,
        render: (r) => (
          <FromLink
            to={`/crm/so-du-khach-hang/${r.parent_id}`}
            className="font-medium text-link hover:underline"
          >
            {r.parent_name}
          </FromLink>
        ),
      },
      { key: 'code', label: 'Mã phụ huynh', render: (r) => r.parent_code },
      {
        key: 'balance',
        label: 'Số dư (đ)',
        numeric: true,
        // KT-04 (soi UX 22/12): số âm là khách CÒN NỢ (nợ đầu kỳ), dương là thu thừa; ghi rõ nhãn và màu, số hiện không dấu.
        render: (r) =>
          r.balance === 0 ? (
            formatNumber(0)
          ) : (
            <span className="inline-flex items-center justify-end gap-1 tabular">
              <Tag tone={r.balance < 0 ? 'danger' : 'success'}>{r.balance < 0 ? 'Nợ' : 'Thừa'}</Tag>
              {formatNumber(Math.abs(r.balance))}
            </span>
          ),
      },
      {
        key: 'last',
        label: 'Phát sinh gần nhất',
        render: (r) => (r.last_date ? formatDate(r.last_date) : '—'),
      },
      { key: 'entries', label: 'Số dòng sổ', numeric: true, render: (r) => String(r.entries) },
      { key: 'branch', label: 'Cơ sở', render: (r) => r.branch_code },
    ],
    quickGroups: [
      {
        key: 'balance',
        label: 'Số dư',
        // KT-04 (soi UX 22/12, mig 987): lọc theo một phía; số âm là khách còn nợ, dương là thu thừa.
        options: [
          { value: 'NO', label: 'Khách còn nợ' },
          { value: 'THUA', label: 'Thu thừa' },
        ],
      },
    ],
    filterFields: access.seesAllBranches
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
      : [],
    groupFields: [],
    dateFields: [],
    views: ['list'],
  };
}
