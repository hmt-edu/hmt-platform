import { readFileSync } from 'node:fs';
import { describe, expect, it, vi } from 'vitest';
import { prefetchScreens, shouldPrefetch, TEACHER_SCREENS } from './teacherPrefetch';

const gvImports = (path: string) =>
  [...readFileSync(path, 'utf8').matchAll(/import\('\.\.\/pages\/gv\/(\w+)'\)/g)]
    .map((m) => m[1])
    .sort();

describe('nạp sẵn màn cổng Giáo viên', () => {
  it('có đủ mọi màn /gv khai trong routes', () => {
    const routed = [...new Set(gvImports('src/app/routes.tsx'))];
    expect(routed.length).toBeGreaterThan(0);
    expect(gvImports('src/layout/teacherPrefetch.ts')).toEqual(routed);
    expect(TEACHER_SCREENS).toHaveLength(routed.length);
  });

  it('không nạp khi mất mạng, tiết kiệm dữ liệu hoặc mạng 2G', () => {
    expect(shouldPrefetch(true)).toBe(true);
    expect(shouldPrefetch(true, { effectiveType: '4g' })).toBe(true);
    expect(shouldPrefetch(false)).toBe(false);
    expect(shouldPrefetch(true, { saveData: true })).toBe(false);
    expect(shouldPrefetch(true, { effectiveType: 'slow-2g' })).toBe(false);
  });

  it('một màn lỗi không chặn các màn còn lại', async () => {
    const screens = Array.from({ length: 6 }, (_, i) =>
      vi.fn(() => (i === 1 ? Promise.reject(new Error('x')) : Promise.resolve())),
    );
    await prefetchScreens(screens);
    for (const s of screens) expect(s).toHaveBeenCalledTimes(1);
  });

  it('cả nhóm đầu lỗi thì không thử tiếp; huỷ thì không nạp', async () => {
    const failing = Array.from({ length: 6 }, () => vi.fn(() => Promise.reject(new Error('x'))));
    await prefetchScreens(failing);
    expect(failing[4]).not.toHaveBeenCalled();
    const idle = vi.fn(() => Promise.resolve());
    await prefetchScreens([idle], () => true);
    expect(idle).not.toHaveBeenCalled();
  });
});
