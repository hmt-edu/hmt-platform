import { describe, expect, it } from 'vitest';
import { sessionMainAction } from './sessionMainAction';

const none = { unsaved: false, opsReport: false, nextIsPrimary: false, canExport: false };

describe('B4: một nút cam chính ở màn Buổi dạy', () => {
  it('chưa lưu thì Lưu đứng đầu', () => {
    expect(
      sessionMainAction({ unsaved: true, opsReport: true, nextIsPrimary: true, canExport: true }),
    ).toBe('save');
  });
  it('đã lưu: báo vận hành, rồi bước chấm, rồi xuất báo cáo', () => {
    expect(sessionMainAction({ ...none, opsReport: true, nextIsPrimary: true })).toBe('ops');
    expect(sessionMainAction({ ...none, nextIsPrimary: true, canExport: true })).toBe('next');
    expect(sessionMainAction({ ...none, canExport: true })).toBe('export');
    expect(sessionMainAction(none)).toBeNull();
  });
});
