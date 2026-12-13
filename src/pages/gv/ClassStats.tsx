// GV10 Lớp của tôi: ba thẻ số đầu trang (Lớp đang dạy, Chuyên cần trung bình, Học sinh phụ trách). Số lấy từ các dòng máy chủ đã
// trả (sĩ số, buổi có mặt/tổng buổi điểm danh); chỉ hiện khi đã tải đủ mọi lớp của bộ lọc, để không cộng thiếu theo trang.
import type { ClassStatsValue } from './classesList';
import type { IconName } from '../../ui/icons';
import { Icon } from '../../ui/icons';

function Tile({
  icon,
  label,
  value,
  note,
  tone,
}: {
  icon: IconName;
  label: string;
  value: string;
  note: string;
  tone: string;
}) {
  return (
    <div
      role="group"
      aria-label={label}
      className={`flex items-center gap-3 rounded-card border border-border p-3 ${tone}`}
    >
      <span className="flex size-11 shrink-0 items-center justify-center rounded-full bg-surface">
        <Icon name={icon} />
      </span>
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
        value={String(stats.active)}
        note={`${stats.classes} lớp trong danh sách`}
        tone="bg-brand-50"
      />
      <Tile
        icon="check"
        label="Chuyên cần trung bình"
        value={stats.attendance === null ? '—' : `${stats.attendance}%`}
        note="theo các buổi đã điểm danh"
        tone="bg-surface"
      />
      <Tile
        icon="customers"
        label="Tổng sĩ số các lớp"
        value={`${stats.students} em`}
        note="mỗi lớp đếm riêng, em học hai lớp tính hai lần"
        tone="bg-surface"
      />
    </div>
  );
}
