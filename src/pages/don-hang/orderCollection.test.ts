import { describe, expect, it } from 'vitest';
import { orderCollection } from './orderCollection';

describe('Đơn hàng: cột Đã thu, Còn phải thu, Thu tiền (BH06)', () => {
  it('đơn chưa Đã duyệt thì «—»', () => {
    expect(orderCollection('NHAP', 1000, 0)).toEqual({ receivable: null, label: null });
    expect(orderCollection('DA_TRINH', 1000, 0)).toEqual({ receivable: null, label: null });
    expect(orderCollection('HUY', 1000, 0)).toEqual({ receivable: null, label: null });
  });
  it('đơn Đã duyệt chưa thu', () => {
    expect(orderCollection('DA_DUYET', 1000, 0)).toEqual({ receivable: 1000, label: 'Chưa thu' });
  });
  it('thu một phần', () => {
    expect(orderCollection('DA_DUYET', 1000, 400)).toEqual({
      receivable: 600,
      label: 'Thu một phần',
    });
  });
  it('thu đủ, kể cả thu dư không âm', () => {
    expect(orderCollection('DA_DUYET', 1000, 1000)).toEqual({ receivable: 0, label: 'Đã thu đủ' });
    expect(orderCollection('DA_DUYET', 1000, 1200)).toEqual({ receivable: 0, label: 'Đã thu đủ' });
  });
  it('đơn đã chuyển phí không còn phải thu (R-TIEN-32)', () => {
    expect(orderCollection('DA_DUYET', 1000, 400, '2026-11-29T01:00:00Z')).toEqual({
      receivable: null,
      label: 'Đã chuyển phí',
    });
  });
});

// Soi UX Bán hàng BH-L2 (dòng 15): đơn Đầu kỳ 0 đồng từng hiện «Chưa thu» với phải thu 0.
describe('đơn Đầu kỳ', () => {
  it('không «Chưa thu», không số phải thu: chỉ sang Số dư', () => {
    expect(orderCollection('DA_DUYET', 0, 0, null, true)).toEqual({
      receivable: null,
      label: 'Đầu kỳ · xem Số dư',
    });
  });
  it('đơn thường giữ nguyên', () => {
    expect(orderCollection('DA_DUYET', 1000, 0, null, false).label).toBe('Chưa thu');
  });
});
