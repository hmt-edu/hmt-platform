// Lọc nâng cao theo Sale phụ trách, Sale hỗ trợ ở Lead và Cơ hội (anh Trường chốt 19/12, mig 900).
import { describe, expect, it } from 'vitest';
import type { Condition } from '../../list/types';
import type { AccessView } from '../../nav/access';
import { buildOppConfig } from '../../pages/co-hoi/oppConfig';
import { EMPTY_LEAD_STATE, buildLeadConfig } from '../../pages/lead/leadConfig';
import { buildLeadFilters, mergeLeadFilters } from '../../pages/lead/leadFilters';
import type { LeadCatalogs } from '../../pages/lead/useCatalogs';
import { NO_SUPPORTER, staffFilterOptions, type RecordStaffRow } from './useRecordStaff';

const row = (id: string, patch: Partial<RecordStaffRow> = {}): RecordStaffRow => ({
  id,
  display_name: `Giả ${id}`,
  branch_code: 'CS5',
  is_locked: false,
  is_owner: true,
  is_supporter: false,
  ...patch,
});
const staff = staffFilterOptions([
  row('a'),
  row('b', { is_locked: true, is_supporter: true }),
  row('c', { is_owner: false, is_supporter: true, branch_code: null }),
]);
const catalogs = {
  name: (_: string, code: string) => code,
  options: () => [],
  filterOptions: () => [],
  campaigns: [],
} as unknown as LeadCatalogs;
const access = { seesAllBranches: false, teachingBranches: [] } as unknown as AccessView;
const filtersOf = (...conditions: Omit<Condition, 'id'>[]) =>
  buildLeadFilters({
    ...EMPTY_LEAD_STATE,
    conditions: conditions.map((c, i) => ({ ...c, id: String(i) })),
  });

describe('ô chọn Sale', () => {
  it.each([
    ['Lead', buildLeadConfig(catalogs, access, { staff }).filterFields],
    ['Cơ hội', buildOppConfig(catalogs, access, undefined, staff).filterFields],
  ])('%s có đủ hai ô, chọn nhiều người', (_, fields) => {
    const owner = fields.find((f) => f.key === 'owner');
    const supporter = fields.find((f) => f.key === 'supporter');
    expect([owner?.label, owner?.type]).toEqual(['Sale phụ trách', 'multi']);
    expect(owner?.options).toEqual([
      { value: 'a', label: 'Giả a · CS5' },
      { value: 'b', label: 'Giả b · CS5 (đã khoá)' },
    ]);
    expect([supporter?.label, supporter?.type]).toEqual(['Sale hỗ trợ', 'multi']);
    expect(supporter?.options?.map((o) => o.label)).toEqual([
      'Chưa giao',
      'Giả b · CS5 (đã khoá)',
      'Giả c',
    ]);
  });
});

describe('bộ lọc gửi máy chủ', () => {
  it('nhiều Sale phụ trách gửi owner_ids', () => {
    expect(filtersOf({ field: 'owner', op: 'in', value: ['a', 'b'] })).toEqual({
      owner_ids: ['a', 'b'],
    });
  });
  it('Sale hỗ trợ: người, «Chưa giao», hoặc cả hai', () => {
    expect(filtersOf({ field: 'supporter', op: 'in', value: ['b'] })).toEqual({
      supporter_ids: ['b'],
    });
    expect(filtersOf({ field: 'supporter', op: 'in', value: [NO_SUPPORTER] })).toEqual({
      supporter_none: true,
    });
    expect(filtersOf({ field: 'supporter', op: 'in', value: [NO_SUPPORTER, 'b'] })).toEqual({
      supporter_ids: ['b'],
      supporter_none: true,
    });
  });
  it('đang lọc nhiều Sale rồi mở nhóm của một Sale: gửi cả hai khoá, không nới bộ lọc', () => {
    expect(mergeLeadFilters({ owner_ids: ['a', 'b'] }, { owner_id: 'a' })).toEqual({
      owner_ids: ['a', 'b'],
      owner_id: 'a',
    });
  });
});
