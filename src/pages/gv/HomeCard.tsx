// Khung thẻ và đầu thẻ dùng chung của Trang chủ cổng Giáo viên (canvas S01).
import { Link } from 'react-router';
import { cn } from '../../ui/cn';
import { Icon, type IconName } from '../../ui/icons';
import { PANEL } from './panelClass';

export const HOME_CARD = `flex h-full min-h-0 min-w-0 flex-col gap-3 bg-surface p-4 ${PANEL}`;

export function HomeCardHead({
  id,
  icon,
  title,
  count,
  link,
  tone = 'brand',
}: {
  id: string;
  icon: IconName;
  /** Màu ô biểu tượng đầu thẻ: artifact S01 vẽ «Tổng quan» và «Lịch dạy hôm nay» xanh dương, các thẻ khác cam. */
  tone?: 'brand' | 'info' | undefined;
  title: string;
  count?: number | undefined;
  link?: { to: string; text: string } | undefined;
}) {
  return (
    <div className="flex shrink-0 items-center gap-3">
      <span
        className={cn(
          'flex size-9 shrink-0 items-center justify-center rounded-box',
          tone === 'info' ? 'bg-info-subtle text-info' : 'bg-brand-50 text-brand-700',
        )}
      >
        <Icon name={icon} />
      </span>
      <h2 id={id} className="min-w-0 flex-1 text-h3">
        {title}
        {count ? (
          <span className="ml-2 rounded-full bg-danger-solid px-2 text-caption font-bold text-on-danger-solid">
            {count}
          </span>
        ) : null}
      </h2>
      {link && (
        <Link
          to={link.to}
          className="focus-ring tap inline-flex shrink-0 items-center gap-1 font-medium text-link hover:underline"
        >
          {link.text}
          <Icon name="arrowRight" size={16} />
        </Link>
      )}
    </div>
  );
}
