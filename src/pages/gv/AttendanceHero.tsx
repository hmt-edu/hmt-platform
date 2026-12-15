// Khối nút «Điểm danh» và đồng hồ của màn Buổi dạy (canvas S03, S03a–c). Một lần bấm vào thẳng Điểm danh; hết giờ đếm thì
// hỏi lại máy chủ để đổi trạng thái.
import { useEffect, useState } from 'react';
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

const LOOK: Record<HeroState, { badge: string; dot: string; ring: string; button: string }> = {
  DEN_GIO: {
    badge: 'border-brand-200 bg-brand-100 text-brand-700',
    dot: 'bg-brand-400 animate-pulse',
    ring: 'border-brand-500',
    button: ORANGE_BUTTON,
  },
  SAP_HET_HAN: {
    badge: 'border-danger-border bg-danger-subtle text-on-danger-subtle',
    dot: 'bg-current animate-pulse',
    ring: 'border-brand-500', // artifact: nút CAM (chữ dưới nói «Bấm nút cam»); chỉ số đếm màu đỏ
    button: ORANGE_BUTTON,
  },
  QUA_HAN: {
    badge: 'border-danger-border bg-danger-subtle text-on-danger-subtle',
    dot: 'bg-current',
    ring: 'border-border-strong',
    // artifact: nút XÁM loang (đã khoá). Chữ trắng: dải màu đậm dần về neutral-600 (đạt 4,5:1 ở nửa dưới, nơi có chữ).
    button:
      'bg-[radial-gradient(circle_at_35%_28%,var(--neutral-400),var(--neutral-500)_60%,var(--neutral-600))] shadow-[0_10px_24px_rgb(33_28_22/0.2)]',
  },
  CHUA_DEN_GIO: {
    badge: 'border-info-border bg-info-subtle text-on-info-subtle',
    dot: 'bg-current animate-pulse',
    ring: 'border-brand-500', // artifact: vòng CAM
    button: ORANGE_BUTTON,
  },
};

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
      className="flex h-full flex-col items-center justify-center gap-3 rounded-card border border-brand-100 bg-[radial-gradient(ellipse_at_50%_52%,var(--brand-100)_0%,var(--brand-50)_45%,var(--neutral-0)_85%)] p-6 text-center"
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
      <div
        className={cn('flex size-56 items-center justify-center rounded-full border-4', look.ring)}
      >
        <Link
          to={to}
          className={cn(
            'focus-ring flex size-36 flex-col items-center justify-center gap-1.5 rounded-full text-h4 font-bold text-neutral-0',
            look.button,
          )}
        >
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
