import { beforeEach, describe, expect, it } from 'vitest';
import { clearUserViewMemory, USER_VIEW_PREFIX } from './userViewMemory';

describe('xoá bản nhớ giao diện theo người dùng', () => {
  beforeEach(() => window.sessionStorage.clear());
  it('chỉ xoá khoá có tiền tố, giữ khoá khác (ví dụ lý do hết phiên)', () => {
    window.sessionStorage.setItem(`${USER_VIEW_PREFIX}gv.lich-day`, '{}');
    window.sessionStorage.setItem('hmt:het-phien', 'ended');
    clearUserViewMemory();
    expect(window.sessionStorage.getItem(`${USER_VIEW_PREFIX}gv.lich-day`)).toBeNull();
    expect(window.sessionStorage.getItem('hmt:het-phien')).toBe('ended');
  });
});
