// Trang chủ S01, khối «Tổng quan lớp học và kết quả học tập». Chuyên cần, Hoàn thành BTVN và Điểm nhận xét lấy từ app.teacher_home_overview
// (mig 840; cửa sổ 7 ngày / 4 tuần là tham số teacher_home_*), không tính ở trình duyệt. Chưa có số thì ghi «—». Chuyên cần chưa có số
// thì dùng số từ danh sách lớp (cùng nguồn Lớp của tôi).
import { Link } from 'react-router';
import { Icon } from '../../ui/icons';
import { useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';
import { HOME_CARD, HomeCardHead } from './HomeCard';
import type { Page, ReportStudent } from './reportLogic';
import { deltaText } from './deltaLogic';
import { PercentRing, Sparkline } from './HomeRing';

const one = new Intl.NumberFormat('vi-VN', { maximumFractionDigits: 1 });
const percent = (v: number | null | undefined) => (v == null ? '—' : `${one.format(v)}%`);

type HomeOverviewData = {
  attendance_rate: number | null;
  attendance_days: number;
  homework_rate: number | null;
  homework_weeks: number;
  review_avg: number | null;
  review_delta: number | null;
  trend: { week_start: string; review_avg: number | null }[];
};

export function HomeOverview({
  todayKey,
  totals,
  classAttendance = null,
}: {
  todayKey: string;
  totals: { classes: number; students: number } | null;
  /** Chuyên cần từ danh sách lớp (cùng nguồn Lớp của tôi), dùng khi hàm tổng quan chưa có số. */
  classAttendance?: number | null;
}) {
  const supabase = useDb();
  const month = `${todayKey.slice(0, 8)}01`; // allow-number: cắt chuỗi yyyy-mm-dd
  const overview = useQuery({
    queryKey: ['gv-home-overview'],
    retry: false,
    queryFn: () => rpc<HomeOverviewData>(supabase, 'teacher_home_overview'),
  });
  const attention = useQuery({
    queryKey: ['gv-home-attention', month],
    retry: false,
    queryFn: () =>
      rpc<Page<ReportStudent>>(supabase, 'teacher_report_students', {
        p_month: month,
        p_attention_only: true,
        p_limit: 1,
      }),
  });
  const o = overview.data;
  const attendance = o?.attendance_rate ?? classAttendance;
  const delta = deltaText(o?.review_delta, 'kỳ trước', '', 1);
  const cells = [
    {
      label: 'Lớp đang dạy',
      value: totals ? String(totals.classes) : '—',
      note: totals ? `${totals.students} học sinh phụ trách` : '',
      icon: 'classes',
    },
    {
      label: 'Tỷ lệ chuyên cần',
      value: percent(attendance),
      note:
        o?.attendance_rate != null
          ? `${o.attendance_days} ngày qua`
          : attendance !== null
            ? 'Theo các lớp đang dạy'
            : 'Chưa có buổi điểm danh',
      icon: 'done',
      ring: { value: attendance, color: 'var(--success-solid)' },
    },
    {
      label: 'Hoàn thành BTVN',
      value: percent(o?.homework_rate),
      note: o?.homework_rate != null ? `${o.homework_weeks} tuần qua` : 'Chưa có bài để chấm',
      icon: 'homework',
      ring: { value: o?.homework_rate ?? null, color: 'var(--brand-500)' },
    },
    {
      label: 'Điểm nhận xét trung bình',
      value: o?.review_avg == null ? '—' : one.format(o.review_avg),
      note: delta ? `${delta.arrow}${delta.text}` : o?.review_avg == null ? 'Chưa có nhận xét' : '',
      icon: 'results',
      spark: o?.trend.map((t) => t.review_avg) ?? [],
    },
  ] as const;
  return (
    <section aria-labelledby="gv-overview" className={HOME_CARD}>
      <HomeCardHead id="gv-overview" icon="results" title="Tổng quan lớp học và kết quả học tập" />
      <dl className="grid grid-cols-2 gap-3 lg:grid-cols-5 lg:divide-x lg:divide-border">
        {cells.map((c) => (
          <div key={c.label} className="flex min-w-0 flex-col gap-1 lg:px-3 lg:first:pl-1">
            <dt className="flex items-center gap-1.5 text-body text-fg-muted">
              <Icon name={c.icon} size={16} className="shrink-0 text-brand-700" />
              {c.label}
            </dt>
            <dd className="flex items-center justify-between gap-2">
              <span className="font-display text-h1 tabular short:text-h2">{c.value}</span>
              {'ring' in c && <PercentRing value={c.ring.value} color={c.ring.color} />}
              {'spark' in c && <Sparkline values={[...c.spark]} />}
            </dd>
            <dd className="text-caption text-fg-muted">{c.note}</dd>
          </div>
        ))}
        <div className="flex min-w-0 flex-col gap-1 lg:px-3">
          <dt className="flex items-center gap-1.5 text-body text-fg-muted">
            <Icon name="alert" size={16} className="shrink-0 text-danger" />
            Học sinh cần quan tâm
          </dt>
          {/* Chat 22:40: danh sách em cần quan tâm ở Báo cáo, tab Học sinh (em cần chú ý xếp trước). Laptop thấp: số và liên kết chung một hàng. */}
          <dd className="flex flex-col gap-1 short:flex-row short:items-baseline short:justify-between short:gap-2">
            <span className="font-display text-h1 text-danger tabular short:text-h2">
              {attention.data ? attention.data.total : '—'}
            </span>
            <Link
              to="/gv/bao-cao?tab=hoc-sinh"
              className="focus-ring inline-flex items-center gap-1 rounded-control text-caption font-semibold text-danger hover:underline"
            >
              Xem danh sách
              <Icon name="arrowRight" size={16} />
            </Link>
          </dd>
        </div>
      </dl>
    </section>
  );
}
