// Soi UX CSKH dòng 36 (mig 1043): hộp Tạo phiếu Hoàn học phí không hiện số tiền dự kiến, thiếu giá thì bấm Tạo mới biết.
import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { StopMoneyTable } from './StopMoneyPreviewSection';
import { refundPreviewArgs, type StopMoneyPreview } from './businessTaskForm';

describe('xem trước tiền hoàn khi tạo phiếu', () => {
  it('chỉ gọi máy chủ khi đủ ghi danh, loại; hoàn một phần cần giờ lớn hơn 0', () => {
    const base = { enrollmentId: 'e1', refundKind: 'TOAN_BO' as const, refundHours: '' };
    expect(refundPreviewArgs(base)).toEqual({ enrollmentId: 'e1', kind: 'TOAN_BO', hours: null });
    expect(refundPreviewArgs({ ...base, enrollmentId: '' })).toBeNull();
    expect(refundPreviewArgs({ ...base, refundKind: '' })).toBeNull();
    expect(refundPreviewArgs({ ...base, refundKind: 'MOT_PHAN', refundHours: '' })).toBeNull();
    expect(refundPreviewArgs({ ...base, refundKind: 'MOT_PHAN', refundHours: '2,5' })).toEqual({
      enrollmentId: 'e1',
      kind: 'MOT_PHAN',
      hours: 2.5,
    });
  });

  it('thiếu giá: hiện câu của máy chủ ngay, không chỉ mã lỗi', () => {
    const d: StopMoneyPreview = {
      task_type: 'HOAN_PHI',
      paid_amount: null,
      fee_percent: null,
      fee_amount: null,
      unit_price_net: null,
      refund_amount: null,
      refund_error: 'HMT_HOAN_PHI_KHONG_CO_DON',
      refund_error_message:
        'Ghi danh này không có dòng đơn nên chưa tính được tiền hoàn (cần giá).',
    };
    render(<StopMoneyTable d={d} taskType="HOAN_PHI" />);
    expect(screen.getByText(/không có dòng đơn nên chưa tính được tiền hoàn/)).toBeTruthy();
    expect(screen.queryByText(/HMT_HOAN_PHI_KHONG_CO_DON/)).toBeNull();
  });
});
