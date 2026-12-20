import { describe, expect, it } from 'vitest';

// Thẻ viên thuốc bọc nội dung trong ô cắt chữ: đặt <Icon> lẫn trong chữ thì chip vỡ hai dòng (Ra soát 11:50 20/12, màn Gửi phụ huynh).
// Biểu tượng phải đưa qua thuộc tính icon của Tag.
const files = import.meta.glob<string>('../**/*.tsx', {
  query: '?raw',
  import: 'default',
  eager: true,
});

describe('chip viên thuốc', () => {
  it('không đặt <Icon> lẫn trong chữ của <Tag pill>', () => {
    const bad = Object.entries(files).flatMap(([file, code]) =>
      [...code.matchAll(/<Tag\b(?=[^>]*\spill\b)[^>]*>([\s\S]*?)<\/Tag>/g)]
        .filter((m) => m[1]?.includes('<Icon'))
        .map(() => file),
    );
    expect(Object.keys(files).length).toBeGreaterThan(0);
    expect(bad).toEqual([]);
  });
});
