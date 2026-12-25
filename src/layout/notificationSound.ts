// Tiếng chuông và ô nổi thông báo (Q-197; khung HOP-THU khung-chuong: o_noi, o_noi_gop, tieng_ca_nhan, tieng_dang_tat, bi_chan_tieng).
// Máy chủ (app.notification_poll, mig 1106) quyết dòng nào kêu (play_sound: loại đang bật Kêu, chưa đọc, người dùng không tắt tiếng
// hoặc loại Bắt buộc) và mã tiếng. Ở đây chỉ còn ba luật của trình duyệt:
//   (1) nhiều dòng mới về cùng lúc thì kêu MỘT lần, một ô nổi gộp;
//   (2) mở nhiều tab thì chỉ MỘT tab kêu và hiện ô nổi;
//   (3) trình duyệt chặn tự phát tiếng thì không kêu, báo để hiện dải «Bật tiếng»; bấm nút là mở khoá.
// Lần đầu mở trang không kêu cho thông báo cũ: lần hỏi đầu gửi mốc rỗng, máy chủ chỉ trả số chưa đọc.

import { vnDayBounds } from '../lib/vnDay';

/** Một dòng mới từ app.notification_poll. */
export interface PollItem {
  id: string;
  kind: string;
  title: string;
  entity_type: string | null;
  entity_id: string | null;
  ref_kind: string | null;
  created_at: string;
  play_sound: boolean;
  sound_code: string | null;
}

/** Kết quả app.notification_poll. */
export interface PollResult {
  next_since: string;
  unread: number;
  more: boolean;
  /** Âm lượng 0..100 của người dùng. */
  volume: number;
  /** Đang tắt tiếng tới lúc nào (null: không tắt). */
  mute_until: string | null;
  items: PollItem[];
}

export interface ChimeBatch {
  /** Dòng chưa thấy ở lần hỏi trước (máy chủ lùi mốc 10 giây nên có thể trả trùng). */
  fresh: PollItem[];
  /** Có kêu lần này không (luật 1: một lần cho cả lô). */
  chime: boolean;
  /** Mã tiếng của dòng kêu mới nhất. */
  sound: string | null;
  /** Khoá của lô để các tab giành quyền kêu (luật 2). */
  key: string | null;
}

/** Luật (1): bỏ dòng đã thấy; cả lô kêu một lần theo tiếng của dòng kêu mới nhất. */
export function pickBatch(items: PollItem[], seen: ReadonlySet<string>): ChimeBatch {
  const fresh = items.filter((i) => !seen.has(i.id));
  const loud = fresh.filter((i) => i.play_sound);
  const newest = loud.reduce<PollItem | null>(
    (m, i) => (m === null || i.created_at > m.created_at ? i : m),
    null,
  );
  const last = fresh.reduce<PollItem | null>(
    (m, i) => (m === null || `${i.created_at}|${i.id}` > `${m.created_at}|${m.id}` ? i : m),
    null,
  );
  return {
    fresh,
    chime: newest !== null,
    sound: newest?.sound_code ?? null,
    key: last ? `${last.created_at}|${last.id}` : null,
  };
}

/** Chữ ô nổi gộp (khung o_noi_gop): cùng một loại thì «5 cơ hội mới», khác loại thì «5 thông báo mới». */
export function batchTitle(fresh: PollItem[], kindName: (kind: string) => string | null): string {
  const first = fresh[0];
  if (!first) return '';
  if (fresh.length === 1) return first.title;
  const same = fresh.every((i) => i.kind === first.kind);
  const name = same ? kindName(first.kind) : null;
  return name ? `${fresh.length} ${name.toLocaleLowerCase('vi')}` : `${fresh.length} thông báo mới`;
}

/** Tiêu đề tab có số chưa đọc: «(3) HMT» (kịch bản mục 1). Bỏ số cũ trước khi ghép. */
export function titleWithCount(title: string, count: number): string {
  const base = title.replace(/^\(\d+\)\s+/, '');
  return count > 0 ? `(${count}) ${base}` : base;
}

const MINUTE_MS = 60_000; // allow-number: số mili giây trong một phút

/**
 * Tắt tiếng tạm (khung tieng_ca_nhan): 30 phút, 1 giờ, tới hết ngày. «Tới hết ngày» là 00:00 hôm sau theo giờ Việt Nam, không theo múi
 * giờ của máy (Tester #1988: máy đặt múi giờ khác thì tắt sai giờ).
 */
export function muteUntil(choice: '30m' | '1h' | 'today', now: Date): Date {
  if (choice === '30m') return new Date(now.getTime() + 30 * MINUTE_MS); // allow-number: lựa chọn 30 phút theo khung
  if (choice === '1h') return new Date(now.getTime() + 60 * MINUTE_MS); // allow-number: lựa chọn 1 giờ theo khung
  return vnDayBounds(now).end;
}

// ---------------------------------------------------------------------------------------------------------------
// Luật (2): một tab kêu. Mốc đã kêu chung cho mọi tab (localStorage); tab nào ghi được mốc mới thì kêu và hiện ô nổi.
// Có Web Locks thì giành trong khoá để hai tab cùng lúc không cùng kêu.

export interface ChimeStore {
  get(key: string): string | null;
  set(key: string, value: string): void;
}

export const CHIME_MARK_KEY = 'hmt:chuong:moc-da-keu';

/** Giành quyền kêu cho lô có khoá `key`: đúng một lần cho mỗi khoá trên mọi tab dùng chung store. */
export function claimChime(store: ChimeStore, key: string): boolean {
  const done = store.get(CHIME_MARK_KEY);
  if (done !== null && done >= key) return false;
  store.set(CHIME_MARK_KEY, key);
  return true;
}

/** Giành trong khoá Web Locks nếu trình duyệt có; không thì giành thẳng. */
export async function claimChimeLocked(store: ChimeStore, key: string): Promise<boolean> {
  const locks = typeof navigator === 'undefined' ? undefined : navigator.locks;
  if (!locks) return claimChime(store, key);
  return locks.request('hmt-chuong-keu', () => claimChime(store, key));
}

/** localStorage làm store; trình duyệt chặn lưu trữ thì mỗi tab tự kêu (không chặn thông báo). */
export const browserStore: ChimeStore = {
  get: (k) => {
    try {
      return window.localStorage.getItem(k);
    } catch {
      return null;
    }
  },
  set: (k, v) => {
    try {
      window.localStorage.setItem(k, v);
    } catch {
      // Trình duyệt chặn lưu trữ: bỏ qua.
    }
  },
};

// ---------------------------------------------------------------------------------------------------------------
// Luật (3): phát tiếng bằng Web Audio, tự tạo nốt (không dùng tệp, không nhạc có bản quyền). Bị chặn thì báo 'blocked'.

export type ChimeResult = 'played' | 'blocked';

/**
 * Bộ nốt theo mã danh mục NOTIFICATION_SOUND (mig 1106): CHUONG, DING, NHE, GAP. Cao độ, độ dài là kiểu tiếng, không phải số nghiệp vụ.
 * Mã lạ (danh mục thêm mã mới khi giao diện chưa có bộ nốt) dùng CHUONG.
 */
export const CHIME_TONES: Record<string, { freq: number[]; ms: number; wave: OscillatorType }> = {
  CHUONG: { freq: [880, 1320], ms: 160, wave: 'sine' }, // allow-number: cao độ (Hz), độ dài nốt (ms)
  DING: { freq: [1568], ms: 260, wave: 'triangle' }, // allow-number: cao độ (Hz), độ dài nốt (ms)
  NHE: { freq: [660, 880], ms: 200, wave: 'sine' }, // allow-number: cao độ (Hz), độ dài nốt (ms)
  GAP: { freq: [988, 988, 988], ms: 110, wave: 'square' }, // allow-number: cao độ (Hz), độ dài nốt (ms)
};
export const DEFAULT_TONE = 'CHUONG';

const MS_PER_S = 1000; // allow-number: đổi mili giây sang giây cho Web Audio
const PERCENT = 100; // allow-number: âm lượng phần trăm sang hệ số 0..1
const GAP_FACTOR = 1.25; // allow-number: khoảng nghỉ giữa hai nốt so với độ dài nốt

export class ChimePlayer {
  private ctx: AudioContext | null = null;

  private context(): AudioContext | null {
    if (this.ctx) return this.ctx;
    if (typeof window === 'undefined') return null;
    const Ctor =
      window.AudioContext ??
      (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
    this.ctx = Ctor ? new Ctor() : null;
    return this.ctx;
  }

  /** Trình duyệt đang chặn (chưa có thao tác người dùng trên trang). */
  get blocked(): boolean {
    const ctx = this.context();
    return !ctx || ctx.state !== 'running';
  }

  /** Gọi trong sự kiện bấm (nút «Bật tiếng», «Nghe thử», hoặc lần bấm đầu trên trang): mở khoá phát tiếng. */
  async unlock(): Promise<boolean> {
    const ctx = this.context();
    if (!ctx) return false;
    try {
      await ctx.resume();
    } catch {
      return false;
    }
    return ctx.state === 'running';
  }

  /** Kêu một lần. volume 0..100. Bị chặn thì trả 'blocked', không ném lỗi. */
  play(volume: number, sound: string | null): ChimeResult {
    const ctx = this.context();
    const tone = CHIME_TONES[sound ?? DEFAULT_TONE] ?? CHIME_TONES[DEFAULT_TONE];
    if (!ctx || ctx.state !== 'running' || !tone) return 'blocked';
    const gain = ctx.createGain();
    gain.gain.value = Math.min(1, Math.max(0, volume / PERCENT));
    gain.connect(ctx.destination);
    tone.freq.forEach((f, i) => {
      const osc = ctx.createOscillator();
      osc.type = tone.wave;
      osc.frequency.value = f;
      osc.connect(gain);
      const start = ctx.currentTime + (i * tone.ms * GAP_FACTOR) / MS_PER_S;
      osc.start(start);
      osc.stop(start + tone.ms / MS_PER_S);
    });
    return 'played';
  }
}

/** Một trình phát dùng chung cả trang (một AudioContext). */
export const chimePlayer = new ChimePlayer();

/** «14:30» theo giờ Việt Nam. */
export function muteLabel(until: Date): string {
  return until.toLocaleTimeString('en-GB', {
    timeZone: 'Asia/Ho_Chi_Minh',
    hour: '2-digit',
    minute: '2-digit',
  });
}
