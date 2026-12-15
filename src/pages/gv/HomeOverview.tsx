// Trang chủ S01, khối «Tổng quan lớp học và kết quả học tập». Chuyên cần, Hoàn thành BTVN và Điểm nhận xét lấy từ app.teacher_home_overview
// (mig 840, 843). Chuyên cần và BTVN tính theo THÁNG NÀY (anh chốt 14/12); điểm nhận xét theo tham số teacher_home_*. Không tính ở trình
// duyệt, không đổi nguồn qua lại. Chưa có số thì ghi «—».
import { Link } from 'react-router';
import { cn } from '../../ui/cn';
import { Icon } from '../../ui/icons';
import { useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';
import { HOME_CARD, HomeCardHead } from './HomeCard';
import type { Page, ReportStudent } from './reportLogic';
import { deltaText, type Delta } from './deltaLogic';
import { PercentRing, Sparkline } from './HomeRing';

const one = new Intl.NumberFormat('vi-VN', { maximumFractionDigits: 1 });
const onePlace = new Intl.NumberFormat('vi-VN', {
  minimumFractionDigits: 1,
  maximumFractionDigits: 1,
});
const percent = (v: number | null | undefined) => (v == null ? '—' : `${one.format(v)}%`);

type HomeOverviewData = {
  attendance_rate: number | null;
  attendance_days: number;
  /** Mig 843: ngày đầu tháng của cửa sổ chuyên cần, BTVN. */
  month_start?: string;
  homework_rate: number | null;
  homework_weeks: number;
  review_avg: number | null;
  review_delta: number | null;
  trend: { week_start: string; review_avg: number | null }[];
};

/** Ô hình minh hoạ cùng cỡ ở mọi cột của khối Tổng quan: vòng, đường xu hướng, biểu tượng đều căn giữa ô này. */
function VisualSlot({ children }: { children: React.ReactNode }) {
  return <span className="flex h-12 w-[4.5rem] shrink-0 items-center justify-end">{children}</span>;
}

/** «↑ 0,2 so với kỳ trước»: mũi tên và số tô màu (artifact S01: tăng xanh lá đậm, giảm đỏ), phần chữ sau giữ màu phụ. */
function DeltaNote({ delta }: { delta: Delta }) {
  const [amount, ...rest] = delta.text.split(' so với ');
  if (!delta.arrow || rest.length === 0) return <>{delta.text}</>;
  return (
    <>
      <span className={cn('font-semibold', delta.arrow === '↑' ? 'text-success' : 'text-danger')}>
        {delta.arrow} {amount}
      </span>{' '}
      so với {rest.join(' so với ')}
    </>
  );
}

export function HomeOverview({
  todayKey,
  totals,
}: {
  todayKey: string;
  totals: { classes: number; students: number } | null;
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
  // Anh chốt 14/12: chuyên cần và BTVN cùng tính theo THÁNG NÀY từ một hàm, không đổi nguồn qua lại.
  const attendance = o?.attendance_rate ?? null;
  const delta = deltaText(o?.review_delta, 'kỳ trước', '', 1);
  const cells = [
    {
      label: 'Lớp đang dạy',
      value: totals ? String(totals.classes) : '—',
      note: totals ? `${totals.students} học sinh phụ trách` : '',
      icon: 'classes',
      tile: 'bg-info-subtle text-info',
    },
    {
      label: 'Tỷ lệ chuyên cần',
      value: percent(attendance),
      note: o?.attendance_rate != null ? 'Tháng này' : 'Tháng này, chưa có buổi điểm danh',
      icon: 'done',
      tone: 'text-success',
      tile: 'bg-success-subtle text-success',
      ring: { value: attendance, color: 'var(--success-solid)' },
    },
    {
      label: 'Hoàn thành BTVN',
      value: percent(o?.homework_rate),
      note: o?.homework_rate != null ? 'Tháng này' : 'Tháng này, chưa có bài để chấm',
      icon: 'homework',
      tone: 'text-success',
      tile: 'bg-brand-50 text-brand-700',
      ring: { value: o?.homework_rate ?? null, color: 'var(--brand-500)' },
    },
    {
      label: 'Điểm nhận xét trung bình',
      value: o?.review_avg == null ? '—' : onePlace.format(o.review_avg),
      note: delta ? delta : o?.review_avg == null ? 'Chưa có nhận xét' : '',
      icon: 'results',
      tile: 'bg-warning-subtle text-on-warning-subtle',
      spark: o?.trend.map((t) => t.review_avg) ?? [],
    },
  ] as const;
  return (
    <section aria-labelledby="gv-overview" className={HOME_CARD}>
      <HomeCardHead
        id="gv-overview"
        icon="results"
        tone="info"
        title="Tổng quan lớp học và kết quả học tập"
        link={{ to: '/gv/bao-cao', text: 'Xem chi tiết' }}
      />
      {/* Mỗi cột cùng lưới dọc (nhãn · số + hình · dòng chân): ô hình minh hoạ cùng cỡ, cùng vị trí ở mọi cột (Chat 15/12 00:28).
          Ba hàng là lưới con (subgrid) dùng chung cả khối: nhãn một cột xuống hai dòng thì hàng số của mọi cột cùng hạ theo, vẫn thẳng hàng.
          Không thu gọn ở màn thấp: anh bỏ luật «Trang chủ không cuộn» cho cổng GV (QUYET-DINH-ANH 15/12 02:56). */}
      <dl className="grid grid-cols-2 gap-x-3 gap-y-3 lg:grid-cols-5 lg:divide-x lg:divide-border">
        {cells.map((c) => (
          <div
            key={c.label}
            className="row-span-3 grid min-w-0 grid-rows-subgrid gap-y-1 lg:px-3 lg:first:pl-1"
          >
            <dt className="text-body text-fg-muted">{c.label}</dt>
            <dd className="flex items-center justify-between gap-2">
              <span className={cn('font-display text-display tabular', 'tone' in c && c.tone)}>
                {c.value}
              </span>
              <VisualSlot>
                {'ring' in c && <PercentRing value={c.ring.value} color={c.ring.color} />}
                {'spark' in c && <Sparkline values={[...c.spark]} />}
                {!('ring' in c) && !('spark' in c) && (
                  <span
                    aria-hidden="true"
                    className={cn(
                      'flex size-11 shrink-0 items-center justify-center rounded-box',
                      c.tile,
                    )}
                  >
                    <Icon name={c.icon} />
                  </span>
                )}
              </VisualSlot>
            </dd>
            <dd className="text-caption text-fg-muted">
              {typeof c.note === 'string' ? c.note : <DeltaNote delta={c.note} />}
            </dd>
          </div>
        ))}
        <div className="row-span-3 grid min-w-0 grid-rows-subgrid gap-y-1 lg:px-3">
          <dt className="text-body text-fg-muted">Học sinh cần quan tâm</dt>
          {/* Chat 22:40: danh sách em cần quan tâm ở Báo cáo, tab Học sinh (em cần chú ý xếp trước). */}
          <dd className="flex items-center justify-between gap-2">
            <span className="font-display text-display text-danger tabular">
              {attention.data ? attention.data.total : '—'}
            </span>
            <VisualSlot>
              <span
                aria-hidden="true"
                className="flex size-11 shrink-0 items-center justify-center rounded-box bg-danger-subtle text-danger"
              >
                <Icon name="alert" />
              </span>
            </VisualSlot>
          </dd>
          <dd className="text-caption">
            <Link
              to="/gv/bao-cao?tab=hoc-sinh"
              className="focus-ring inline-flex items-center gap-1 rounded-control font-semibold text-danger hover:underline"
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
