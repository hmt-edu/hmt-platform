// Màn Tổng quan công ty dùng bộ chữ trạng thái chung của Báo cáo (14.5): lỗi là «Chưa tải được số liệu.» + «Tải lại», đang tải chỉ có thanh tải.
import { fireEvent, render } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { cmpLabelOf } from '../reportNav';
import { CompanyOverview } from './CompanyOverview';

const retry = vi.fn();
let state: 'error' | 'pending' = 'error';

vi.mock('../reportContext', () => ({
  useReport: () => ({
    period: { from: '2026-12-01', to: '2026-12-21', partial: true },
    month: '2026-12',
    branches: [],
    cmp: 'prev',
  }),
}));

vi.mock('./data', async (orig) => {
  const real = await orig<typeof import('./data')>();
  const q = () =>
    state === 'error'
      ? { isError: true, isPending: false, error: new Error('x'), data: undefined }
      : { isError: false, isPending: true, error: null, data: undefined };
  return {
    ...real,
    useT1Sections: () => ({
      by: { KET_QUA: q(), TUYEN_SINH: q(), TAI_TUC: q(), LOP: q() },
      loading: state === 'pending',
      retry,
    }),
    useThresholds: () => ({}),
  };
});

describe('Tổng quan công ty · trạng thái dùng bộ chữ chung (14.5)', () => {
  it('lỗi: mỗi phần hiện «Chưa tải được số liệu.» và nút «Tải lại» gọi lại', () => {
    state = 'error';
    render(<CompanyOverview />);
    const secs = document.querySelectorAll('section[data-sec]');
    expect(secs.length).toBe(4);
    secs.forEach((s) => {
      expect(s.textContent).toContain('Chưa tải được số liệu.');
      expect(s.querySelector('button')?.textContent).toBe('Tải lại');
    });
    fireEvent.click(secs[0]!.querySelector('button')!);
    expect(retry).toHaveBeenCalled();
  });

  it('đang tải lần đầu: không có chữ «Đang dựng» hay câu lỗi, chỉ thân phần trống', () => {
    state = 'pending';
    render(<CompanyOverview />);
    const secs = document.querySelectorAll('section[data-sec]');
    secs.forEach((s) => {
      expect(s.querySelector('.gd')?.childElementCount).toBe(0);
      expect(s.textContent).not.toContain('Đang dựng');
    });
  });
});

describe('Tổng quan công ty · chữ kỳ so sánh (Ra soát 23:03 21/12)', () => {
  it('«Kỳ trước» của tháng 12 là T11, không phải T1', () => {
    expect(cmpLabelOf('prev', '2026-12', true)).toBe('so cùng kỳ T11');
    expect(cmpLabelOf('prev', '2026-12', false)).toBe('so T11');
    expect(cmpLabelOf('prev', '2027-01', false)).toBe('so T12');
    expect(cmpLabelOf('yoy', '2026-12', true)).toBe('so T12 năm trước');
  });
});
