// Khối nút «Điểm danh» và đồng hồ của màn Buổi dạy (canvas S03, S03a–c). Một lần bấm vào thẳng Điểm danh; hết giờ đếm thì
// hỏi lại máy chủ để đổi trạng thái.
import { useEffect, useId, useState } from 'react';
import { Link } from 'react-router';
import { cn } from '../../ui/cn';
import { Icon } from '../../ui/icons';
import { clockText, HERO_TEXT, secondsRemaining, type HeroState } from './attendanceClock';

const TICK_MS = 1000; // allow-number: đồng hồ nhảy mỗi giây (hiển thị)

/**
 * Màu theo khung artifact S03, S03a, S03b, S03c (thiet-ke-gv-13-12/khung): chip có chấm đầu, nút tròn cam loang có bóng;
 * quá hạn thì nút xám loang (đã khoá). Màu lấy từ token hệ thống thiết kế, không mã hex.
 */
const ORANGE_BUTTON =
  'bg-[radial-gradient(circle_at_35%_28%,var(--brand-300),var(--brand-500)_55%,var(--brand-600))] shadow-[0_12px_34px_color-mix(in_srgb,var(--brand-500)_50%,transparent),inset_0_-8px_16px_rgb(0_0_0/0.2)]';

// live: vòng cam loang và hai lớp hào quang toả ra (artifact .go:before/.go:after); quá hạn chỉ còn vòng xám, không hào quang.
const LOOK: Record<HeroState, { badge: string; dot: string; live: boolean; button: string }> = {
  DEN_GIO: {
    badge: 'border-brand-200 bg-brand-100 text-brand-700',
    dot: 'bg-brand-400 animate-pulse',
    live: true,
    button: ORANGE_BUTTON,
  },
  SAP_HET_HAN: {
    badge: 'border-danger-border bg-danger-subtle text-on-danger-subtle',
    dot: 'bg-current animate-pulse',
    live: true, // artifact: nút CAM (chữ dưới nói «Bấm nút cam»); chỉ số đếm màu đỏ
    button: ORANGE_BUTTON,
  },
  QUA_HAN: {
    badge: 'border-danger-border bg-danger-subtle text-on-danger-subtle',
    dot: 'bg-current',
    live: false,
    // artifact S03b: nút XÁM LẠNH loang (đã khoá), đúng dải màu canvas (Chat 10:50 17/12). Chữ trắng như artifact.
    button:
      'bg-[radial-gradient(circle_at_35%_28%,var(--gv-cool-300),var(--gv-cool-400)_60%,var(--gv-cool-500))] shadow-[0_10px_24px_rgb(33_28_22/0.2)]',
  },
  CHUA_DEN_GIO: {
    badge: 'border-info-border bg-info-subtle text-on-info-subtle',
    dot: 'bg-current animate-pulse',
    live: true, // artifact: vòng CAM
    button: ORANGE_BUTTON,
  },
};

const HALO =
  'pointer-events-none absolute inset-0 rounded-full border-[3px] border-brand-300/60 animate-[gv-halo_2.4s_ease-out_infinite] motion-reduce:hidden';

/** Vòng quanh nút (artifact svg.rg, r 128/300, nét 6): nền xám mờ luôn có; vòng cam loang chỉ khi còn điểm danh được. */
function HeroRing({ live }: { live: boolean }) {
  const id = useId();
  return (
    <svg viewBox="0 0 300 300" aria-hidden="true" className="absolute inset-0 size-full -rotate-90">
      <defs>
        <linearGradient id={id} x1="0" y1="0" x2="1" y2="1">
          <stop offset="0" stopColor="var(--brand-300)" />
          <stop offset="1" stopColor="var(--brand-500)" />
        </linearGradient>
      </defs>
      <circle
        cx="150"
        cy="150"
        r="128"
        fill="none"
        strokeWidth="6"
        className="stroke-neutral-900/10"
      />
      {live && (
        <circle cx="150" cy="150" r="128" fill="none" strokeWidth="6" stroke={`url(#${id})`} />
      )}
    </svg>
  );
}

export function AttendanceHero({
  state,
  secondsLeft,
  receivedAt,
  to,
  onExpire,
}: {
  state: HeroState;
  secondsLeft: number | null;
  /** Lúc nhận câu trả lời của máy chủ (dataUpdatedAt). */
  receivedAt: number;
  to: string;
  onExpire: () => void;
}) {
  const counting = state !== 'QUA_HAN' && secondsLeft !== null;
  const [now, setNow] = useState(receivedAt);
  useEffect(() => {
    if (!counting) return undefined;
    const id = window.setInterval(() => setNow(Date.now()), TICK_MS);
    return () => window.clearInterval(id);
  }, [counting]);
  const remaining = counting
    ? secondsRemaining(secondsLeft, receivedAt, Math.max(now, receivedAt))
    : null;
  const expired = remaining === 0 && (secondsLeft ?? 0) > 0;
  useEffect(() => {
    if (expired) onExpire();
    // Gọi một lần mỗi khi vừa hết giờ; câu trả lời mới đổi `receivedAt`.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [expired, receivedAt]);

  const text = HERO_TEXT[state];
  const look = LOOK[state];
  return (
    <section
      aria-labelledby="gv-hero"
      // Artifact: nền trắng loang cam nhạt ở giữa, viền rất nhạt, không bóng (Ra soát 04:25 15/12 «khung phải»).
      className="flex h-full flex-col items-center justify-center gap-3 rounded-panel border border-brand-100 shadow-panel bg-[radial-gradient(ellipse_at_50%_52%,var(--brand-100)_0%,var(--brand-50)_45%,var(--neutral-0)_85%)] p-6 text-center"
    >
      <p
        className={cn(
          'inline-flex h-7 items-center gap-2 rounded-full border px-3.5 text-caption font-semibold tracking-[0.08em] uppercase',
          look.badge,
        )}
      >
        <span
          aria-hidden="true"
          className={cn('size-2 shrink-0 rounded-full motion-reduce:animate-none', look.dot)}
        />
        {text.badge}
      </p>
      <h2 id="gv-hero" className="text-h2">
        {text.title}
      </h2>
      {/* Artifact .stage (300px × zoom 0,74 ≈ 222px): vòng nền xám mờ + vòng cam loang; nút tròn ở giữa. */}
      <div className="relative flex size-56 items-center justify-center">
        <HeroRing live={look.live} />
        <Link
          to={to}
          className={cn(
            'focus-ring relative flex size-36 flex-col items-center justify-center gap-1.5 rounded-full text-h4 font-bold text-neutral-0',
            look.button,
          )}
        >
          {look.live && (
            // Artifact .go:before/.go:after: hai vòng cam nhạt toả ra rồi mờ dần, vòng sau chậm 1,2 giây.
            <>
              <span aria-hidden="true" className={HALO} />
              <span aria-hidden="true" className={cn(HALO, '[animation-delay:1.2s]')} />
            </>
          )}
          {/* Artifact: dấu tích to (~43px) trong vòng tròn. */}
          <Icon name="check" size={24} className="size-11" />
          Điểm danh
        </Link>
      </div>
      {remaining !== null && (
        // Không đọc từng giây cho trình đọc màn hình.
        <p
          role="timer"
          aria-live="off"
          className={cn(
            'font-display text-display tabular',
            state === 'SAP_HET_HAN' && 'text-on-danger-subtle',
          )}
        >
          {clockText(remaining)}
        </p>
      )}
      <p className="text-body text-fg-muted">{text.under}</p>
      {/* Artifact: chữ chân khung cam đất (#B54515 gần brand-700), không nâu. */}
      <p className="font-semibold text-brand-700">{text.hint}</p>
    </section>
  );
}
