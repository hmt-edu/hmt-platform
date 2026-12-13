// GV10 Lớp của tôi: ba thẻ số đầu trang (Lớp đang dạy, Chuyên cần trung bình «tháng này» có vòng %, Học sinh phụ trách). Mọi số do máy chủ
// tính (app.teacher_classes_overview, mig 846), không phụ thuộc phân trang hay bộ lọc của danh sách.
import type { ClassStatsValue } from './classesList';
import type { IconName } from '../../ui/icons';
import { Icon } from '../../ui/icons';
import { PercentRing } from './HomeRing';

function Tile({
  icon,
  label,
  value,
  note,
  tone,
  ring,
}: {
  icon: IconName;
  label: string;
  value: string;
  note: string;
  tone: string;
  ring?: { value: number | null; color: string };
}) {
  return (
    <div
      role="group"
      aria-label={label}
      className={`flex items-center gap-3 rounded-card border border-border p-3 ${tone}`}
    >
      {ring ? (
        <PercentRing value={ring.value} color={ring.color} />
      ) : (
        <span className="flex size-11 shrink-0 items-center justify-center rounded-full bg-surface">
          <Icon name={icon} />
        </span>
      )}
      <div className="min-w-0">
        <p className="text-caption text-fg-muted">{label}</p>
        <p className="tabular text-h2 font-bold">{value}</p>
        <p className="truncate text-caption text-fg-muted">{note}</p>
      </div>
    </div>
  );
}

export function ClassStats({ stats }: { stats: ClassStatsValue }) {
  return (
    <div className="grid grid-cols-1 gap-3 md:grid-cols-3">
      <Tile
        icon="classes"
        label="Lớp đang dạy"
        value={String(stats.classes)}
        note={`${stats.active} lớp đang học`}
        tone="bg-brand-50"
      />
      <Tile
        icon="check"
        label="Chuyên cần trung bình"
        value={stats.attendance_rate === null ? '—' : `${Math.round(stats.attendance_rate)}%`}
        note="Tháng này"
        tone="bg-surface"
        ring={{ value: stats.attendance_rate, color: 'var(--success-solid)' }}
      />
      <Tile
        icon="customers"
        label="Học sinh phụ trách"
        value={`${stats.students} em`}
        note={`${stats.classes} lớp`}
        tone="bg-surface"
      />
    </div>
  );
}
