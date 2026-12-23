import { describe, expect, it } from 'vitest';
import { weakClassText } from './data';

describe('Số lớp cần chú ý tách lớp chung và kèm riêng (mig 970)', () => {
  it('ghi lớp chung cùng mẫu số với Quy mô lớp, kèm riêng ghi riêng', () => {
    expect(weakClassText({ groupBad: 3, groupTotal: 12, privateBad: 2, privateTotal: 26 })).toBe(
      '3/12 lớp chung · 2/26 kèm riêng',
    );
  });

  it('cơ sở không có lớp kèm riêng thì chỉ ghi lớp chung', () => {
    expect(weakClassText({ groupBad: 0, groupTotal: 7, privateBad: 0, privateTotal: 0 })).toBe(
      '0/7 lớp chung',
    );
  });
});
