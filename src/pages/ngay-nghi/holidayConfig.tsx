// Cấu hình màn Ngày nghỉ lễ (Soi UX 2, SOI2_CH06_danh_sach; mig 1062) cho khuôn K03: cột Ngày nghỉ, Tên, Áp dụng cho, Tình trạng, thao tác;
// lọc nhanh Tình trạng; Filters Áp dụng cho, Ngày nghỉ. Không có Group By (như TC-14 Số dư). Lọc, sắp, phân trang ở máy chủ.
import type { ReactNode } from 'react';
import { formatDateWeekday } from '../../lib/format';
import type { ListConfig } from '../../list/types';
import type { AccessView } from '../../nav/access';
import { Tag } from '../../ui/Data';
import { SCOPE_ALL } from './holidayFilters';
import { branchOptions, groupDateLabel, groupScopeLabel, type HolidayGroup } from './holidayLogic';

export const HOLIDAY_SCREEN_CODE = 'QT-14';

export function buildHolidayConfig(
  access: AccessView,
  branchCode: (id: string) => string,
  actions: (g: HolidayGroup) => ReactNode,
): ListConfig<HolidayGroup> {
  return {
    screenCode: HOLIDAY_SCREEN_CODE,
    title: 'Ngày nghỉ lễ',
    searchPlaceholder: 'Tìm tên ngày nghỉ…',
    columns: [
      {
        key: 'date',
        label: 'Ngày nghỉ',
        locked: true,
        primary: true,
        sortable: true,
        render: (g) => <b className="whitespace-nowrap">{groupDateLabel(g, formatDateWeekday)}</b>,
      },
      { key: 'name', label: 'Tên', sortable: true, render: (g) => g.name },
      { key: 'scope', label: 'Áp dụng cho', render: (g) => groupScopeLabel(g, branchCode) },
      {
        key: 'status',
        label: 'Tình trạng',
        render: (g) => (
          <Tag tone={g.isActive ? 'success' : 'neutral'}>{g.isActive ? 'Đang dùng' : 'Ngừng'}</Tag>
        ),
      },
      { key: 'actions', label: 'Thao tác', render: (g) => actions(g) },
    ],
    quickGroups: [
      {
        key: 'status',
        label: 'Tình trạng',
        options: [
          { value: 'DANG_DUNG', label: 'Đang dùng' },
          { value: 'NGUNG', label: 'Ngừng' },
        ],
      },
    ],
    filterFields: [
      {
        key: 'scope',
        label: 'Áp dụng cho',
        type: 'select',
        ops: ['eq'],
        options: [
          { value: SCOPE_ALL, label: 'Mọi cơ sở' },
          ...branchOptions(access.teachingBranches),
        ],
      },
      { key: 'date', label: 'Ngày nghỉ', type: 'date', ops: ['from', 'to'] },
    ],
    groupFields: [],
    dateFields: [{ key: 'date', label: 'Ngày nghỉ' }],
    views: ['list'],
  };
}
