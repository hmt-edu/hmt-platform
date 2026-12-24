// QT-01 Người dùng: cấu hình cột (soi UX Cấu hình dòng 5).
import { describe, expect, it } from 'vitest';
import { buildUserConfig } from './userConfig';

describe('buildUserConfig (soi UX dòng 5: cột Mã ẩn mặc định)', () => {
  const columns = buildUserConfig([], [], () => null).columns;
  it('cột Mã ẩn mặc định nhưng không khoá, bật lại được ở nút Cột', () => {
    const code = columns.find((c) => c.key === 'code');
    expect(code?.defaultVisible).toBe(false);
    expect(code?.locked).toBeFalsy();
  });
});
