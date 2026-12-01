import { describe, expect, it } from 'vitest';
import type { AccessView } from '../../nav/access';
import type { LeadCatalogs } from '../lead/useCatalogs';
import { buildTestConfig } from './testConfig';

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
});
