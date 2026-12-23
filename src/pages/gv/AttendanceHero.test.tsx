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
    // Ra soát 20:55 16/12: buổi còn hơn một ngày không hiện «80:35:22» mà ghi số ngày.
    expect(clockText(80 * 3600 + 35 * 60 + 22)).toBe('3 ngày 08:35:22');
    expect(clockText(86_400)).toBe('1 ngày 00:00:00');
    expect(clockText(86_399)).toBe('23:59:59');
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

describe('vòng quanh nút «Điểm danh» (artifact S03, S03b; Chat 23:30 15/12 việc 3)', () => {
  const halos = (c: HTMLElement) => c.querySelectorAll('a span[aria-hidden="true"]').length;
  const arcs = (c: HTMLElement) => c.querySelectorAll('svg[viewBox="0 0 300 300"] circle').length;
  it('còn điểm danh được: vòng cam loang và hai lớp hào quang', () => {
    for (const state of ['CHUA_DEN_GIO', 'DEN_GIO', 'SAP_HET_HAN'] as const) {
      const { container, unmount } = show(state, 600);
      expect(arcs(container)).toBe(2);
      expect(halos(container)).toBe(2);
      unmount();
    }
  });
  it('quá hạn: chỉ còn vòng nền xám, không hào quang', () => {
    const { container } = show('QUA_HAN', null);
    expect(arcs(container)).toBe(1);
    expect(halos(container)).toBe(0);
  });
});

it('quá hạn: nút xám LẠNH đúng dải màu canvas S03b (Chat 10:50 17/12)', () => {
  show('QUA_HAN', null);
  const link = screen.getByRole('link', { name: /Điểm danh/ });
  expect(link.className).toContain('var(--gv-cool-300)');
  expect(link.className).not.toContain('var(--neutral-500)');
});
