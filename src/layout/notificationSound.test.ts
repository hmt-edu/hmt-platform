import { describe, expect, it } from 'vitest';
import {
  CHIME_MARK_KEY,
  CHIME_TONES,
  chimeSchedule,
  batchTitle,
  claimChime,
  muteUntil,
  pickBatch,
  titleWithCount,
  type ChimeStore,
  type PollItem,
} from './notificationSound';

const item = (id: string, created_at: string, over: Partial<PollItem> = {}): PollItem => ({
  id,
  kind: 'CO_HOI_MOI',
  title: `Cơ hội mới ${id}`,
  entity_type: 'OPPORTUNITY',
  entity_id: id,
  ref_kind: null,
  created_at,
  play_sound: true,
  sound_code: 'CHUONG',
  ...over,
});

function memoryStore(): ChimeStore {
  const m = new Map<string, string>();
  return { get: (k) => m.get(k) ?? null, set: (k, v) => void m.set(k, v) };
}

describe('tiếng chuông và ô nổi thông báo (Q-197)', () => {
  it('năm thông báo về cùng lúc thì kêu một lần, ô nổi biết đủ 5 cái', () => {
    const rows = ['1', '2', '3', '4', '5'].map((i) => item(i, `2026-12-25T06:0${i}:00Z`));
    const b = pickBatch(rows, new Set());
    expect(b.chime).toBe(true);
    expect(b.fresh).toHaveLength(5);
    expect(b.key).toBe('2026-12-25T06:05:00Z|5');
  });

  it('dòng đã thấy ở lần hỏi trước (máy chủ lùi mốc) không kêu lại', () => {
    const b = pickBatch([item('a', '2026-12-25T06:00:00Z')], new Set(['a']));
    expect(b).toEqual({ fresh: [], chime: false, sound: null, key: null });
  });

  it('máy chủ báo không kêu (loại tắt Kêu, đã đọc, đang tắt tiếng) thì chỉ hiện ô nổi, không kêu', () => {
    const b = pickBatch([item('a', '2026-12-25T06:01:00Z', { play_sound: false })], new Set());
    expect(b.chime).toBe(false);
    expect(b.fresh).toHaveLength(1);
  });

  it('tiếng theo dòng kêu mới nhất trong lô', () => {
    const b = pickBatch(
      [
        item('a', '2026-12-25T06:01:00Z', { sound_code: 'DING' }),
        item('b', '2026-12-25T06:02:00Z', { sound_code: 'GAP' }),
        item('c', '2026-12-25T06:03:00Z', { sound_code: 'NHE', play_sound: false }),
      ],
      new Set(),
    );
    expect(b.sound).toBe('GAP');
  });

  it('có đủ bộ nốt cho 4 mã tiếng của danh mục NOTIFICATION_SOUND', () => {
    expect(Object.keys(CHIME_TONES).sort()).toEqual(['CHUONG', 'DING', 'GAP', 'NHE']);
  });

  it('tiếng mặc định «ting ting»: hai tiếng 1760 Hz lúc 0 giây và 2217 Hz lúc 0,17 giây, mỗi tiếng 3 dao động (Chat 14:33 27/12)', () => {
    const n = chimeSchedule(null);
    expect(n).toHaveLength(6);
    expect(n.filter((x) => x.start === 0).map((x) => x.freq)).toEqual([1760, 3520, 1760 * 2.76]);
    expect(n.filter((x) => x.start === 0.17).map((x) => x.freq)).toEqual([2217, 4434, 2217 * 2.76]);
    expect(n.map((x) => x.decay)).toEqual([0.16, 0.09, 0.05, 0.16, 0.09, 0.05]);
    // Cả hai tiếng xong trong khoảng 0,9 giây (dừng dao động cuối dưới 1 giây).
    expect(Math.max(...n.map((x) => x.stop))).toBeLessThan(1);
    // Tổng độ lớn một tiếng không quá 1 (không vỡ tiếng ở âm lượng 100).
    expect(n.filter((x) => x.start === 0).reduce((t, x) => t + x.amp, 0)).toBeCloseTo(1);
  });

  it('mọi mã tiếng cùng âm sắc, chỉ khác cao độ; mã lạ dùng tiếng mặc định', () => {
    const ratios = (code: string) =>
      chimeSchedule(code).map(
        (x) => x.freq / (CHIME_TONES[code]?.freq[x.start === 0 ? 0 : 1] ?? 1),
      );
    for (const code of Object.keys(CHIME_TONES)) expect(ratios(code)).toEqual(ratios('CHUONG'));
    expect(chimeSchedule('MA_LA')).toEqual(chimeSchedule('CHUONG'));
  });

  it('nhiều tab: chỉ tab giành được lô đầu tiên kêu và hiện ô nổi', () => {
    const store = memoryStore();
    expect(claimChime(store, '2026-12-25T06:05:00Z|5')).toBe(true);
    expect(claimChime(store, '2026-12-25T06:05:00Z|5')).toBe(false);
    expect(claimChime(store, '2026-12-25T06:04:00Z|4')).toBe(false);
    expect(store.get(CHIME_MARK_KEY)).toBe('2026-12-25T06:05:00Z|5');
    expect(claimChime(store, '2026-12-25T06:06:00Z|6')).toBe(true);
  });

  it('ô nổi: một cái ghi tiêu đề; cùng loại «5 cơ hội mới»; khác loại «2 thông báo mới»', () => {
    const name = (k: string) => (k === 'CO_HOI_MOI' ? 'Cơ hội mới' : null);
    expect(batchTitle([item('a', 'x')], name)).toBe('Cơ hội mới a');
    const five = ['1', '2', '3', '4', '5'].map((i) => item(i, 'x'));
    expect(batchTitle(five, name)).toBe('5 cơ hội mới');
    expect(batchTitle([item('a', 'x'), item('b', 'x', { kind: 'TICKET_MOI' })], name)).toBe(
      '2 thông báo mới',
    );
  });

  it('tiêu đề tab có số chưa đọc, không chồng số cũ', () => {
    expect(titleWithCount('HMT', 1)).toBe('(1) HMT');
    expect(titleWithCount('(1) HMT', 5)).toBe('(5) HMT');
    expect(titleWithCount('(5) HMT', 0)).toBe('HMT');
  });

  it('tắt tiếng 30 phút, 1 giờ, tới hết ngày', () => {
    const now = new Date('2026-12-25T06:00:00Z'); // 13:00 giờ VN
    expect(muteUntil('30m', now).getTime() - now.getTime()).toBe(30 * 60_000);
    expect(muteUntil('1h', now).getTime() - now.getTime()).toBe(60 * 60_000);
    // Tester #1988: «Tới hết ngày» là 00:00 26/12 giờ VN (17:00 UTC 25/12), không theo múi giờ của máy.
    expect(muteUntil('today', now).toISOString()).toBe('2026-12-25T17:00:00.000Z');
    // 23:30 giờ VN (16:30 UTC): vẫn tới 00:00 hôm sau giờ VN.
    expect(muteUntil('today', new Date('2026-12-25T16:30:00Z')).toISOString()).toBe(
      '2026-12-25T17:00:00.000Z',
    );
  });
});
