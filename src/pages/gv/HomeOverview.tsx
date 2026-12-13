// Trang chủ S01, khối «Tổng quan lớp học và kết quả học tập». Số lấy từ hàm báo cáo (theo THÁNG, nên nhãn ghi «Tháng này»);
// tải lỗi hoặc chưa có số thì ghi «—», không tính ở trình duyệt.
import { Link } from 'react-router';
import { Icon } from '../../ui/icons';
import { useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';
import { HOME_CARD, HomeCardHead } from './HomeCard';
import type { Page, ReportStudent } from './reportLogic';
import { asExtras } from './reportExtrasLogic';

const one = new Intl.NumberFormat('vi-VN', { maximumFractionDigits: 1 });
/** Ghi chú dưới ô: số theo tháng chỉ tính buổi Hoàn thành, tháng chưa có buổi nào thì nói rõ vì sao «—». */
const NOTE = 'Tháng này';
const NOTE_EMPTY = 'Chỉ tính buổi Hoàn thành';
const percent = (v: number | null | undefined) => (v == null ? '—' : `${one.format(v)}%`);

export function HomeOverview({
  todayKey,
  totals,
  classAttendance = null,
}: {
  todayKey: string;
  totals: { classes: number; students: number } | null;
  /** Chuyên cần từ danh sách lớp (cùng nguồn Lớp của tôi), dùng khi báo cáo tháng chưa có số. */
  classAttendance?: number | null;
}) {
  const supabase = useDb();
  const month = `${todayKey.slice(0, 8)}01`; // allow-number: cắt chuỗi yyyy-mm-dd
  const extras = useQuery({
    queryKey: ['gv-home-extras', month],
    retry: false,
    queryFn: async () =>
      asExtras(await rpc<unknown>(supabase, 'teacher_report_extras', { p_month: month })) ?? null,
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
  const o = extras.data?.classes_overview;
  const cells = [
    {
      label: 'Lớp đang dạy',
      value: totals ? String(totals.classes) : '—',
      note: totals ? `${totals.students} học sinh phụ trách` : '',
      icon: 'classes',
    },
    {
      label: 'Tỷ lệ chuyên cần',
      value: percent(o?.attendance_rate ?? classAttendance),
      note: o?.attendance_rate == null && classAttendance !== null ? 'Theo các lớp đang dạy' : NOTE,
      icon: 'done',
    },
    {
      label: 'Hoàn thành BTVN',
      value: percent(o?.homework_rate),
      note: o?.homework_rate == null ? NOTE_EMPTY : NOTE,
      icon: 'homework',
    },
    {
      label: 'Điểm nhận xét trung bình',
      value: o?.review_avg == null ? '—' : one.format(o.review_avg),
      note: o?.review_avg == null ? NOTE_EMPTY : NOTE,
      icon: 'results',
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
            <dd className="font-display text-h1 tabular short:text-h2">{c.value}</dd>
            <dd className="text-caption text-fg-muted">{c.note}</dd>
          </div>
        ))}
        <div className="flex min-w-0 flex-col gap-1 lg:px-3">
          <dt className="flex items-center gap-1.5 text-body text-fg-muted">
            <Icon name="alert" size={16} className="shrink-0 text-danger" />
            Học sinh cần quan tâm
          </dt>
          <dd className="font-display text-h1 text-danger tabular short:text-h2">
            {attention.data ? attention.data.total : '—'}
          </dd>
          {/* Chat 22:40: danh sách em cần quan tâm ở Báo cáo, tab Học sinh (em cần chú ý xếp trước). */}
          <dd>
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
