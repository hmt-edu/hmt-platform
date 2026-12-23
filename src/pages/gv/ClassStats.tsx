// GV10 Lớp của tôi: ba thẻ số đầu trang (Lớp đang dạy, Chuyên cần trung bình «tháng này», Học sinh phụ trách), dùng GvStatCard (thẻ số màu
// của cổng GV). Mọi số do máy chủ tính (app.teacher_classes_overview, mig 846), không phụ thuộc phân trang hay bộ lọc của danh sách.
import type { ClassStatsValue } from './classesList';
import { GvStatCard } from '../../ui/GvStatCard';

export function ClassStats({ stats }: { stats: ClassStatsValue }) {
  return (
    <div className="grid grid-cols-1 gap-3 md:grid-cols-3">
      <GvStatCard
        iconSide="left"
        icon="training"
        tone="info"
        label="Lớp đang dạy"
        value={String(stats.classes)}
        note={`${stats.active} lớp đang học`}
      />
      <GvStatCard
        iconSide="left"
        icon="check"
        tone="success"
        label="Chuyên cần trung bình"
        value={stats.attendance_rate === null ? '—' : `${Math.round(stats.attendance_rate)}%`}
        note="Tháng này"
      />
      <GvStatCard
        iconSide="left"
        icon="customers"
        tone="brand"
        label="Học sinh phụ trách"
        value={`${stats.students} em`}
        note={`${stats.classes} lớp`}
      />
    </div>
  );
}
