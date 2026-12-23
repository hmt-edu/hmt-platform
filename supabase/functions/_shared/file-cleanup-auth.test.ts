import { describe, expect, it } from 'vitest';
import { tokenMatches } from './file-cleanup-auth';

describe('tokenMatches', () => {
  it('đúng mật khẩu thì cho qua', async () => {
    expect(await tokenMatches('abc-123', 'abc-123')).toBe(true);
  });
  it('sai, thiếu header, thiếu secret, rỗng thì từ chối', async () => {
    expect(await tokenMatches('abc-124', 'abc-123')).toBe(false);
    expect(await tokenMatches('abc-12', 'abc-123')).toBe(false);
    expect(await tokenMatches(null, 'abc-123')).toBe(false);
    expect(await tokenMatches('abc-123', undefined)).toBe(false);
    expect(await tokenMatches('', '')).toBe(false);
  });
});
