// GV2-04 Trang chủ, khối «Học sinh cần chú ý»: lý do do máy chủ tính (app.teacher_report_students, migration 739).
// Khối phụ: tải lỗi, không có quyền hoặc không em nào cần chú ý thì ẩn. Tháng này chưa có em nào (đầu tháng chưa có
// buổi Done) thì lấy tháng trước và ghi rõ tháng.
import { useQuery } from '@tanstack/react-query';
import { Link } from 'react-router';
import { rpc, useDb } from '../../lib/db';
import { monthTitle, shiftMonth } from './hoursLogic';
import type { Page, ReportStudent } from './reportLogic';

const SHOWN = 3; // allow-number: số em hiện ở Trang chủ theo khung GV2-04 (hiển thị)

export function HomeAttention({ todayKey }: { todayKey: string }) {
  const supabase = useDb();
  const thisMonth = `${todayKey.slice(0, 8)}01`; // allow-number: cắt chuỗi yyyy-mm-dd
  const query = useQuery({
    queryKey: ['gv-home-attention', thisMonth],
    retry: false,
    queryFn: async () => {
      const of = (month: string) =>
        rpc<Page<ReportStudent>>(supabase, 'teacher_report_students', {
          p_month: month,
          p_attention_only: true,
          p_limit: SHOWN,
        });
      const current = await of(thisMonth);
      return current.total > 0 ? current : of(shiftMonth(thisMonth, -1));
    },
  });
  const data = query.data;
  if (!data?.rows?.length) return null;
  // Báo cáo mở ở tháng này nên số trong ngoặc chỉ ghi khi danh sách cũng là tháng này.
  const moreLabel = data.month === thisMonth ? `Xem tất cả (${data.total})` : 'Xem báo cáo';
  const more = (className: string) => (
    <Link
      to="/gv/bao-cao?tab=hoc-sinh"
      className={`tap text-body text-link hover:underline ${className}`}
    >
      {moreLabel}
    </Link>
  );
  return (
    <section aria-labelledby="gv-attention" className="flex flex-col gap-2">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h2 id="gv-attention" className="text-h3">
          Học sinh cần chú ý
        </h2>
        {more('max-sm:hidden')}
      </div>
      {data.month !== thisMonth && (
        <p className="text-caption text-fg-muted">{monthTitle(data.month)}</p>
      )}
      <ul className="divide-y divide-border rounded-control border border-border bg-surface">
        {data.rows.map((s) => (
          <li key={`${s.student_id}-${s.class_id}`}>
            <Link
              to={`/gv/lop/${s.class_id}/hoc-sinh/${s.student_id}`}
              className="tap block p-3 hover:bg-surface-subtle"
            >
              <span className="block font-semibold">{s.full_name}</span>
              <span className="block text-caption text-fg-muted">{s.class_code}</span>
              <span className="block text-body">{s.attention.map((a) => a.text).join(' · ')}</span>
            </Link>
          </li>
        ))}
      </ul>
      {/* Khung điện thoại GV2-04: liên kết nằm cuối khối. */}
      {more('self-center sm:hidden')}
    </section>
  );
}
