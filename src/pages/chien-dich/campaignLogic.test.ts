import { describe, expect, it } from 'vitest';
import {
  campaignFilters,
  campaignPhase,
  conversionText,
  fromIsoDate,
  periodText,
  toIsoDate,
} from './campaignLogic';

const fmt = (iso: string) => iso.split('-').reverse().join('/');

describe('chiến dịch marketing (CH-08)', () => {
  it('bộ lọc bỏ ô trống và giá trị lạ', () => {
    expect(campaignFilters('  ', '')).toEqual({});
    expect(campaignFilters(' khai giảng ', 'NGUNG')).toEqual({ q: 'khai giảng', status: 'NGUNG' });
    expect(campaignFilters('', 'LA')).toEqual({});
  });
  it('thời gian chạy: đủ, một đầu, chưa đặt', () => {
    expect(periodText('2026-12-01', '2026-12-31', fmt)).toBe('01/12/2026 – 31/12/2026');
    expect(periodText('2026-12-01', null, fmt)).toBe('Từ 01/12/2026');
    expect(periodText(null, '2026-12-31', fmt)).toBe('Đến 31/12/2026');
    expect(periodText(null, null, fmt)).toBe('Chưa đặt thời gian');
  });
  it('đổi ngày sang YYYY-MM-DD theo ngày địa phương', () => {
    expect(toIsoDate(new Date(2026, 0, 5))).toBe('2026-01-05');
  });
});

// Soi UX 2 (khung SOI2_TS08): tình trạng theo ngày chạy, Ngừng thắng.
describe('campaignPhase', () => {
  const today = '2026-12-23';
  const c = (starts_on: string | null, ends_on: string | null, is_active = true) => ({
    is_active,
    starts_on,
    ends_on,
  });
  it('Ngừng thắng mọi ngày', () => {
    expect(campaignPhase(c('2026-12-01', '2026-12-31', false), today)).toBe('NGUNG');
  });
  it('chưa tới ngày bắt đầu: Sắp chạy', () => {
    expect(campaignPhase(c('2027-01-05', '2027-01-31'), today)).toBe('SAP_CHAY');
  });
  it('qua ngày kết thúc: Đã kết thúc; đúng ngày kết thúc vẫn Đang chạy', () => {
    expect(campaignPhase(c('2026-11-01', '2026-11-30'), today)).toBe('DA_KET_THUC');
    expect(campaignPhase(c('2026-12-01', today), today)).toBe('DANG_CHAY');
  });
  it('không đặt ngày: Đang chạy', () => {
    expect(campaignPhase(c(null, null), today)).toBe('DANG_CHAY');
  });
});

// Soi UX 2 (khung SOI2_TS08): tỉ lệ chuyển đổi = Đăng ký học / Lead gắn; hộp Sửa đọc lại ngày đã lưu.
describe('conversionText, fromIsoDate', () => {
  it('tỉ lệ làm tròn phần trăm; chưa có lead thì «—»', () => {
    expect(conversionText(9, 64)).toBe('14%');
    expect(conversionText(0, 12)).toBe('0%');
    expect(conversionText(0, 0)).toBe('—');
  });
  it('ngày đã lưu đọc lại đúng ngày, toIsoDate trả lại như cũ', () => {
    const d = fromIsoDate('2026-12-05');
    expect(d && toIsoDate(d)).toBe('2026-12-05');
    expect(fromIsoDate(null)).toBeNull();
  });
});
