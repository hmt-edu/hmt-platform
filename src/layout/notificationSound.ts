// Phát tiếng chuông thông báo (Q-197, kịch bản HOP-THU KICH-BAN/CHUONG-THONG-BAO.md mục 1, 2, 5, 6). Chỉ bản máy tính (Q-195).
// Ba luật: (1) nhiều thông báo mới về cùng lúc thì kêu MỘT lần; (2) mở nhiều tab thì chỉ MỘT tab kêu;
// (3) trình duyệt chặn tự phát tiếng thì không kêu, báo để giao diện hiện dải «Bật tiếng»; bấm nút là mở khoá.
// Tắt tiếng tạm và âm lượng là chỉnh của từng người, lưu ở trình duyệt. Loại nào được kêu là cấu hình máy chủ (truyền vào canChime).
// Giao diện chuông chờ khung Design; file này chưa gắn vào NotificationBell.

/** Một thông báo chưa đọc tối thiểu để quyết định kêu. */
export interface ChimeCandidate {
  id: string;
  kind: string;
  created_at: string;
}

export interface ChimeDecision {
  /** Có kêu lần này không. */
  chime: boolean;
  /** Số thông báo mới (để ô nổi ghi «5 cơ hội mới»). */
  fresh: ChimeCandidate[];
  /** Mốc mới để lần sau chỉ xét thông báo sau mốc này (ISO). */
  mark: string | null;
}

/**
 * Luật (1): chỉ xét thông báo tạo sau mốc đã kêu; cả lô kêu một lần.
 * Lần đầu mở trang (mark null) không kêu cho thông báo cũ, chỉ đặt mốc (kịch bản mục 3: không kêu lại dòng cũ).
 * Đang tắt tiếng tạm thì vẫn dời mốc (hết tắt tiếng không kêu bù), số trên chuông vẫn tăng (mục 5).
 */
export function decideChime(
  rows: ChimeCandidate[],
  mark: string | null,
  opts: { now: number; mutedUntil: number | null; canChime: (kind: string) => boolean },
): ChimeDecision {
  const latest = rows.reduce<string | null>(
    (m, r) => (m === null || r.created_at > m ? r.created_at : m),
    mark,
  );
  if (mark === null) return { chime: false, fresh: [], mark: latest };
  const fresh = rows.filter((r) => r.created_at > mark);
  const muted = opts.mutedUntil !== null && opts.now < opts.mutedUntil;
  const chime = !muted && fresh.some((r) => opts.canChime(r.kind));
  return { chime, fresh, mark: latest };
}

/** Tiêu đề tab có số chưa đọc: «(3) HMT» (kịch bản mục 1). Bỏ số cũ trước khi ghép. */
export function titleWithCount(title: string, count: number): string {
  const base = title.replace(/^\(\d+\)\s+/, '');
  return count > 0 ? `(${count}) ${base}` : base;
}

/** Tắt tiếng tạm (mục 5): 30 phút, 1 giờ, tới hết ngày theo giờ máy. Trả mốc hết tắt (ms). */
export function muteUntil(choice: '30m' | '1h' | 'today', now: Date): number {
  if (choice === '30m') return now.getTime() + 30 * 60_000; // allow-number: lựa chọn tắt tiếng theo kịch bản Q-197
  if (choice === '1h') return now.getTime() + 60 * 60_000; // allow-number: lựa chọn tắt tiếng theo kịch bản Q-197
  const end = new Date(now);
  end.setHours(24, 0, 0, 0);
  return end.getTime();
}

/** Âm lượng lưu ở trình duyệt: số 0..1; sai thì dùng mặc định. */
export function clampVolume(value: unknown, fallback: number): number {
  const n = typeof value === 'string' ? Number(value) : typeof value === 'number' ? value : NaN;
  return Number.isFinite(n) ? Math.min(1, Math.max(0, n)) : fallback;
}

// ---------------------------------------------------------------------------------------------------------------
// Luật (2): một tab kêu. Giữ mốc đã kêu chung cho mọi tab (localStorage); tab nào giành được mốc mới thì kêu.
// Có Web Locks thì giành trong khoá để hai tab cùng lúc không cùng kêu; không có thì so-và-ghi ngay.

export interface ChimeStore {
  get(key: string): string | null;
  set(key: string, value: string): void;
}

export const CHIME_MARK_KEY = 'hmt:chuong:moc-da-keu';
export const CHIME_MUTE_KEY = 'hmt:chuong:tat-den';
export const CHIME_VOLUME_KEY = 'hmt:chuong:am-luong';

/** Giành quyền kêu cho mốc `mark`: chỉ đúng một lần cho mỗi mốc trên mọi tab dùng chung store. */
export function claimChime(store: ChimeStore, mark: string): boolean {
  const done = store.get(CHIME_MARK_KEY);
  if (done !== null && done >= mark) return false;
  store.set(CHIME_MARK_KEY, mark);
  return true;
}

/** Giành trong khoá Web Locks nếu trình duyệt có; không thì giành thẳng. */
export async function claimChimeLocked(store: ChimeStore, mark: string): Promise<boolean> {
  const locks = typeof navigator === 'undefined' ? undefined : navigator.locks;
  if (!locks) return claimChime(store, mark);
  return locks.request('hmt-chuong-keu', () => claimChime(store, mark));
}

// ---------------------------------------------------------------------------------------------------------------
// Luật (3): phát tiếng bằng Web Audio (không cần tệp âm thanh). Trình duyệt chặn thì báo 'blocked'.

export type ChimeResult = 'played' | 'blocked';

/** Hai nốt ngắn; nốt và độ dài là kiểu tiếng, không phải số nghiệp vụ. Cấu hình «Tiếng» (mục 4) sẽ chọn giữa các bộ nốt. */
export const CHIME_TONES: Record<string, { freq: number[]; ms: number }> = {
  mac_dinh: { freq: [880, 1320], ms: 140 }, // allow-number: cao độ, độ dài nốt của tiếng chuông
};

const MS_PER_S = 1000; // allow-number: đổi mili giây sang giây cho Web Audio

export class ChimePlayer {
  private ctx: AudioContext | null = null;

  private context(): AudioContext | null {
    if (this.ctx) return this.ctx;
    const Ctor =
      typeof window === 'undefined'
        ? undefined
        : (window.AudioContext ??
          (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext);
    this.ctx = Ctor ? new Ctor() : null;
    return this.ctx;
  }

  /** Trình duyệt đang chặn (chưa có thao tác người dùng): giao diện hiện dải «Bật tiếng». */
  get blocked(): boolean {
    const ctx = this.context();
    return !ctx || ctx.state !== 'running';
  }

  /** Gọi trong sự kiện bấm (nút «Bật tiếng», «Nghe thử»): mở khoá phát tiếng. */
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

  /** Kêu một lần. Không tự mở khoá: bị chặn thì trả 'blocked', không ném lỗi. */
  play(volume: number, tone = 'mac_dinh'): ChimeResult {
    const ctx = this.context();
    const t = CHIME_TONES[tone] ?? CHIME_TONES.mac_dinh;
    if (!ctx || ctx.state !== 'running' || !t) return 'blocked';
    const gain = ctx.createGain();
    gain.gain.value = clampVolume(volume, 0);
    gain.connect(ctx.destination);
    t.freq.forEach((f, i) => {
      const osc = ctx.createOscillator();
      osc.frequency.value = f;
      osc.connect(gain);
      const start = ctx.currentTime + (i * t.ms) / MS_PER_S;
      osc.start(start);
      osc.stop(start + t.ms / MS_PER_S);
    });
    return 'played';
  }
}
