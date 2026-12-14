// Báo cáo giáo viên, khung GV16: ba thẻ số đầu trang (giờ dạy trong tháng, số buổi trễ hạn, học sinh cần quan tâm).
// Số lấy từ các hàm báo cáo có sẵn (teacher_report_summary, teacher_report_students), không tính ở trình duyệt.
// Dòng «so với tháng trước» lấy từ app.teacher_report_month_compare (mig 840); chưa có tháng trước thì không hiện dòng.
import { useQuery } from '@tanstack/react-query';
import type { ReactNode } from 'react';
import { Link } from 'react-router';
import { rpc, useDb } from '../../lib/db';
import { cn } from '../../ui/cn';
import { Icon, type IconName } from '../../ui/icons';
import { deltaText } from './deltaLogic';
import { hoursLabel, type Page, type ReportStudent, type ReportSummary } from './reportLogic';

type MonthCompare = {
  hours_delta: number | null;
  late_delta: number | null;
  attention_delta: number | null;
};

function Card({
  tone,
  icon,
  label,
  value,
  note,
  link,
}: {
  tone: string;
  icon: IconName;
  label: string;
  value: string;
  note?: ReactNode;
  /** Artifact GV16: «Xem chi tiết», «Xem danh sách» mở tab tương ứng. */
  link?: { tab: string; text: string };
}) {
  return (
    <div className={cn('flex items-center gap-4 rounded-card p-4', tone)}>
      <span className="flex size-13 shrink-0 items-center justify-center rounded-box bg-surface">
        <Icon name={icon} />
      </span>
      <div className="min-w-0 text-fg">
        <p className="text-caption text-fg-muted">{label}</p>
        <p className="font-display text-h2 tabular">{value}</p>
        {note ? <p className="text-caption text-fg-muted">{note}</p> : null}
        {link && (
          <Link
            to={{ search: `?tab=${link.tab}` }}
            className="focus-ring text-caption font-semibold text-link hover:underline print:hidden"
          >
            {link.text}
          </Link>
        )}
      </div>
    </div>
  );
}

export function ReportTopCards({
  month,
  classId,
  subject,
  summary,
}: {
  month: string;
  /** Cùng bộ lọc lớp/môn với hai thẻ còn lại (Ra soát #1263). */
  classId: string | null;
  subject: string | null;
  summary: ReportSummary | undefined;
}) {
  const supabase = useDb();
  // Chỉ cần tổng số em cần chú ý: lấy một dòng, đọc `total`.
  const attention = useQuery({
    queryKey: ['gv-report-attention-count', month, classId, subject],
    retry: false,
    queryFn: () =>
      rpc<Page<ReportStudent>>(supabase, 'teacher_report_students', {
        p_month: month,
        p_class_id: classId,
        p_subject_code: subject,
        p_attention_only: true,
        p_limit: 1,
      }),
  });
  // Cùng bộ lọc lớp/môn; lỗi thì chỉ mất dòng so sánh, thẻ vẫn hiện.
  const compare = useQuery({
    queryKey: ['gv-report-compare', month, classId, subject],
    retry: false,
    queryFn: () =>
      rpc<MonthCompare>(supabase, 'teacher_report_month_compare', {
        p_month: month,
        p_class_id: classId,
        p_subject_code: subject,
      }),
  });
  if (!summary) return null;
  const since = 'tháng trước';
  const c = compare.data;
  const note = (delta: number | null | undefined, unit: string, digits: number) => {
    const d = deltaText(delta, since, unit, digits);
    return d ? `${d.arrow}${d.text}` : null;
  };
  return (
    <section aria-label="Tóm tắt tháng" className="grid grid-cols-1 gap-3 sm:grid-cols-3">
      <Card
        tone="bg-brand-50"
        icon="clock"
        label="Tổng giờ dạy trong tháng"
        value={hoursLabel(summary.hours.hours)}
        note={note(c?.hours_delta, 'giờ', 1)}
        link={{ tab: 'gio-day', text: 'Xem chi tiết' }}
      />
      <Card
        tone="bg-info-subtle"
        icon="alert"
        label="Số buổi trễ hạn"
        value={`${summary.on_time.late} buổi`}
        note={note(c?.late_delta, 'buổi', 0)}
        link={{ tab: 'dung-han', text: 'Xem chi tiết' }}
      />
      <Card
        tone="bg-success-subtle"
        icon="user"
        label="Học sinh cần quan tâm"
        value={attention.data ? `${attention.data.total} học sinh` : '—'}
        note={note(c?.attention_delta, 'học sinh', 0)}
        link={{ tab: 'hoc-sinh', text: 'Xem danh sách' }}
      />
    </section>
  );
}
