import { act, cleanup, render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { AttendanceHero } from './AttendanceHero';
import { clockText, isHeroState, secondsRemaining, type HeroState } from './attendanceClock';

afterEach(() => {
  cleanup();
  vi.useRealTimers();
});

const show = (state: HeroState, secondsLeft: number | null, onExpire = () => undefined) =>
  render(
    <MemoryRouter>
      <AttendanceHero
        state={state}
        secondsLeft={secondsLeft}
        receivedAt={Date.now()}
        to="/gv/buoi/b/diem-danh"
        onExpire={onExpire}
      />
    </MemoryRouter>,
  );

describe('đồng hồ điểm danh', () => {
  it('đổi giây ra chữ; đếm lùi từ số giây máy chủ, không âm', () => {
    expect(clockText(900)).toBe('15:00');
    expect(clockText(45)).toBe('00:45');
    expect(clockText(7500)).toBe('2:05:00');
    expect(secondsRemaining(60, 1000, 31_500)).toBe(30);
    expect(secondsRemaining(10, 0, 60_000)).toBe(0);
    expect(isHeroState('DA_DIEM_DANH')).toBe(false);
    expect(isHeroState(null)).toBe(false);
  });

  it('đến giờ: đếm lùi, bấm nút vào Điểm danh, hết giờ thì hỏi lại máy chủ một lần', () => {
    vi.useFakeTimers();
    const onExpire = vi.fn();
    show('DEN_GIO', 3, onExpire);
    expect(screen.getByRole('timer').textContent).toBe('00:03');
    expect(screen.getByRole('link', { name: 'Điểm danh' }).getAttribute('href')).toBe(
      '/gv/buoi/b/diem-danh',
    );
    act(() => {
      vi.advanceTimersByTime(5000);
    });
    expect(screen.getByRole('timer').textContent).toBe('00:00');
    expect(onExpire).toHaveBeenCalledTimes(1);
  });

  it('quá hạn: không đếm, ghi «Quá hạn điểm danh», vẫn vào điểm danh được', () => {
    show('QUA_HAN', null);
    expect(screen.queryByRole('timer')).toBeNull();
    expect(screen.getByText('Quá hạn điểm danh')).toBeTruthy();
    expect(screen.getByRole('link', { name: 'Điểm danh' })).toBeTruthy();
  });
});
