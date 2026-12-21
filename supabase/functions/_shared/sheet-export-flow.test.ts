import { describe, expect, it } from 'vitest';
import { dbErrorCode, parseExportBody } from './sheet-export-flow';

describe('parseExportBody', () => {
  it('đúng dạng thì chuẩn hoá mã cơ sở và đổi tháng thành ngày đầu tháng', () => {
    expect(parseExportBody({ co_so: ' cs4 ', thang: '2027-01' })).toEqual({
      ok: true,
      input: { branchCode: 'CS4', month: '2027-01-01' },
    });
  });
  it('thiếu hoặc sai dạng thì từ chối, chưa gọi DB', () => {
    expect(parseExportBody(null).ok).toBe(false);
    expect(parseExportBody({ thang: '2027-01' }).ok).toBe(false);
    expect(parseExportBody({ co_so: "CS4'; drop", thang: '2027-01' }).ok).toBe(false);
    expect(parseExportBody({ co_so: 'CS4', thang: '2027-13' }).ok).toBe(false);
    expect(parseExportBody({ co_so: 'CS4', thang: '2027-1' }).ok).toBe(false);
    expect(parseExportBody({ co_so: 'CS4', thang: 202701 }).ok).toBe(false);
  });
});

describe('dbErrorCode', () => {
  it('chỉ nhận mã HMT_* ở hint', () => {
    expect(dbErrorCode({ hint: 'HMT_SHEET_CO_SO_KHONG_DUOC_XUAT' })).toBe('HMT_SHEET_CO_SO_KHONG_DUOC_XUAT');
    expect(dbErrorCode({ hint: null })).toBeNull();
    expect(dbErrorCode({ hint: 'xyz' })).toBeNull();
    expect(dbErrorCode(null)).toBeNull();
  });
});
