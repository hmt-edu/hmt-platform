// Trang chủ S01, khối «Tổng quan lớp học và kết quả học tập». Số lấy từ hàm báo cáo (theo THÁNG, nên nhãn ghi «Tháng này»);
// tải lỗi hoặc chưa có số thì ghi «—», không tính ở trình duyệt.
import { useQuery } from '@tanstack/react-query';
import { Link } from 'react-router';
import { rpc, useDb } from '../../lib/db';
import { HOME_CARD, HomeCardHead } from './HomeCard';
import type { Page, ReportStudent } from './reportLogic';
import { asExtras } from './reportExtrasLogic';

const one = new Intl.NumberFormat('vi-VN', { maximumFractionDigits: 1 });
const percent = (v: number | null | undefined) => (v == null ? '—' : `${one.format(v)}%`);

export function HomeOverview({
  todayKey,
  totals,
}: {
  todayKey: string;
  totals: { classes: number; students: number } | null;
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
    },
    { label: 'Tỷ lệ chuyên cần', value: percent(o?.attendance_rate), note: 'Tháng này' },
    { label: 'Hoàn thành BTVN', value: percent(o?.homework_rate), note: 'Tháng này' },
    {
      label: 'Điểm nhận xét trung bình',
      value: o?.review_avg == null ? '—' : one.format(o.review_avg),
      note: 'Tháng này',
    },
  ];
  return (
    <section aria-labelledby="gv-overview" className={HOME_CARD}>
      <HomeCardHead
        id="gv-overview"
        icon="results"
        title="Tổng quan lớp học và kết quả học tập"
        link={{ to: '/gv/bao-cao', text: 'Xem chi tiết' }}
      />
      <dl className="grid grid-cols-2 gap-3 lg:grid-cols-5 lg:divide-x lg:divide-border">
        {cells.map((c) => (
          <div key={c.label} className="flex min-w-0 flex-col gap-1 lg:px-3 lg:first:pl-1">
            <dt className="text-body text-fg-muted">{c.label}</dt>
            <dd className="font-display text-h1 tabular">{c.value}</dd>
            <dd className="text-caption text-fg-muted">{c.note}</dd>
          </div>
        ))}
        <div className="flex min-w-0 flex-col gap-1 lg:px-3">
          <dt className="text-body text-fg-muted">Học sinh cần quan tâm</dt>
          <dd className="font-display text-h1 text-danger tabular">
            {attention.data ? attention.data.total : '—'}
          </dd>
          <dd>
            <Link
              to="/gv/bao-cao?tab=hoc-sinh"
              className="focus-ring tap text-caption font-semibold text-link hover:underline"
            >
              Xem danh sách
            </Link>
          </dd>
        </div>
      </dl>
    </section>
  );
}
