// Trang chủ S01, khối «Tổng quan lớp học và kết quả học tập». Chuyên cần, Hoàn thành BTVN và Điểm nhận xét lấy từ app.teacher_home_overview
// (mig 840, 843). Chuyên cần và BTVN tính theo THÁNG NÀY (anh chốt 14/12); điểm nhận xét theo tham số teacher_home_*. Không tính ở trình
// duyệt, không đổi nguồn qua lại. Chưa có số thì ghi «—».
import { Link } from 'react-router';
import { cn } from '../../ui/cn';
import { Icon, type IconName } from '../../ui/icons';
import { useQuery } from '@tanstack/react-query';
import { rpc, useDb } from '../../lib/db';
import { HOME_CARD, HomeCardHead } from './HomeCard';
import type { Page, ReportStudent } from './reportLogic';
import { deltaText, type Delta } from './deltaLogic';

// Phần trăm làm tròn số nguyên (artifact S01).
const whole = new Intl.NumberFormat('vi-VN', { maximumFractionDigits: 0 });
const onePlace = new Intl.NumberFormat('vi-VN', {
  minimumFractionDigits: 1,
  maximumFractionDigits: 1,
});
const percent = (v: number | null | undefined) => (v == null ? '—' : `${whole.format(v)}%`);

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

/**
 * Hình minh hoạ của khối Tổng quan: MỘT kiểu cho cả năm ô (Chat 23:18 15/12, thay vòng, đường xu hướng và ô biểu tượng trộn lẫn):
 * ô biểu tượng cùng cỡ, cùng vị trí, chỉ khác màu nền theo nhóm.
 */
function IconTile({ icon, tile }: { icon: IconName; tile: string }) {
  return (
    <span
      aria-hidden="true"
      className={cn('flex size-10 shrink-0 items-center justify-center rounded-box', tile)}
    >
      <Icon name={icon} />
    </span>
  );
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
      tile: 'bg-success-subtle text-success',
    },
    {
      label: 'Hoàn thành BTVN',
      value: percent(o?.homework_rate),
      note: o?.homework_rate != null ? 'Tháng này' : 'Tháng này, chưa có bài để chấm',
      icon: 'homework',
      tile: 'bg-brand-50 text-brand-700',
    },
    {
      label: 'Điểm nhận xét trung bình',
      value: o?.review_avg == null ? '—' : onePlace.format(o.review_avg),
      note: delta ? delta : o?.review_avg == null ? 'Chưa có nhận xét' : '',
      icon: 'results',
      tile: 'bg-warning-subtle text-on-warning-subtle',
    },
  ] as const;
  const attentionCount = attention.data?.total ?? null;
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
          Trang chủ laptop vừa một màn (Chat 23:18 15/12): khối giữ năm ô, gọn chiều cao; số cùng cỡ ở mọi màn laptop. */}
      <dl className="grid grid-cols-2 gap-x-3 gap-y-2 lg:grid-cols-5 lg:divide-x lg:divide-border">
        {cells.map((c) => (
          <div
            key={c.label}
            className="row-span-3 grid min-w-0 grid-rows-subgrid gap-y-1 lg:px-3 lg:first:pl-1"
          >
            <dt className="text-body text-fg-muted">{c.label}</dt>
            <dd className="flex items-center justify-between gap-2">
              {/* Số lớn màu chữ chính (Chat 23:18): không tô xanh lá, cam cho tỷ lệ. */}
              <span className="font-display text-display tabular">{c.value}</span>
              <IconTile icon={c.icon} tile={c.tile} />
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
            {/* Chỉ tô đỏ khi số là cảnh báo (có em cần quan tâm). */}
            <span
              className={cn(
                'font-display text-display tabular',
                attentionCount !== null && attentionCount > 0 && 'text-danger',
              )}
            >
              {attentionCount ?? '—'}
            </span>
            <IconTile icon="alert" tile="bg-danger-subtle text-danger" />
          </dd>
          <dd className="text-caption">
            <Link
              to="/gv/bao-cao?tab=hoc-sinh"
              className="focus-ring inline-flex items-center gap-1 rounded-control font-medium text-danger hover:underline"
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
