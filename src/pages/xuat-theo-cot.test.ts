import { describe, expect, it } from 'vitest';
import { defaultColumnKeys } from '../list/state';
import { visibleCsvColumns, withCode } from './lead/csv';
import { EMPTY_LEAD_STATE, LEAD_EXPORT_KEYS, buildLeadConfig } from './lead/leadConfig';
import { OPP_EXPORT_KEYS, buildOppConfig, oppExportRow } from './co-hoi/oppConfig';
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

  it('các trường ngoài bảng mặc định bật được ở nút «Cột», mặc định tắt', () => {
    const extra = ['birth_year', 'school', 'need', 'campaign', 'supporter'];
    const oppExtra = [...extra, 'stop_reason_group', 'stop_reason', 'lead', 'kind'];
    for (const [config, keys] of [
      [lead, extra],
      [opp, oppExtra],
    ] as const) {
      expect(config.columns.map((c) => c.key)).toEqual(expect.arrayContaining(keys));
      expect(defaultColumnKeys<never>(config as never).filter((k) => keys.includes(k))).toEqual([]);
    }
  });

  it('Stage trong file ghép mã và tên như trên bảng', () => {
    expect(withCode('L1', 'Khách hàng mới')).toBe('L1 Khách hàng mới');
    expect(withCode('L1', null)).toBe('L1');
    expect(withCode(null, null)).toBe('');
  });

  it('giá trị ô trong file Cơ hội viết như trên bảng: loại cơ hội, Stage', () => {
    const base = { stage_code: 'L1', stage: 'Khách hàng mới', record_status: 'DANG_DUNG' };
    expect(oppExportRow({ ...base, opportunity_kind: 'RENEW' }).opportunity_kind).toBe(
      'Tái khai thác',
    );
    expect(oppExportRow({ ...base, opportunity_kind: 'NEW' }).opportunity_kind).toBe('Mới');
    expect(oppExportRow(base).stage).toBe('L1 Khách hàng mới');
    expect(oppExportRow({ ...base, care_status: 'lost' }).stage).toBe(
      'L1 Khách hàng mới (Dừng chăm sóc)',
    );
    expect(oppExportRow({ ...base, record_status: 'DA_GOP' }).stage).toBe('Đã gộp');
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

// Soi UX TS dòng 42: Phiếu Test mặc định có cột Phụ huynh, mã PKT bấm được.
describe('Phiếu Test: cột Phụ huynh mặc định', () => {
  it('Phụ huynh nằm trong cột mặc định, Hình thức chuyển sang nút Cột', () => {
    const keys = defaultColumnKeys(test);
    expect(keys).toContain('parent');
    expect(keys).not.toContain('mode');
    expect(keys.length).toBeLessThanOrEqual(8);
  });
});
