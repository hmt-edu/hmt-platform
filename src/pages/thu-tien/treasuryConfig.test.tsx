// TC-09: nút «Hoàn tác khoản tiền» ở sổ Khoản tiền vào. Luật R-TIEN-26 (chặn đảo hai lần), R-HT-01 (chỉ Kế toán).
import { render } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { describe, expect, it, vi } from 'vitest';
import type { AccessView } from '../../nav/access';
import { buildMoneyInConfig } from './treasuryConfig';
import type { MoneyInRow } from './treasuryTypes';

const base: MoneyInRow = {
  id: 'm1',
  code: 'KTV-CS1-2611-0001',
  receipt_id: 'r1',
  receipt_code: 'PT-1',
  order_id: 'o1',
  order_code: 'DH-1',
  parent_id: 'p1',
  parent_name: 'Phụ huynh giả',
  amount: 1000000,
  created_at: '2026-11-16T03:00:00Z',
  branch_code: 'CS1',
  reversal_of_code: null,
  is_reversed: false,
  reason_code: null,
};
const accessOf = (allowed: boolean) =>
  ({ can: () => allowed, teachingBranches: [] }) as unknown as AccessView;

function cell(config: ReturnType<typeof buildMoneyInConfig>, key: string, row: MoneyInRow) {
  const column = config.columns.find((c) => c.key === key);
  const { container } = render(<MemoryRouter>{column?.render(row)}</MemoryRouter>);
  return container;
}

describe('TC-09 nút Hoàn tác khoản tiền', () => {
  it('Kế toán thấy nút ở khoản thu chưa bị hoàn tác, bấm thì gọi onReverse', () => {
    const onReverse = vi.fn();
    const box = cell(buildMoneyInConfig(accessOf(true), onReverse, true), 'reverse', base);
    const button = box.querySelector('button');
    expect(button?.textContent).toBe('Hoàn tác khoản tiền');
    button?.click();
    expect(onReverse).toHaveBeenCalledWith(base);
  });
  it('B8: tham số money_reversal_enabled tắt thì Kế toán cũng không thấy nút', () => {
    const box = cell(buildMoneyInConfig(accessOf(true), vi.fn(), false), 'reverse', base);
    expect(box.querySelector('button')).toBeNull();
  });
  it('R-HT-01: người không có Kế toán · Duyệt (Admin) không thấy nút', () => {
    const box = cell(buildMoneyInConfig(accessOf(false), vi.fn()), 'reverse', base);
    expect(box.querySelector('button')).toBeNull();
  });
  it('R-TIEN-26: khoản đã bị hoàn tác không còn nút, hiện nhãn Đã hoàn tác', () => {
    const config = buildMoneyInConfig(accessOf(true), vi.fn(), true);
    const row = { ...base, is_reversed: true };
    expect(cell(config, 'reverse', row).querySelector('button')).toBeNull();
    expect(cell(config, 'note', row).textContent).toBe('Đã hoàn tác');
  });
  it('TC-09: khoản đã hoàn tác ghi rõ mã khoản đảo (canvas TC09_dao)', () => {
    const config = buildMoneyInConfig(accessOf(true), vi.fn(), true);
    const row = { ...base, is_reversed: true, reversed_by_code: 'KTV-CS5-2610-0006' };
    expect(cell(config, 'note', row).textContent).toBe('Đã hoàn tác bằng KTV-CS5-2610-0006');
  });
  it('TC-02: khoản thu nợ đầu kỳ không có đơn thì cột Đơn hàng hiện nhãn Nợ đầu kỳ, không có link', () => {
    const config = buildMoneyInConfig(accessOf(true), vi.fn(), true);
    const row = { ...base, order_id: null, order_code: null };
    const box = cell(config, 'order', row);
    expect(box.textContent).toBe('Nợ đầu kỳ');
    expect(box.querySelector('a')).toBeNull();
  });
  it('Khoản đảo (âm) không có nút, không có link phiếu thu, ghi mã khoản gốc', () => {
    const config = buildMoneyInConfig(accessOf(true), vi.fn(), true);
    const row = {
      ...base,
      amount: -1000000,
      receipt_id: null,
      receipt_code: null,
      reversal_of_code: 'KTV-GOC',
    };
    expect(cell(config, 'reverse', row).querySelector('button')).toBeNull();
    expect(cell(config, 'receipt', row).textContent).toBe('');
    expect(cell(config, 'note', row).textContent).toBe('Hoàn tác của KTV-GOC');
  });
});

// Soi UX 2 (khung SOI2_KT01, mig 1052): cột Hình thức, Tài khoản nhận; thứ tự cột theo khung; Đơn hàng, Cơ sở ẩn mặc định.
describe('Khoản tiền vào: cột theo khung SOI2_KT01', () => {
  const config = buildMoneyInConfig(accessOf(false), undefined, true);
  it('thứ tự cột hiện mặc định theo khung, rồi Ghi chú và Hoàn tác', () => {
    const shown = config.columns.filter((c) => c.defaultVisible !== false).map((c) => c.label);
    expect(shown).toEqual([
      'Mã khoản',
      'Ngày',
      'Phụ huynh',
      'Phiếu thu',
      'Số tiền (đ)',
      'Hình thức',
      'Tài khoản nhận',
      'Ghi chú',
      'Hoàn tác',
    ]);
    expect(config.columns.filter((c) => c.defaultVisible === false).map((c) => c.key)).toEqual([
      'order',
      'branch',
    ]);
  });
  it('Hình thức, Tài khoản nhận lấy từ máy chủ; chưa ghi tài khoản thì «—»', () => {
    const row = { ...base, payment_method_name: 'Chuyển khoản', receiving_account_name: 'TK giả' };
    expect(cell(config, 'method', row).textContent).toBe('Chuyển khoản');
    expect(cell(config, 'account', row).textContent).toBe('TK giả');
    expect(cell(config, 'account', { ...base, receiving_account_name: null }).textContent).toBe(
      '—',
    );
  });
});
