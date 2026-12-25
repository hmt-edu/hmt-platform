// Tester #1988: «Bật lại» ở dải đang tắt tiếng gặp lỗi mạng thì im lặng. Phải báo lỗi như hộp Tiếng chuông.
import { act, fireEvent, render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { ToastContext, type ToastInput } from '../ui/toastContext';
import type { NotificationCenterValue } from './notificationCenterContext';
import { MutedStrip } from './NotificationSoundSettings';

describe('dải Đang tắt tiếng: nút Bật lại', () => {
  it('lỗi mạng khi Bật lại thì báo lỗi, không im lặng', async () => {
    const toasts: ToastInput[] = [];
    const now = new Date('2026-12-25T06:00:00Z');
    const center: NotificationCenterValue = {
      volume: 60,
      muteUntil: new Date('2026-12-25T17:00:00Z'),
      savePref: vi.fn().mockRejectedValue(new TypeError('Failed to fetch')),
      preview: vi.fn(),
      blocked: false,
      enableSound: vi.fn(),
    };
    render(
      <ToastContext.Provider value={(t) => toasts.push(t)}>
        <MutedStrip center={center} now={now} />
      </ToastContext.Provider>,
    );
    expect(screen.getByText(/Đang tắt tiếng tới 00:00/)).toBeTruthy();
    await act(async () => {
      fireEvent.click(screen.getByRole('button', { name: 'Bật lại' }));
      await Promise.resolve();
    });
    expect(center.savePref).toHaveBeenCalledWith(60, null);
    expect(toasts).toHaveLength(1);
    expect(toasts[0]?.tone).toBe('danger');
  });
});
