// Khối nút «Điểm danh» và đồng hồ của màn Buổi dạy (canvas S03, S03a–c). Một lần bấm vào thẳng Điểm danh; hết giờ đếm thì
// hỏi lại máy chủ để đổi trạng thái.
import { useEffect, useState } from 'react';
import { Link } from 'react-router';
import { cn } from '../../ui/cn';
import { Icon } from '../../ui/icons';
import { clockText, HERO_TEXT, secondsRemaining, type HeroState } from './attendanceClock';

const TICK_MS = 1000; // allow-number: đồng hồ nhảy mỗi giây (hiển thị)

const LOOK: Record<HeroState, { badge: string; ring: string; button: string }> = {
  DEN_GIO: {
    badge: 'border-brand-200 bg-brand-50 text-brand-800',
    ring: 'border-brand-500',
    button: 'bg-brand-600',
  },
  SAP_HET_HAN: {
    badge: 'border-danger-border bg-danger-subtle text-on-danger-subtle',
    ring: 'border-brand-500', // artifact: nút CAM (chữ dưới nói «Bấm nút cam»); chỉ số đếm màu đỏ
    button: 'bg-brand-600',
  },
  QUA_HAN: {
    badge: 'border-danger-border bg-danger-subtle text-on-danger-subtle',
    ring: 'border-border-strong',
    button: 'bg-neutral-600', // artifact: nút XÁM (đã khoá); neutral-500 chỉ đạt 3,86:1, axe đòi 4,5:1 vì chữ cỡ h4 chưa tính là chữ lớn
  },
  CHUA_DEN_GIO: {
    badge: 'border-info-border bg-info-subtle text-on-info-subtle',
    ring: 'border-brand-500', // artifact: vòng CAM
    button: 'bg-brand-600',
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
      className="flex h-full flex-col items-center justify-center gap-3 rounded-card border border-brand-200 bg-brand-50 p-6 text-center shadow-1"
    >
      <p
        className={cn('rounded-full border px-3 py-1 text-caption font-bold uppercase', look.badge)}
      >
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
            'focus-ring flex size-36 flex-col items-center justify-center gap-1 rounded-full text-h4 font-bold text-neutral-0 shadow-3',
            look.button,
          )}
        >
          <Icon name="check" />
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
      <p className="font-semibold text-brand-800">{text.hint}</p>
    </section>
  );
}
