// Phiếu Test 24/12: Edge Function trả lỗi mà không có câu của hàm (cổng Supabase chặn) thì trước đây chỉ ra câu chung.
// Nay câu theo mã HTTP, luôn kèm mã; có câu của hàm thì giữ câu của hàm.
import type { SupabaseClient } from '@supabase/supabase-js';
import { afterEach, describe, expect, it, vi } from 'vitest';

vi.mock('./supabase', () => ({
  getSupabaseConfig: () => ({
    status: 'ok',
    config: { url: 'https://x.test', publishableKey: 'pk' },
  }),
}));

import { callFunction, errorOf, httpFailure } from './db';

const supabase = {
  auth: { getSession: () => Promise.resolve({ data: { session: { access_token: 'tok' } } }) },
} as unknown as SupabaseClient;

const respond = (status: number, body = '') =>
  vi.stubGlobal(
    'fetch',
    vi.fn(() => Promise.resolve(new Response(body, { status }))),
  );

afterEach(() => vi.unstubAllGlobals());

describe('callFunction: lỗi không có câu của hàm thì nói theo mã HTTP', () => {
  it('404: hàm chưa triển khai', async () => {
    respond(404);
    await expect(callFunction(supabase, 'file-upload', {})).rejects.toMatchObject({
      code: 'HMT_CHUC_NANG_CHUA_BAT',
      message: expect.stringContaining('mã 404') as unknown,
    });
  });
  it('546: hết bộ nhớ hoặc quá giờ, khuyên gửi ít ảnh hơn', async () => {
    respond(546);
    const e = await callFunction(supabase, 'file-upload', {}).then(
      () => null,
      (x: unknown) => errorOf(x),
    );
    expect(e?.message).toContain('mã 546');
    expect(e?.message).toContain('ít ảnh hơn');
  });
  it('413: dữ liệu quá lớn', () => {
    expect(httpFailure(413).message).toContain('quá lớn');
  });
  it('không có phiên: báo hết phiên, không câu chung (Ra soát 15:40, A2)', async () => {
    const none = {
      auth: { getSession: () => Promise.resolve({ data: { session: null } }) },
    } as unknown as SupabaseClient;
    await expect(callFunction(none, 'file-upload', {})).rejects.toMatchObject({
      code: 'HMT_HET_PHIEN',
    });
  });
  it('mã lạ vẫn kèm mã để báo quản trị', () => {
    expect(httpFailure(502).message).toContain('mã 502');
  });
  it('có câu của hàm thì giữ nguyên câu và mã của hàm', async () => {
    respond(
      400,
      JSON.stringify({ error: { code: 'HMT_TEP_QUA_LON', message: 'Có tệp quá lớn.' } }),
    );
    await expect(callFunction(supabase, 'file-upload', {})).rejects.toMatchObject({
      code: 'HMT_TEP_QUA_LON',
      message: 'Có tệp quá lớn.',
    });
  });
});
