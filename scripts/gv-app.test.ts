// E-30-07: manifest ghim cổng Giáo viên đúng trường, và mọi biểu tượng có thật, đúng cỡ.
import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { TEACHER_APP_TAGS } from '../src/layout/teacherAppTags.ts';

const manifest = JSON.parse(readFileSync('public/gv-app/manifest.webmanifest', 'utf8')) as {
  [key: string]: unknown;
  icons: { src: string; sizes: string }[];
};

/** Cỡ của ảnh PNG, đọc từ khối IHDR. */
function pngSize(path: string): string {
  const head = readFileSync(`public${path}`);
  return `${head.readUInt32BE(16)}x${head.readUInt32BE(20)}`;
}

describe('manifest cổng Giáo viên', () => {
  it('tên, đường mở đầu, kiểu hiện và màu đúng thẻ', () => {
    expect(manifest).toMatchObject({
      name: 'HMT Giáo viên',
      start_url: '/gv',
      display: 'standalone',
      theme_color: '#EF6925',
      background_color: '#211C16',
    });
  });

  it('có biểu tượng 192 và 512, ảnh đúng cỡ đã khai', () => {
    expect(manifest.icons.map((i) => i.sizes)).toEqual(['192x192', '512x512']);
    for (const icon of manifest.icons) expect(pngSize(icon.src)).toBe(icon.sizes);
  });

  it('thẻ trong trang trỏ tới tệp có thật và cùng màu với manifest', () => {
    expect(pngSize('/gv-app/apple-touch-icon.png')).toBe('180x180');
    const theme = TEACHER_APP_TAGS.find((t) => t.attrs.name === 'theme-color');
    expect(theme?.attrs.content).toBe(manifest.theme_color);
  });
});
