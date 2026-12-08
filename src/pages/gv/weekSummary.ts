// GV2-04 Trang chủ, khối «Tuần này»: kiểu dữ liệu app.teacher_week_summary (migration 760) và hàm đổi ra chữ.
// Máy chủ tính số buổi, giờ dạy và dấu đúng hạn; ở đây không tính lại.
import { formatNumber } from '../../lib/format';

type OnTime = {
  done: number;
  on_time: number;
  late: number;
  unstamped: number;
  rate: number | null;
};

export type WeekSummary = {
  week_start: string;
  week_end: string;
  sessions: { done: number; total: number };
  hours: { done: number; total: number };
  on_time: { this_week: OnTime; last_week: OnTime };
};

const share = (o: OnTime) => `${o.on_time}/${o.done}`;

export function weekTiles(w: WeekSummary): { label: string; value: string }[] {
  return [
    { label: 'Buổi đã dạy', value: `${w.sessions.done}/${w.sessions.total}` },
    {
      label: 'Giờ dạy (giờ)',
      value: `${formatNumber(w.hours.done)}/${formatNumber(w.hours.total)}`,
    },
    {
      label: 'Buổi đúng hạn',
      value: w.on_time.this_week.done > 0 ? share(w.on_time.this_week) : '—',
    },
  ];
}

/** Dòng dưới ba ô (khung GV2-04). Không có gì để nói thì trả chuỗi rỗng. */
export function weekNote(w: WeekSummary): string {
  const { this_week, last_week } = w.on_time;
  const rate = last_week.rate === null ? '' : ` (${Math.round(last_week.rate)}%)`;
  return [
    this_week.done === 0 ? 'Chưa có buổi Hoàn thành tuần này.' : null,
    last_week.done > 0 ? `Tuần trước: ${share(last_week)} buổi đúng hạn${rate}.` : null,
  ]
    .filter(Boolean)
    .join(' ');
}
