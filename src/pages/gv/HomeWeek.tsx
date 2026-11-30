// GV2-04 Trang chủ, khối «Tuần này». Khối phụ: không chắn phần buổi dạy khi tải lỗi (xem HomeBlockError).
import { useQuery } from '@tanstack/react-query';
import { Link } from 'react-router';
import { rpc, useDb } from '../../lib/db';
import { HomeBlockError } from './HomeBlockError';
import { weekNote, weekTiles, type WeekSummary } from './weekSummary';

export function HomeWeek({ todayKey }: { todayKey: string }) {
  const supabase = useDb();
  const query = useQuery({
    queryKey: ['gv-week-summary', todayKey],
    retry: false,
    queryFn: () => rpc<WeekSummary>(supabase, 'teacher_week_summary', { p_date: todayKey }),
  });
  if (query.isError)
    return (
      <HomeBlockError title="Tuần này" error={query.error} onRetry={() => void query.refetch()} />
    );
  // Dữ liệu không đúng dạng (hàm chưa có trên máy chủ cũ) cũng ẩn.
  if (!query.data?.on_time) return null;
  const note = weekNote(query.data);
  return (
    <section aria-labelledby="gv-week" className="flex flex-col gap-2">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h2 id="gv-week" className="text-h3">
          Tuần này
        </h2>
        <Link to="/gv/bao-cao" className="tap text-body text-link hover:underline">
          Xem báo cáo
        </Link>
      </div>
      <div className="flex flex-col gap-2 rounded-control border border-border bg-surface p-3">
        <dl className="grid grid-cols-3 gap-2">
          {weekTiles(query.data).map((tile) => (
            <div key={tile.label} className="flex min-w-0 flex-col-reverse justify-end">
              <dt className="text-caption text-fg-muted">{tile.label}</dt>
              <dd className="text-h3 tabular">{tile.value}</dd>
            </div>
          ))}
        </dl>
        {note && <p className="text-body text-fg-muted">{note}</p>}
      </div>
    </section>
  );
}
