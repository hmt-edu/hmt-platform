import { isValidElement, type ReactElement } from 'react';
import { describe, expect, it } from 'vitest';
import { defaultColumnKeys } from '../../list/state';
import type { ReconcileRow } from './reconcile';
import { buildReconcileConfig } from './reconcileConfig';

const config = buildReconcileConfig({
  branches: [],
  methods: [],
  accounts: [],
  methodName: (c) => c,
  accountName: (c) => c ?? '—',
});

const row: ReconcileRow = {
  id: 'r1',
  code: 'PT-CS9-2612-0009',
  paid_on: '2026-12-20',
  amount: 1000000,
  txn_ref: null,
  payment_method_code: 'CK',
  receiving_account_code: null,
  matched: true,
  bank_matched_at: '2026-12-22T03:00:00Z',
  matched_by_name: 'Kế toán giả',
  collect_branch_code: 'CS9',
  receiver_name: null,
  parent_name: null,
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

describe('TC-15 cột đối soát (KT-05 soi UX 22/12)', () => {
  it('mặc định hiện cột Số tiền và cột Sao kê (đủ 10 cột canvas TC15)', () => {
    const keys = defaultColumnKeys(config);
    expect(keys).toContain('amount');
    expect(keys).toContain('matched');
    expect(keys).toHaveLength(config.columns.length);
  });
  it('phiếu đã khớp ghi «Đã khớp» kèm ngày và người đánh dấu', () => {
    const cell = config.columns.find((c) => c.key === 'matched')?.render(row);
    expect(textOf(cell)).toContain('Đã khớp');
    expect(textOf(cell)).toContain('22/12/2026 · Kế toán giả');
  });
  it('phiếu chưa khớp chỉ ghi «Chưa khớp»', () => {
    const cell = config.columns
      .find((c) => c.key === 'matched')
      ?.render({ ...row, matched: false, bank_matched_at: null });
    expect(textOf(cell).trim()).toBe('Chưa khớp');
  });
});

describe('Soi UX KT vòng hai: mã, ngày, hình thức không gãy dòng', () => {
  const classOf = (key: string) => {
    const col = config.columns.find((c) => c.key === key);
    const node = col?.render(row) as ReactElement<{ className?: string }>;
    return node.props.className ?? '';
  };
  it('mỗi ô có whitespace-nowrap', () => {
    for (const key of ['code', 'paid', 'method', 'txn'])
      expect(classOf(key)).toContain('whitespace-nowrap');
  });
});

describe('TC-15 cột Tài khoản nhận (soi UX KT vòng hai)', () => {
  it('chưa ai chọn tài khoản nhận thì ghi «Chưa chọn», không để «—»', () => {
    const cell = config.columns.find((c) => c.key === 'account')?.render(row);
    expect(textOf(cell)).toBe('Chưa chọn');
  });
  it('đã chọn thì ghi tên tài khoản', () => {
    const cell = config.columns
      .find((c) => c.key === 'account')
      ?.render({ ...row, receiving_account_code: 'TK_GIA' });
    expect(textOf(cell)).toBe('TK_GIA');
  });
});

describe('Soi UX Kế toán dòng 10: bảng cuộn ngang vẫn thấy cột Sao kê', () => {
  it('cột Sao kê ghim phải, cột khác không', () => {
    const pinned = config.columns.filter((c) => c.pinnedEnd === true).map((c) => c.key);
    expect(pinned).toEqual(['matched']);
  });
  it('cột Số tiền đứng ngay sau Phiếu thu, không nằm sát cột Sao kê ghim phải (staging 1440 bị che «1.00»)', () => {
    const keys = config.columns.map((c) => c.key);
    expect(keys.indexOf('amount')).toBe(keys.indexOf('code') + 1);
    expect(keys.at(-1)).toBe('matched');
    expect(keys.at(-2)).not.toBe('amount');
  });
});
