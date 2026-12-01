import { describe, expect, it } from 'vitest';

// app.saved_filter.screen_code có ràng buộc '^[A-Z]+-[0-9]+$' (migration 016): mã màn sai dạng thì «Lưu bộ lọc» luôn bị từ chối.
const ALLOWED = /^[A-Z]+-[0-9]+$/;

const sources = import.meta.glob<string>(['../**/*.{ts,tsx}', '!../**/*.test.{ts,tsx}'], {
  query: '?raw',
  import: 'default',
  eager: true,
});

describe('Mã màn của khuôn danh sách', () => {
  it('mọi screenCode viết thẳng trong mã nguồn đúng dạng DB nhận', () => {
    const found = Object.entries(sources).flatMap(([file, text]) =>
      [...text.matchAll(/screenCode: '([^']+)'/g)].map((m) => ({ file, code: m[1]! })),
    );
    expect(found.length).toBeGreaterThan(10); // allow-number: chắc chắn đã quét được mã nguồn
    // Không còn ngoại lệ: QT-12-XUAT đã đổi thành QTX-12 (B-30-92).
    expect(found.filter((f) => !ALLOWED.test(f.code))).toEqual([]);
  });
  it('mã màn không trùng nhau (Favorites lưu theo mã màn)', () => {
    const codes = Object.values(sources).flatMap((text) =>
      [...text.matchAll(/screenCode: '([^']+)'/g)].map((m) => m[1]!),
    );
    expect(codes.filter((c, i) => codes.indexOf(c) !== i)).toEqual([]);
  });
});
