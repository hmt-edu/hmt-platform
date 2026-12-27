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
 * Tiếng «ting ting» (anh Trường 14:32 27/12): hai tiếng chuông nhỏ, tổng hợp bằng Web Audio (không tệp, không nhạc có bản quyền).
 * Mọi mã danh mục NOTIFICATION_SOUND (mig 1106: CHUONG, DING, NHE, GAP) cùng một âm sắc, chỉ khác cao độ hai tiếng (Hz).
 * Mã lạ (danh mục thêm mã mới khi giao diện chưa có cao độ) dùng CHUONG. Cao độ, thời gian là kiểu tiếng, không phải số nghiệp vụ.
 */
export const CHIME_TONES: Record<string, { freq: [number, number] }> = {
  CHUONG: { freq: [1760, 2217] }, // allow-number: cao độ (Hz) hai tiếng, tiếng mặc định theo Chat 14:33 27/12
  DING: { freq: [1568, 1976] }, // allow-number: cao độ (Hz), thấp hơn một nấc để phân biệt
  NHE: { freq: [1319, 1661] }, // allow-number: cao độ (Hz), trầm hơn, nghe nhẹ
  GAP: { freq: [2093, 2637] }, // allow-number: cao độ (Hz), cao hơn, nghe gấp
};
export const DEFAULT_TONE = 'CHUONG';

/**
 * Âm sắc một tiếng chuông: ba dao động sin (bội số tần số, độ lớn, thời gian tắt dần tính bằng giây, tắt theo hàm mũ).
 * Tiếng thứ hai vào sau STRIKE_GAP_S giây; mỗi dao động vào tiếng trong ATTACK_S giây.
 */
export const CHIME_PARTIALS: { ratio: number; amp: number; decay: number }[] = [
  { ratio: 1, amp: 1, decay: 0.16 }, // allow-number: âm sắc chuông (bội số, độ lớn, giây tắt dần)
  { ratio: 2, amp: 0.15, decay: 0.09 }, // allow-number: âm sắc chuông
  { ratio: 2.76, amp: 0.35, decay: 0.05 }, // allow-number: âm sắc chuông
];
export const STRIKE_GAP_S = 0.17; // allow-number: tiếng 2 vào sau 0,17 giây
const ATTACK_S = 0.003; // allow-number: vào tiếng 3 ms
const DECAY_SPAN = 5; // allow-number: dừng dao động sau 5 lần thời gian tắt dần (gần như im)
const PERCENT = 100; // allow-number: âm lượng phần trăm sang hệ số 0..1
const AMP_TOTAL = CHIME_PARTIALS.reduce((t, p) => t + p.amp, 0);

/** Lịch phát của một lần kêu (để kiểm thử không cần âm thanh): mỗi dao động có tần số, độ lớn, lúc vào, thời gian tắt dần, lúc dừng. */
export function chimeSchedule(sound: string | null) {
  const tone = CHIME_TONES[sound ?? DEFAULT_TONE] ?? CHIME_TONES[DEFAULT_TONE];
  return (tone?.freq ?? []).flatMap((f, i) =>
    CHIME_PARTIALS.map((p) => {
      const start = i * STRIKE_GAP_S;
      return {
        freq: f * p.ratio,
        amp: p.amp / AMP_TOTAL,
        start,
        decay: p.decay,
        stop: start + ATTACK_S + DECAY_SPAN * p.decay,
      };
    }),
  );
}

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

  /** Kêu một lần («ting ting»). volume 0..100. Bị chặn thì trả 'blocked', không ném lỗi. */
  play(volume: number, sound: string | null): ChimeResult {
    const ctx = this.context();
    if (!ctx || ctx.state !== 'running') return 'blocked';
    const master = ctx.createGain();
    master.gain.value = Math.min(1, Math.max(0, volume / PERCENT));
    master.connect(ctx.destination);
    const now = ctx.currentTime;
    for (const n of chimeSchedule(sound)) {
      const osc = ctx.createOscillator();
      osc.type = 'sine';
      osc.frequency.value = n.freq;
      const env = ctx.createGain();
      const t0 = now + n.start;
      env.gain.setValueAtTime(0, t0);
      env.gain.linearRampToValueAtTime(n.amp, t0 + ATTACK_S);
      env.gain.setTargetAtTime(0, t0 + ATTACK_S, n.decay);
      osc.connect(env);
      env.connect(master);
      osc.start(t0);
      osc.stop(now + n.stop);
    }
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
