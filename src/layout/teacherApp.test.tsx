import { renderHook } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { useTeacherApp } from './teacherApp';

describe('E-30-07: thẻ ghim cổng Giáo viên', () => {
  it('chỉ có khi đang ở cổng Giáo viên, rời cổng thì gỡ hết', () => {
    const manifest = () => document.head.querySelector('link[rel="manifest"]');
    expect(manifest()).toBeNull();
    const { unmount } = renderHook(() => useTeacherApp());
    expect(manifest()?.getAttribute('href')).toBe('/gv-app/manifest.webmanifest');
    expect(
      document.head
        .querySelector('meta[name="apple-mobile-web-app-title"]')
        ?.getAttribute('content'),
    ).toBe('HMT Giáo viên');
    unmount();
    expect(manifest()).toBeNull();
    expect(document.head.querySelector('meta[name="theme-color"]')).toBeNull();
  });
});
