// Báo cáo giáo viên, khung GV16: ba thẻ số đầu trang (giờ dạy trong tháng, số buổi trễ hạn, học sinh cần quan tâm).
// Số lấy từ các hàm báo cáo có sẵn (teacher_report_summary, teacher_report_students), không tính ở trình duyệt.
// Canvas còn dòng «so với tháng trước»: hàm chưa trả số tháng trước nên chưa hiện (ghi ở mô tả PR).
import { useQuery } from '@tanstack/react-query';
import type { ReactNode } from 'react';
import { rpc, useDb } from '../../lib/db';
import { cn } from '../../ui/cn';
import { Icon, type IconName } from '../../ui/icons';
import { hoursLabel, type Page, type ReportStudent, type ReportSummary } from './reportLogic';

function Card({
  tone,
  icon,
  label,
  value,
  note,
}: {
  tone: string;
  icon: IconName;
  label: string;
  value: string;
  note?: ReactNode;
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
  if (!summary) return null;
  return (
    <section aria-label="Tóm tắt tháng" className="grid grid-cols-1 gap-3 sm:grid-cols-3">
      <Card
        tone="bg-brand-50"
        icon="clock"
        label="Tổng giờ dạy trong tháng"
        value={hoursLabel(summary.hours.hours)}
      />
      <Card
        tone="bg-info-subtle"
        icon="alert"
        label="Số buổi trễ hạn"
        value={`${summary.on_time.late} buổi`}
      />
      <Card
        tone="bg-success-subtle"
        icon="user"
        label="Học sinh cần quan tâm"
        value={attention.data ? `${attention.data.total} học sinh` : '—'}
      />
    </section>
  );
}
