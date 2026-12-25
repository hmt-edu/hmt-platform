import { describe, expect, it } from 'vitest';
import { maCuBiAn, maCuDongPhu, maCuHienThi, maCuTheoVai } from './maCu';

// Dữ liệu giả, cùng dạng mã cũ Sheet (Soi UX 22/12): không hiện SĐT, họ tên, ngày sinh trong mã cũ.
describe('Mã cũ chỉ hiện phần mã (Chat 12:48)', () => {
  it('mã lớp chung, mã gói: hiện nguyên', () => {
    expect(maCuHienThi('8H2')).toBe('8H2');
    expect(maCuHienThi('GOI-TOAN-24')).toBe('GOI-TOAN-24');
    expect(maCuBiAn('8H2')).toBe(false);
  });

  it('lớp riêng «LR-SĐT|họ tên|ngày sinh-môn»: chỉ hiện LR', () => {
    expect(maCuHienThi('LR-0900000001|Em Giả Một|2014-01-01-Toán')).toBe('LR');
    expect(maCuHienThi('LR-Lop-Em Gia Mot-2014-Toan')).toBe('LR');
    expect(maCuBiAn('LR-0900000001|Em Giả Một|2014-01-01-Toán')).toBe(true);
  });

  it('học sinh, phụ huynh, cơ hội (SĐT), ghi danh ghép: không hiện gì', () => {
    expect(maCuHienThi('0900000001|Em Giả Một|2014-01-01')).toBeNull();
    expect(maCuHienThi('0900000001')).toBeNull();
    expect(maCuHienThi('0900000001|Em Giả Một|2014-01-01|8H2')).toBeNull();
    expect(maCuHienThi('Em Giả Một')).toBeNull();
  });

  it('trống: không hiện', () => {
    expect(maCuHienThi(null)).toBeNull();
    expect(maCuHienThi('  ')).toBeNull();
    expect(maCuBiAn('')).toBe(false);
  });
});

describe('maCuDongPhu: dòng phụ mã cũ ở danh sách Lớp', () => {
  it('mã thật thì hiện', () => {
    expect(maCuDongPhu('6A2-H')).toBe('6A2-H');
  });
  it('mã lớp riêng đã che chỉ còn LR thì không hiện', () => {
    expect(maCuDongPhu('LR-0900101101|Em giả|2014-01-02-TOAN')).toBeNull();
    expect(maCuDongPhu('LR')).toBeNull();
  });
  it('trống thì không hiện', () => {
    expect(maCuDongPhu(null)).toBeNull();
  });
});

describe('maCuTheoVai (Chat 15:41 25/12)', () => {
  const ref = '0900000000|nguyen van a|2014-01-01';
  it('Quản trị thấy mã cũ đầy đủ', () => {
    expect(maCuTheoVai(ref, true)).toBe(ref);
  });
  it('Vai khác giữ che như cũ', () => {
    expect(maCuTheoVai(ref, false)).toBe(maCuHienThi(ref));
    expect(maCuTheoVai(ref, false)).toBeNull();
  });
  it('Trống thì không hiện', () => {
    expect(maCuTheoVai('  ', true)).toBeNull();
    expect(maCuTheoVai(null, true)).toBeNull();
  });
});
