// Phiếu Test 24/12 (lỗi gốc): ảnh không đọc được ném Error thường, errorOf đổi thành «Có lỗi xảy ra…». Nay câu được giữ.
import { afterEach, describe, expect, it, vi } from 'vitest';
import { errorOf } from '../db';
import { compressImage } from './imageCompress';

afterEach(() => vi.unstubAllGlobals());

describe('compressImage: lỗi đọc ảnh giữ câu tiếng Việt qua errorOf', () => {
  it('HEIC trình duyệt không đọc được: câu HEIC, không phải câu chung', async () => {
    vi.stubGlobal('createImageBitmap', () => Promise.reject(new Error('decode')));
    const e = await compressImage(new File(['x'], 'a.heic', { type: 'image/heic' }), {
      keepColor: false,
    }).then(
      () => null,
      (x: unknown) => errorOf(x),
    );
    expect(e?.message).toContain('HEIC');
    expect(e?.message).not.toContain('Có lỗi xảy ra');
  });
});
