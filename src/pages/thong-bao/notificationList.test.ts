// Q-197 danh sách Thông báo: tham số gửi máy chủ, khung trống, khoảng ngày (khung danh_sach, danh_sach_trong).
import { describe, expect, it } from 'vitest';
import { EMPTY_FILTERS, isFiltered, listParams, rangeError } from './notificationList';

describe('danh sách Thông báo', () => {
  it('mặc định: tất cả, mọi loại, không giới hạn ngày; trang 2 lệch đúng một cỡ trang', () => {
    expect(listParams(EMPTY_FILTERS, 2, 50)).toEqual({
      p_unread_only: false,
      p_kinds: null,
      p_from: null,
      p_to: null,
      p_offset: 50,
      p_limit: 50,
    });
  });
  it('lọc Chưa đọc, một loại, khoảng ngày: gửi đúng mã và ngày (không lệch múi giờ)', () => {
    const p = listParams(
      {
        read: 'unread',
        kind: 'CO_HOI_MOI',
        from: new Date(2026, 11, 20),
        to: new Date(2026, 11, 25),
      },
      1,
      50,
    );
    expect(p).toMatchObject({
      p_unread_only: true,
      p_kinds: ['CO_HOI_MOI'],
      p_from: '2026-12-20',
      p_to: '2026-12-25',
      p_offset: 0,
    });
  });
  it('chưa lọc gì thì khung trống «Chưa có»; có lọc thì «không khớp»', () => {
    expect(isFiltered(EMPTY_FILTERS)).toBe(false);
    expect(isFiltered({ ...EMPTY_FILTERS, read: 'unread' })).toBe(true);
  });
  it('Từ ngày sau Đến ngày: báo lỗi; bằng nhau thì được', () => {
    const d = new Date(2026, 11, 25);
    expect(rangeError({ ...EMPTY_FILTERS, from: d, to: new Date(2026, 11, 24) })).toBe(
      'Từ ngày phải trước hoặc bằng Đến ngày.',
    );
    expect(rangeError({ ...EMPTY_FILTERS, from: d, to: d })).toBeNull();
  });
});
