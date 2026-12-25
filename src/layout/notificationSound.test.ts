import { describe, expect, it } from 'vitest';
import {
  CHIME_MARK_KEY,
  claimChime,
  clampVolume,
  decideChime,
  muteUntil,
  titleWithCount,
  type ChimeStore,
} from './notificationSound';

const row = (id: string, created_at: string, kind = 'CO_HOI_MOI') => ({ id, kind, created_at });
const all = () => true;

function memoryStore(): ChimeStore {
  const m = new Map<string, string>();
  return { get: (k) => m.get(k) ?? null, set: (k, v) => void m.set(k, v) };
}

describe('tiếng chuông thông báo (Q-197)', () => {
  it('lần đầu mở trang không kêu cho thông báo cũ, chỉ đặt mốc', () => {
    const d = decideChime([row('a', '2026-12-25T06:00:00Z')], null, {
      now: 0,
      mutedUntil: null,
      canChime: all,
    });
    expect(d).toEqual({ chime: false, fresh: [], mark: '2026-12-25T06:00:00Z' });
  });

  it('năm thông báo về cùng lúc thì kêu một lần, ô nổi biết đủ 5 cái', () => {
    const rows = ['1', '2', '3', '4', '5'].map((i) => row(i, `2026-12-25T06:0${i}:00Z`));
    const d = decideChime(rows, '2026-12-25T06:00:00Z', {
      now: 0,
      mutedUntil: null,
      canChime: all,
    });
    expect(d.chime).toBe(true);
    expect(d.fresh).toHaveLength(5);
    expect(d.mark).toBe('2026-12-25T06:05:00Z');
  });

  it('dòng cũ đã qua mốc không kêu lại', () => {
    const d = decideChime([row('a', '2026-12-25T06:00:00Z')], '2026-12-25T06:00:00Z', {
      now: 0,
      mutedUntil: null,
      canChime: all,
    });
    expect(d.chime).toBe(false);
  });

  it('đang tắt tiếng thì không kêu nhưng vẫn dời mốc, hết tắt không kêu bù', () => {
    const d = decideChime([row('a', '2026-12-25T06:01:00Z')], '2026-12-25T06:00:00Z', {
      now: 100,
      mutedUntil: 200,
      canChime: all,
    });
    expect(d.chime).toBe(false);
    expect(d.mark).toBe('2026-12-25T06:01:00Z');
  });

  it('loại không bật «Kêu» ở cấu hình thì không kêu', () => {
    const d = decideChime([row('a', '2026-12-25T06:01:00Z', 'KHAC')], '2026-12-25T06:00:00Z', {
      now: 0,
      mutedUntil: null,
      canChime: (k) => k === 'CO_HOI_MOI',
    });
    expect(d.chime).toBe(false);
    expect(d.fresh).toHaveLength(1);
  });

  it('nhiều tab: chỉ tab giành được mốc đầu tiên kêu', () => {
    const store = memoryStore();
    expect(claimChime(store, '2026-12-25T06:05:00Z')).toBe(true);
    expect(claimChime(store, '2026-12-25T06:05:00Z')).toBe(false);
    expect(claimChime(store, '2026-12-25T06:04:00Z')).toBe(false);
    expect(store.get(CHIME_MARK_KEY)).toBe('2026-12-25T06:05:00Z');
    expect(claimChime(store, '2026-12-25T06:06:00Z')).toBe(true);
  });

  it('tiêu đề tab có số chưa đọc, không chồng số cũ', () => {
    expect(titleWithCount('HMT', 1)).toBe('(1) HMT');
    expect(titleWithCount('(1) HMT', 5)).toBe('(5) HMT');
    expect(titleWithCount('(5) HMT', 0)).toBe('HMT');
  });

  it('tắt tiếng 30 phút, 1 giờ, tới hết ngày', () => {
    const now = new Date(2026, 11, 25, 13, 0, 0);
    expect(muteUntil('30m', now) - now.getTime()).toBe(30 * 60_000);
    expect(muteUntil('1h', now) - now.getTime()).toBe(60 * 60_000);
    expect(new Date(muteUntil('today', now)).getDate()).toBe(26);
    expect(new Date(muteUntil('today', now)).getHours()).toBe(0);
  });

  it('âm lượng lưu sai thì về mặc định, ngoài 0..1 thì kẹp lại', () => {
    expect(clampVolume('0.4', 0.8)).toBe(0.4);
    expect(clampVolume('abc', 0.8)).toBe(0.8);
    expect(clampVolume(3, 0.8)).toBe(1);
    expect(clampVolume(-1, 0.8)).toBe(0);
    expect(clampVolume(null, 0.8)).toBe(0.8);
  });
});
