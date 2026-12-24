// Phiếu Test 24/12: lỗi chuẩn bị tệp phải giữ câu cụ thể (trước đây errorOf đổi Error thường thành «Có lỗi xảy ra»).
import { describe, expect, it, vi } from 'vitest';

const compressImage = vi.fn();
vi.mock('./imageCompress', () => ({
  compressImage: (...a: unknown[]): unknown => compressImage(...a),
}));

import { errorOf } from '../db';
import { prepareBatch } from './prepareUpload';

const MB = 1024 * 1024; // allow-number: đổi MB sang byte trong bài kiểm
const limits = { max_mb: 2, max_count: 3, max_total_mb: 3 };
const file = (name: string, type: string, size = 10) =>
  new File([new Uint8Array(size)], name, { type });
const fail = (p: Promise<unknown>) =>
  p.then(
    () => null,
    (e: unknown) => errorOf(e),
  );

describe('prepareBatch: câu lỗi cụ thể, kiểm giới hạn trước khi gửi', () => {
  it('HEIC của iPhone trên Windows (loại tệp trống): chỉ cách chuyển, không báo «không phải ảnh»', async () => {
    const e = await fail(prepareBatch([file('IMG_0001.HEIC', '')], limits, { keepColor: false }));
    expect(e?.message).toContain('HEIC');
    expect(e?.message).toContain('Zalo');
    expect(e?.message).not.toContain('không phải ảnh');
    expect(compressImage).not.toHaveBeenCalled();
  });
  it('đuôi lạ: nêu tên tệp và loại nhận được', async () => {
    const e = await fail(
      prepareBatch([file('bai.docx', 'application/msword')], limits, { keepColor: false }),
    );
    expect(e?.code).toBe('HMT_TEP_SAI_LOAI');
    expect(e?.message).toContain('«bai.docx»');
    expect(e?.message).toContain('JPG, PNG, HEIC');
  });
  it('quá số tệp: báo trước, chưa nén ảnh nào', async () => {
    const many = [1, 2, 3, 4].map((i) => file(`${i}.pdf`, 'application/pdf'));
    const e = await fail(prepareBatch(many, limits, { keepColor: false }));
    expect(e?.code).toBe('HMT_TEP_QUA_NHIEU');
    expect(e?.message).toContain('tối đa 3 tệp');
  });
  it('tệp quá lớn sau khi chuẩn bị: nêu tên, cỡ và giới hạn', async () => {
    const e = await fail(
      prepareBatch([file('de.pdf', 'application/pdf', 3 * MB)], limits, { keepColor: false }),
    );
    expect(e?.code).toBe('HMT_TEP_QUA_LON');
    expect(e?.message).toContain('«de.pdf»');
    expect(e?.message).toContain('tối đa 2 MB');
  });
  it('tổng quá lớn: khuyên gửi làm hai lần', async () => {
    const two = [
      file('a.pdf', 'application/pdf', 1.8 * MB),
      file('b.pdf', 'application/pdf', 1.8 * MB),
    ];
    const e = await fail(prepareBatch(two, limits, { keepColor: false }));
    expect(e?.code).toBe('HMT_TEP_TONG_QUA_LON');
  });
  it('ảnh đọc được thì nén, giữ thứ tự', async () => {
    compressImage.mockResolvedValue({ blob: new Blob(['x']), thumb: null, mime: 'image/webp' });
    const out = await prepareBatch(
      [file('a.jpg', 'image/jpeg'), file('b.pdf', 'application/pdf')],
      limits,
      {
        keepColor: true,
      },
    );
    expect(out.map((f) => f.mime)).toEqual(['image/webp', 'application/pdf']);
    expect(compressImage).toHaveBeenCalledWith(expect.any(File), { keepColor: true });
  });
});
