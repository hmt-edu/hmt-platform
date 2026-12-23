import { describe, expect, it } from 'vitest';
import { l8dDateError, l8dReason } from './oppL8d';

const base = {
  stage_code: 'L8',
  substage_code: 'L8A' as string | null,
  record_status: 'MOI' as never,
  sales_documents: [] as string[],
};

describe('L8D «Đã chốt – đơn trên Sheet» (mig 850)', () => {
  it('đủ điều kiện: L8, cơ sở bật, có quyền, chưa có đơn', () => {
    expect(l8dReason(base, true, true)).toEqual({ ok: true });
  });
  it('chọn lại khi đang L8D (sửa ngày chốt) vẫn được', () => {
    expect(l8dReason({ ...base, substage_code: 'L8D' }, true, true)).toEqual({ ok: true });
  });
  it('chưa ở L8 thì mờ', () => {
    expect(l8dReason({ ...base, stage_code: 'L7' }, true, true).ok).toBe(false);
  });
  it('cơ sở chưa bật hoặc chưa đọc được tham số thì mờ', () => {
    expect(l8dReason(base, false, true).ok).toBe(false);
    expect(l8dReason(base, null, true).ok).toBe(false);
  });
  it('không có quyền sửa thì mờ', () => {
    expect(l8dReason(base, true, false).ok).toBe(false);
  });
  it('đã có đơn trên hệ thống (mã DH-) hoặc nhóm con đã L8B, L8C thì mờ', () => {
    expect(l8dReason({ ...base, sales_documents: ['BG-1', 'DH-1'] }, true, true).ok).toBe(false);
    expect(l8dReason({ ...base, substage_code: 'L8B' }, true, true).ok).toBe(false);
    expect(l8dReason({ ...base, substage_code: 'L8C' }, true, true).ok).toBe(false);
  });
  it('báo giá (BG-) không phải đơn', () => {
    expect(l8dReason({ ...base, sales_documents: ['BG-1'] }, true, true)).toEqual({ ok: true });
  });
  it('cơ hội đã gộp thì mờ', () => {
    expect(l8dReason({ ...base, record_status: 'DA_GOP' }, true, true).ok).toBe(false);
  });
  it('ngày chốt: bắt buộc, không ở tương lai', () => {
    expect(l8dDateError('', '2026-12-13')).toMatch(/ngày chốt/i);
    expect(l8dDateError('2026-12-14', '2026-12-13')).toMatch(/tương lai/);
    expect(l8dDateError('2026-12-13', '2026-12-13')).toBeNull();
    expect(l8dDateError('2026-11-01', '2026-12-13')).toBeNull();
  });
});
