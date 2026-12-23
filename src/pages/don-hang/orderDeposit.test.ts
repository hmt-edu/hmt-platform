import { describe, expect, it } from 'vitest';
import {
  currentDeposit,
  depositAmountError,
  depositDaysError,
  depositTermOf,
  pickOf,
} from './orderDeposit';

const part = (seq: number, fixed: number | null, days: number) => ({
  seq,
  share_percent: fixed === null ? 100 : null,
  fixed_amount: fixed,
  due_days: days,
});
const terms = [
  { id: 'coc', name: 'Cọc', installments: [part(2, null, 30), part(1, 1000000, 0)] },
  {
    id: 'ba',
    name: 'Ba đợt',
    installments: [part(1, null, 0), part(2, null, 30), part(3, null, 60)],
  },
  { id: 'mot', name: 'Một lần', installments: [part(1, null, 0)] },
];
const inst = (a: number, days: number) => [
  { seq: 1, due_days: 0, amount: a, due_date: null },
  { seq: 2, due_days: days, amount: 500000, due_date: null },
];

describe('tiền cọc, hạn phần còn lại riêng của đơn', () => {
  it('chỉ điều khoản đúng hai đợt, đợt 1 cố định mới nhập được', () => {
    expect(depositTermOf(terms, 'coc')).toEqual({ amount: 1000000, maxDays: 30 });
    expect(depositTermOf(terms, 'ba')).toBeNull();
    expect(depositTermOf(terms, 'mot')).toBeNull();
    expect(depositTermOf(terms, '')).toBeNull();
  });
  it('điền sẵn chỉ số khác điều khoản', () => {
    const term = depositTermOf(terms, 'coc');
    expect(pickOf(inst(1000000, 30), term)).toEqual({ amount: null, days: null });
    expect(pickOf(inst(1500000, 30), term)).toEqual({ amount: 1500000, days: null });
    expect(pickOf(inst(1000000, 0), term)).toEqual({ amount: null, days: 0 });
    expect(pickOf([], term)).toEqual({ amount: null, days: null });
  });
  it('lịch không đúng hai đợt thì không có cọc', () => {
    expect(currentDeposit(inst(1, 2).slice(0, 1))).toBeNull();
  });
  it('báo lỗi tại ô', () => {
    expect(depositAmountError(999999, 1000000)).toContain('tối thiểu');
    expect(depositAmountError(1000000, 1000000)).toBeNull();
    expect(depositAmountError(null, 1000000)).toBeNull();
    const term = { amount: 1000000, maxDays: 30 };
    expect(depositDaysError(31, term)).toContain('0 đến 30');
    expect(depositDaysError(-1, term)).not.toBeNull();
    expect(depositDaysError(0, term)).toBeNull();
  });
});
