// Khối của tab «Tổng quan» lớp (GV11 theo artifact): thẻ trắng, ô biểu tượng vuông bo góc nền nhạt đầu tiêu đề, bên phải tuỳ chọn (chú giải).
import type { ReactNode } from 'react';
import { Icon, type IconName } from '../../ui/icons';

export function ClassOverviewBlock({
  id,
  icon,
  title,
  aside,
  children,
}: {
  id: string;
  icon: IconName;
  title: string;
  aside?: ReactNode;
  children: ReactNode;
}) {
  return (
    <section
      aria-labelledby={id}
      className="flex h-full min-w-0 flex-col gap-4 rounded-card border border-border bg-surface p-4"
    >
      <div className="flex flex-wrap items-center justify-between gap-2">
        <div className="flex min-w-0 items-center gap-3">
          <span
            aria-hidden="true"
            className="flex size-9 shrink-0 items-center justify-center rounded-control bg-brand-100 text-brand-800"
          >
            <Icon name={icon} />
          </span>
          <h2 id={id} className="text-h4">
            {title}
          </h2>
        </div>
        {aside}
      </div>
      {children}
    </section>
  );
}
