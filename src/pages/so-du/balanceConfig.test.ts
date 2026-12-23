// TC-14 Số dư khách hàng (KT-04 soi UX 22/12): số âm là khách còn nợ, số dương là thu thừa; cột ghi nhãn, không để kế toán đoán dấu.
import { isValidElement, type ReactElement } from 'react';
import { describe, expect, it } from 'vitest';
import type { AccessView } from '../../nav/access';
import { buildBalanceConfig } from './balanceConfig';
import type { BalanceRow } from './balanceTypes';

const config = buildBalanceConfig({
  seesAllBranches: false,
  teachingBranches: [],
} as unknown as AccessView);
const row: BalanceRow = {
  parent_id: 'p1',
  parent_code: 'PH000001',
  parent_name: 'Phụ huynh giả',
  branch_code: 'CS9',
  balance: 0,
  last_date: null,
  entries: 1,
};

function textOf(node: unknown): string {
  if (node === null || node === undefined || typeof node === 'boolean') return '';
  if (typeof node === 'string' || typeof node === 'number') return String(node);
  if (Array.isArray(node)) return node.map(textOf).join(' ');
  if (isValidElement(node)) {
    return textOf((node as ReactElement<{ children?: unknown }>).props.children);
  }
  return '';
}
const cell = (balance: number) =>
  textOf(config.columns.find((c) => c.key === 'balance')?.render({ ...row, balance }));

describe('TC-14 cột Số dư ghi Nợ/Thừa', () => {
  it('số âm ghi «Nợ», số không dấu', () => {
    expect(cell(-1500000)).toMatch(/^Nợ 1\.500\.000$/);
  });
  it('số dương ghi «Thừa»', () => {
    expect(cell(200000)).toMatch(/^Thừa 200\.000$/);
  });
  it('bằng 0 thì chỉ ghi 0', () => {
    expect(cell(0)).toBe('0');
  });
});
