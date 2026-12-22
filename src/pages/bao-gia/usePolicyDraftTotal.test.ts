// Soi UX Bán hàng BH-L3 (dòng 4): hộp «Chọn chính sách ưu đãi» đã tích 4 chính sách mà chân hộp vẫn «Tổng ưu đãi: 0%».
import { renderHook, waitFor } from '@testing-library/react';
import { beforeEach, describe, expect, it, vi } from 'vitest';

const rpc = vi.fn();
vi.mock('../../lib/db', async (orig) => ({
  ...(await orig<typeof import('../../lib/db')>()),
  rpc: (...args: unknown[]) => rpc(...args) as unknown,
  useDb: () => ({}),
}));

import { blankRow, type EditRow } from './quoteEdit';
import { draftRow, usePolicyDraftTotal } from './usePolicyDraftTotal';

const full: EditRow = {
  ...blankRow(),
  studentId: 'hs-gia',
  packageId: 'goi-gia',
  mode: 'OFFLINE',
  quantity: '36',
  discounts: [{ policyId: 'p1', name: 'Ưu đãi giả A', value: '' }],
};

beforeEach(() => rpc.mockReset());

describe('tổng ưu đãi trong hộp chọn', () => {
  it('dòng đang tích giữ chính sách đã có, thêm chính sách mới', () => {
    const d = draftRow(full, [
      { policyId: 'p1', value: '5' },
      { policyId: 'p2', value: '' },
    ]);
    expect(d.discounts).toEqual([
      { policyId: 'p1', name: 'Ưu đãi giả A', value: '5' },
      { policyId: 'p2', name: '', value: '' },
    ]);
  });

  it('dòng chưa đủ em, gói: không gọi máy chủ', () => {
    const { result } = renderHook(() => usePolicyDraftTotal('ch-gia', blankRow(), []));
    expect(result.current).toEqual({ status: 'none' });
    expect(rpc).not.toHaveBeenCalled();
  });

  it('tích là gửi đúng dòng đó cho máy chủ, hiện số và cờ vượt trần máy chủ trả', async () => {
    rpc.mockResolvedValue({ lines: [{ total_discount_percent: 25, over_cap: true }] });
    const choices = [
      { policyId: 'p1', value: '' },
      { policyId: 'p2', value: '' },
    ];
    const { result } = renderHook(() => usePolicyDraftTotal('ch-gia', full, choices));
    expect(result.current).toEqual({ status: 'pending' });
    await waitFor(() =>
      expect(result.current).toEqual({ status: 'ok', percent: 25, overCap: true }),
    );
    expect(rpc).toHaveBeenCalledTimes(1);
    const [, fn, args] = rpc.mock.calls[0] as [
      unknown,
      string,
      { p_lines: { discounts: unknown[] }[] },
    ];
    expect(fn).toBe('preview_quotation_lines');
    expect(args.p_lines).toHaveLength(1);
    expect(args.p_lines[0]?.discounts).toHaveLength(2);
  });
});
