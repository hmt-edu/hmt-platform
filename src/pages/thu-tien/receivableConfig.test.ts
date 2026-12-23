// TC-13 Công nợ (KT-02 soi UX 22/12): mở màn phải thấy ngay cột Còn nợ và Tình trạng, không phải bật ở «Cột».
import { describe, expect, it } from 'vitest';
import { defaultColumnKeys } from '../../list/state';
import type { AccessView } from '../../nav/access';
import { buildReceivableConfig } from './treasuryConfig';

describe('TC-13 cột Công nợ mặc định', () => {
  for (const seesAllBranches of [true, false]) {
    it(`hiện Còn nợ và Tình trạng (xem ${seesAllBranches ? 'nhiều cơ sở' : 'một cơ sở'})`, () => {
      const config = buildReceivableConfig({
        seesAllBranches,
        teachingBranches: [],
      } as unknown as AccessView);
      const keys = defaultColumnKeys(config);
      expect(keys).toContain('owed');
      expect(keys).toContain('status');
      expect(keys).toHaveLength(config.columns.length);
    });
  }
});

describe('TC-13 cột SĐT phụ huynh (mig 1042)', () => {
  const config = buildReceivableConfig({
    seesAllBranches: true,
    teachingBranches: [],
  } as unknown as AccessView);
  const col = config.columns.find((c) => c.key === 'phone');
  const base = {
    order_id: 'o1',
    order_code: 'DH-CS9-2612-0001',
    parent_id: 'p1',
    parent_name: 'Phụ huynh giả',
    branch_code: 'CS9',
    sale_name: null,
    seq: 1,
    seq_count: 1,
    due_date: '2026-12-20',
    due_amount: 1,
    paid_amount: 0,
    owed: 1,
    status: 'QUA_HAN',
    overdue_days: 3,
  } as const;
  it('có cột SĐT ngay sau Phụ huynh, hiện mặc định', () => {
    const keys = config.columns.map((c) => c.key);
    expect(keys.indexOf('phone')).toBe(keys.indexOf('parent') + 1);
    expect(defaultColumnKeys(config)).toContain('phone');
  });
  it('máy chủ không trả SĐT (không xem được phụ huynh) thì ghi «—»', () => {
    const cell = col?.render({ ...base, parent_phone: null }) as {
      props: { children: unknown };
    };
    expect(cell.props.children).toBe('—');
    const shown = col?.render({ ...base, parent_phone: '0900000000' }) as {
      props: { children: unknown };
    };
    expect(shown.props.children).toBe('0900000000');
  });
});
