import { beforeEach, describe, expect, it, vi } from 'vitest';
import type { SupabaseClient } from '@supabase/supabase-js';

const rpcMock = vi.fn();
vi.mock('../../lib/db', () => ({
  rpc: (...args: unknown[]) => rpcMock(...args) as unknown,
  callFunction: vi.fn(),
}));

import { importExportCheckAll, logExportCheck, newExportSalt } from './useBundleImport';

const supabase = {} as SupabaseClient;

describe('Xuất kiểm tra đối soát (mig 870)', () => {
  beforeEach(() => rpcMock.mockReset());

  it('muối ngẫu nhiên, đủ dài, mỗi lần một khác', () => {
    const a = newExportSalt();
    const b = newExportSalt();
    expect(a).toMatch(/^[0-9a-f]{32}$/);
    expect(a).not.toBe(b);
  });

  it('lấy hết các trang theo next_after, rồi tổng kiểm, theo từng cơ sở', async () => {
    rpcMock.mockImplementation((...all: unknown[]): Promise<unknown> => {
      const args = (all[2] ?? {}) as Record<string, unknown>;
      if (args.p_kind === 'TONG_KIEM')
        return Promise.resolve({ kind: 'TONG_KIEM', tong: { co_hoi: 3 } });
      if (args.p_kind === 'COHOI' && args.p_after == null)
        return Promise.resolve({
          rows: [{ ref_hash: 'a' }, { ref_hash: 'b' }],
          next_after: 'b',
          con_nua: true,
        });
      if (args.p_kind === 'COHOI')
        return Promise.resolve({ rows: [{ ref_hash: 'c' }], next_after: null, con_nua: false });
      return Promise.resolve({ rows: [], next_after: null, con_nua: false });
    });
    const out = await importExportCheckAll(supabase, ['CS4'], 'muoi-thu-nghiem');
    expect(out.rowCount).toBe(3);
    expect((out.branches.CS4?.COHOI as unknown[]).length).toBe(3);
    expect(out.branches.CS4?.TONG_KIEM).toEqual({ kind: 'TONG_KIEM', tong: { co_hoi: 3 } });
    // Muối đi tới máy chủ ở mọi lời gọi nhưng KHÔNG nằm trong kết quả trả để tải về.
    expect(JSON.stringify(out)).not.toContain('muoi-thu-nghiem');
    // Mig 985: legacy_rows_without_ref chỉ trả số đếm nên không cần muối.
    const calls = rpcMock.mock.calls.filter((c) => c.length === 3);
    const demKhongMa = calls.filter((c) => c[1] === 'legacy_rows_without_ref');
    expect(demKhongMa.length).toBe(1);
    expect(demKhongMa[0]?.[2]).toEqual({ p_branch_code: 'CS4' });
    expect(
      calls
        .filter((c) => c[1] !== 'legacy_rows_without_ref')
        .every((c) => (c[2] as { p_salt: string }).p_salt === 'muoi-thu-nghiem'),
    ).toBe(true);
  });

  it('nhật ký xuất ghi cơ sở và số dòng, không có muối', async () => {
    await logExportCheck(supabase, ['CS4'], 3);
    const args = rpcMock.mock.calls[0]?.[2] as {
      p_module: string;
      p_filters: unknown;
      p_row_count: number;
    };
    expect(args.p_module).toBe('ADMIN');
    expect(args.p_row_count).toBe(3);
    expect(JSON.stringify(args)).not.toMatch(/salt|muoi/i);
  });
});
