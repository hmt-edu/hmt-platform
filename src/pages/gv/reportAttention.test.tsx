// B-30-36: thẻ «Lớp cần chú ý» ở tab Lớp học của Báo cáo (GV2-07_lop_hoc; app.teacher_report_content_attention, migration 769).
import { cleanup, fireEvent, render, screen, within } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { AttentionClassesTile } from './reportExtras';
import {
  asClassAttention,
  attentionReasonText,
  attentionRuleText,
  type ClassAttention,
} from './reportAttentionLogic';

afterEach(cleanup);

const data: ClassAttention = {
  attendance_rate_min: 70,
  homework_rate_min: 70,
  classes: [
    {
      class_id: 'c1',
      class_code: 'CS4-2627-TOAN-K06-CB-A-001',
      attendance_rate: 92.5,
      homework_rate: 50,
      reasons: ['BTVN_THAP'],
    },
    {
      class_id: 'c2',
      class_code: 'CS4-2627-TOAN-K08-CB-A-002',
      attendance_rate: 65.5,
      homework_rate: 60,
      reasons: ['CHUYEN_CAN_THAP', 'BTVN_THAP'],
    },
  ],
};

describe('Lớp cần chú ý: đặt chữ', () => {
  it('chỉ nhận câu trả lời có attention.classes', () => {
    expect(asClassAttention({ month: '2026-11-01', attention: data })).toEqual(data);
    expect(asClassAttention({ month: '2026-11-01' })).toBeUndefined();
    expect(asClassAttention(null)).toBeUndefined();
  });

  it('lý do theo đúng mã máy chủ trả, kèm tỉ lệ của lớp', () => {
    expect(attentionReasonText(data.classes[0]!)).toBe('làm BTVN 50,0%');
    expect(attentionReasonText(data.classes[1]!)).toBe('chuyên cần 65,5%, làm BTVN 60,0%');
  });

  it('câu ngưỡng lấy số từ máy chủ (tham số QT-09), không giữ số cố định', () => {
    expect(attentionRuleText(data)).toContain('chuyên cần dưới 70%');
    expect(
      attentionRuleText({ ...data, attendance_rate_min: 85, homework_rate_min: 40 }),
    ).toContain('chuyên cần dưới 85% hoặc làm BTVN dưới 40%');
  });
});

describe('Lớp cần chú ý: ô hiển thị', () => {
  it('có lớp: số lớp, từng mã lớp kèm lý do, câu ngưỡng', () => {
    render(<AttentionClassesTile state={{ status: 'ok', data }} />);
    const tile = screen.getByRole('region', { name: 'Lớp cần chú ý' });
    expect(within(tile).getByText('2')).toBeTruthy();
    expect(within(tile).getByText('CS4-2627-TOAN-K06-CB-A-001')).toBeTruthy();
    expect(within(tile).getByText('· chuyên cần 65,5%, làm BTVN 60,0%')).toBeTruthy();
    expect(within(tile).getByText(/Ngưỡng do Admin đặt/)).toBeTruthy();
  });

  it('không có lớp: số 0 và câu rỗng rõ ràng', () => {
    render(<AttentionClassesTile state={{ status: 'ok', data: { ...data, classes: [] } }} />);
    const tile = screen.getByRole('region', { name: 'Lớp cần chú ý' });
    expect(within(tile).getByText('0')).toBeTruthy();
    expect(within(tile).getByText('Không có lớp nào dưới ngưỡng.')).toBeTruthy();
  });

  it('đang tải và lỗi có «Thử lại»', () => {
    const { rerender } = render(<AttentionClassesTile state={{ status: 'loading' }} />);
    expect(screen.getByRole('status').textContent).toBe('Đang tải…');
    const onRetry = vi.fn();
    rerender(<AttentionClassesTile state={{ status: 'error', onRetry }} />);
    expect(screen.getByText('Chưa tải được lớp cần chú ý.')).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Thử lại' }));
    expect(onRetry).toHaveBeenCalledTimes(1);
  });

  it('R-GV-13: không có SĐT, phụ huynh, tiền trong ô', () => {
    render(<AttentionClassesTile state={{ status: 'ok', data }} />);
    const text = screen.getByRole('region', { name: 'Lớp cần chú ý' }).textContent ?? '';
    expect(text).not.toMatch(/phụ huynh|SĐT|điện thoại|đồng|₫/i);
  });
});
