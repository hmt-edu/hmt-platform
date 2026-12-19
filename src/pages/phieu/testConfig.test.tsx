import { describe, expect, it } from 'vitest';
import type { AccessView } from '../../nav/access';
import type { LeadCatalogs } from '../lead/useCatalogs';
import { buildTestConfig } from './testConfig';
import { TEST_GROUP_FIELD_OF } from './testFilters';

const catalogs = {
  name: (_catalog: string, code: string) => code,
  options: () => [],
} as unknown as LeadCatalogs;
const access = (seesAllBranches: boolean) =>
  ({
    seesAllBranches,
    teachingBranches: [{ id: 'b1', code: 'CS1', name: 'Cơ sở 1' }],
  }) as unknown as AccessView;

describe('buildTestConfig', () => {
  it('cột «Cơ sở cơ hội» đúng nghĩa (branch_code là cơ sở của cơ hội) và có các cột ẩn mới', () => {
    const cols = buildTestConfig(catalogs, access(false), []).columns;
    const label = (key: string) => cols.find((c) => c.key === key)?.label;
    expect(label('branch')).toBe('Cơ sở cơ hội');
    expect(cols.map((c) => c.label)).not.toContain('Cơ sở tạo');
    for (const key of ['grade', 'room', 'birth_year', 'created', 'cancel_reason']) {
      expect(cols.find((c) => c.key === key)?.defaultVisible).toBe(false);
    }
  });
  it('lọc nâng cao có Trạng thái; Cơ sở cơ hội chỉ cho người xem nhiều cơ sở; Phòng chỉ khi có phòng', () => {
    const keys = (all: boolean, rooms: { value: string; label: string }[]) =>
      buildTestConfig(catalogs, access(all), [], rooms).filterFields.map((f) => f.key);
    expect(keys(false, [])).toContain('status');
    expect(keys(false, [])).not.toContain('branch');
    expect(keys(false, [])).not.toContain('room');
    expect(keys(true, [{ value: 'r1', label: 'CS1 · P1' }])).toEqual(
      expect.arrayContaining(['status', 'branch', 'test_branch', 'room']),
    );
  });
  it('mig 773: cột, lọc nâng cao, nhóm, trường ngày mới', () => {
    const config = buildTestConfig(catalogs, access(true), [], []);
    const has = (list: { key: string }[], keys: string[]) =>
      expect(list.map((x) => x.key)).toEqual(expect.arrayContaining(keys));
    has(config.columns, [
      'created_branch',
      'exam',
      'suggested_level',
      'suggested_framework',
      'opp_stage',
      'opp_substage',
    ]);
    has(config.filterFields, [
      'grade',
      'created_branch',
      'creator',
      'exam',
      'suggested_level',
      'suggested_framework',
      'cancel_reason',
      'opp_stage',
      'opp_substage',
      'created',
    ]);
    has(config.groupFields, [
      'grade',
      'branch',
      'created_branch',
      'room',
      'creator',
      'exam',
      'suggested_level',
      'suggested_framework',
      'cancel_reason',
      'opp_stage',
      'opp_substage',
      'test_at',
      'created_at',
    ]);
    has(config.dateFields, ['time', 'created']);
    expect(
      buildTestConfig(catalogs, access(false), []).filterFields.map((f) => f.key),
    ).not.toContain('created_branch');
  });
  it('Ngày test, Ngày tạo có ô chọn mức gom như Lead và Cơ hội (mig 899)', () => {
    const { groupFields } = buildTestConfig(catalogs, access(true), []);
    expect(groupFields.filter((g) => g.dateLevel).map((g) => [g.key, g.label])).toEqual([
      ['test_at', 'Ngày test'],
      ['created_at', 'Ngày tạo'],
    ]);
  });
  it('mỗi trường nhóm của giao diện có trường nhóm máy chủ tương ứng', () => {
    for (const g of buildTestConfig(catalogs, access(true), []).groupFields) {
      expect(TEST_GROUP_FIELD_OF[g.key]).toBe(g.key);
    }
  });
});
