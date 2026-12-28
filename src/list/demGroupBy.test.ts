import { describe, expect, it } from 'vitest';

// Tester 10:16 28/12: Ghi danh bật Group By thì ô đếm hiện «1–0 / 1674». Màn nhóm ở máy chủ (groupTree={grouped ? …})
// không có dòng phẳng, nên số «từ–đến» của trang sai; khuôn tự hiện «N · k nhóm» khi màn không truyền pager.
const pages = import.meta.glob<string>(['../pages/**/*.tsx', '!../pages/**/*.test.tsx'], {
  query: '?raw',
  import: 'default',
  eager: true,
});

describe('Ô đếm khi Group By ở máy chủ', () => {
  it('màn có groupTree={grouped ? …} không truyền pager phẳng lúc đang nhóm', () => {
    const groupedPages = Object.entries(pages).filter(([, text]) =>
      text.includes('groupTree={grouped ?'),
    );
    expect(groupedPages.length).toBeGreaterThan(5); // allow-number: chắc chắn đã quét được các màn
    const bad = groupedPages
      .filter(
        ([, text]) =>
          /pager=\{\{/.test(text) ||
          !/pager=\{\s*(\/\/[^\n]*\n\s*)?grouped\s*\?\s*undefined/.test(text),
      )
      .map(([file]) => file);
    expect(bad).toEqual([]);
  });
});
