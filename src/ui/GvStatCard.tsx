// Thành phần riêng cổng Giáo viên (/gv): thẻ số nền màu riêng, biểu tượng trong ô tròn, link «Xem …» tuỳ chọn.
// Dựng theo artifact «Trải nghiệm luồng» (anh giao 09:23 14/12; Chat chốt 11:12 phương án thành phần GvXxx). Không đổi khuôn CRM.
import type { ReactNode } from 'react';
import { Link } from 'react-router';
import { cn } from './cn';
import { Icon, type IconName } from './icons';

export type GvStatTone = 'brand' | 'info' | 'success' | 'warning' | 'danger' | 'neutral';

// Nền nhạt + chữ đậm đủ tương phản; ô tròn đặc màu cùng tông.
const TONES: Record<GvStatTone, { card: string; bubble: string; value: string }> = {
  brand: {
    card: 'bg-brand-50 border-brand-200',
    bubble: 'bg-brand-100 text-brand-800',
    value: 'text-brand-800',
  },
  info: {
    card: 'bg-info-subtle border-info-border',
    bubble: 'bg-surface text-on-info-subtle',
    value: 'text-on-info-subtle',
  },
  success: {
    card: 'bg-success-subtle border-success-border',
    bubble: 'bg-surface text-on-success-subtle',
    value: 'text-on-success-subtle',
  },
  warning: {
    card: 'bg-warning-subtle border-warning-border',
    bubble: 'bg-surface text-on-warning-subtle',
    value: 'text-on-warning-subtle',
  },
  danger: {
    card: 'bg-danger-subtle border-danger-border',
    bubble: 'bg-surface text-on-danger-subtle',
    value: 'text-on-danger-subtle',
  },
  neutral: {
    card: 'bg-surface border-border',
    bubble: 'bg-surface-subtle text-fg-label',
    value: 'text-fg',
  },
};

export function GvStatCard({
  label,
  value,
  note,
  icon,
  tone = 'neutral',
  iconSide = 'right',
  link,
}: {
  label: string;
  value: ReactNode;
  /** Dòng phụ dưới số (ví dụ «cả lớp», «4 lớp đang học»). */
  note?: ReactNode;
  icon: IconName;
  tone?: GvStatTone;
  /** Vị trí ô biểu tượng: «right» (Trang chủ, Báo cáo), «left» (Lớp của tôi, Lớp chi tiết: artifact để bên trái). */
  iconSide?: 'left' | 'right';
  /** «Xem danh sách →»: đường dẫn và chữ. */
  link?: { to: string; text: string };
}) {
  const look = TONES[tone];
  const bubble = (
    <span
      aria-hidden="true"
      className={cn('flex size-10 shrink-0 items-center justify-center rounded-full', look.bubble)}
    >
      <Icon name={icon} size={20} />
    </span>
  );
  return (
    <div
      role="group"
      aria-label={label}
      className={cn('flex flex-col gap-1 rounded-card border p-4', look.card)}
    >
      <div
        className={cn(
          'flex gap-3',
          iconSide === 'left' ? 'items-center' : 'items-start justify-between',
        )}
      >
        {iconSide === 'left' && bubble}
        <div className="min-w-0">
          <p className="text-caption text-fg-muted">{label}</p>
          {/* Artifact GV13, GV10, GV11, S01: số to 24–26px (token h1), đậm. */}
          <p className={cn('tabular text-h1 font-bold', look.value)}>{value}</p>
        </div>
        {iconSide === 'right' && bubble}
      </div>
      {note && <p className="text-caption text-fg-muted">{note}</p>}
      {link && (
        <Link
          to={link.to}
          className="focus-ring text-caption font-semibold text-link hover:underline"
        >
          {link.text}
        </Link>
      )}
    </div>
  );
}
