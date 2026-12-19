import { describe, expect, it } from 'vitest';
import { defaultColumnKeys } from '../list/state';
import { visibleCsvColumns } from './lead/csv';
import { EMPTY_LEAD_STATE, LEAD_EXPORT_KEYS, buildLeadConfig } from './lead/leadConfig';
import { OPP_EXPORT_KEYS, buildOppConfig } from './co-hoi/oppConfig';
import { TEST_EXPORT_KEYS, buildTestConfig } from './phieu/testConfig';

// Khai báo giả tối thiểu: chỉ để dựng cấu hình cột, không gọi DB.
const catalogs = new Proxy({}, { get: () => () => [] }) as never;
const access = new Proxy(
  {},
  { get: (_t, k) => (k === 'teachingBranches' || k === 'branches' ? [] : () => true) },
) as never;

const lead = buildLeadConfig(catalogs, access, { trash: true });
const opp = buildOppConfig(catalogs, access);
const test = buildTestConfig(catalogs, access, []);

describe('xuất CSV theo cột đang hiện', () => {
  it.each([
    ['Lead', lead.columns, LEAD_EXPORT_KEYS],
    ['Cơ hội', opp.columns, OPP_EXPORT_KEYS],
    ['Phiếu Test', test.columns, TEST_EXPORT_KEYS],
  ])('%s: cột nào trên bảng cũng có dữ liệu trong file', (_name, columns, keys) => {
    expect(columns.map((c) => c.key).filter((k) => !keys[k])).toEqual([]);
  });

  it('chưa chọn cột: file có đúng các cột mặc định', () => {
    const cols = visibleCsvColumns(lead, EMPTY_LEAD_STATE, LEAD_EXPORT_KEYS);
    expect(cols.map((c) => c.key)).toEqual(defaultColumnKeys(lead).map((k) => LEAD_EXPORT_KEYS[k]));
  });

  it('đã chọn cột: đúng thứ tự đang hiện, cột khoá đứng đầu, tên như trên bảng', () => {
    const state = { ...EMPTY_LEAD_STATE, columns: ['assigned', 'last_activity', 'stage_changed'] };
    expect(visibleCsvColumns(opp, state, OPP_EXPORT_KEYS)).toEqual([
      { key: 'code', label: 'Mã' },
      { key: 'student_name', label: 'Cơ hội' },
      { key: 'assigned_at', label: 'Ngày giao' },
      { key: 'last_activity_at', label: 'Hoạt động gần nhất' },
      { key: 'stage_changed_at', label: 'Ngày chuyển giai đoạn' },
    ]);
  });
});
