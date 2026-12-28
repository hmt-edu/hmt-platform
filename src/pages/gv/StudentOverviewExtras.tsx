// GV13 Hồ sơ học sinh, tab Tổng quan: khối «So sánh với lớp (theo 9 tiêu chí nhận xét)» và «Hoạt động gần đây»
// (app.student_criteria_compare, app.teacher_student_activity, mig 841). Máy chủ tính điểm và nhãn so sánh; giao diện chỉ ghép chữ.
import { useQuery } from '@tanstack/react-query';
import { Link } from 'react-router';
import { errorOf, rpc, useDb } from '../../lib/db';
import { Tag, type TagTone } from '../../ui/Data';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { CAPTION, PHONE_TEXT } from './StudentStatCard';
import { pointText } from './studentStatText';
import {
  activityText,
  bandTag,
  type CriterionCompare,
  type StudentActivity,
} from './studentDashboardData';

const SCALE = 5; // allow-number: thang nhận xét 1–5 (R-V2-19), dùng để vẽ thanh
const FULL_BAR = 100; // allow-number: phần trăm chiều rộng thanh đầy

export function CriteriaCompareCard({
  classId,
  studentId,
  from,
  to,
}: {
  classId: string;
  studentId: string;
  from: string | null;
  to: string | null;
}) {
  const supabase = useDb();
  const q = useQuery({
    queryKey: ['gv-student-compare', classId, studentId, from, to],
    queryFn: () =>
      rpc<CriterionCompare[]>(supabase, 'student_criteria_compare', {
        p_class_id: classId,
        p_student_id: studentId,
        ...(from === null ? {} : { p_from: from }),
        ...(to === null ? {} : { p_to: to }),
      }),
  });
  return (
    <section
      aria-label="So sánh với lớp"
      className="flex min-w-0 flex-col gap-3 rounded-control border border-border bg-surface p-3"
    >
      <h2 className="text-h4">So sánh với lớp (theo {q.data?.length ?? 9} tiêu chí nhận xét)</h2>
      {q.isPending ? (
        <Spinner />
      ) : q.isError ? (
        <Alert tone="danger">{errorOf(q.error).message}</Alert>
      ) : q.data.length === 0 ? (
        <StateView kind="empty" title="Chưa có dữ liệu" headingLevel={2}>
          Cần ít nhất một buổi có nhận xét trong khoảng đã chọn.
        </StateView>
      ) : (
        <ul className="grid gap-2 sm:grid-cols-2 xl:grid-cols-3">
          {q.data.map((c) => {
            const tag = bandTag(c.band);
            return (
              <li
                key={c.criterion_id}
                className="flex flex-col gap-1 rounded-control bg-surface-subtle p-2"
              >
                <p className={`text-body ${PHONE_TEXT}`}>{c.name}</p>
                <p className="flex flex-wrap items-baseline justify-between gap-1">
                  <span className="tabular text-h4 font-semibold">
                    {pointText(c.own_avg)}{' '}
                    <span className="text-body font-normal text-fg-muted">/ {SCALE}</span>
                  </span>
                  {tag && <Tag tone={tag.tone}>{tag.text}</Tag>}
                </p>
                <div
                  role="img"
                  aria-label={`${c.name}: ${pointText(c.own_avg)} trên ${SCALE}`}
                  className="h-1.5 overflow-hidden rounded-full bg-border"
                >
                  <div
                    className="h-full rounded-full bg-info-solid"
                    style={{
                      width: `${c.own_avg === null ? 0 : Math.min(FULL_BAR, (c.own_avg / SCALE) * FULL_BAR)}%`,
                    }}
                  />
                </div>
                <p className={CAPTION}>Lớp {pointText(c.class_avg)}</p>
              </li>
            );
          })}
        </ul>
      )}
    </section>
  );
}

// Màu chấm theo màu thẻ loại hoạt động (artifact GV13: cam nhận xét, xanh lá BTVN, xanh dương kiểm tra, xám điểm danh).
const ACTIVITY_DOT: Partial<Record<TagTone, string>> = {
  brand: 'bg-brand-500',
  success: 'bg-success-solid',
  info: 'bg-info-solid',
  neutral: 'bg-neutral-400',
};

export function RecentActivityCard({
  classId,
  studentId,
  seeAllTo,
}: {
  classId: string;
  studentId: string;
  /** Liên kết «Xem tất cả» tới tab nhận xét đầy đủ. */
  seeAllTo: string;
}) {
  const supabase = useDb();
  const q = useQuery({
    queryKey: ['gv-student-activity', classId, studentId],
    queryFn: () =>
      rpc<StudentActivity[]>(supabase, 'teacher_student_activity', {
        p_class_id: classId,
        p_student_id: studentId,
      }),
  });
  return (
    <section
      aria-label="Hoạt động gần đây"
      className="flex min-w-0 flex-col gap-3 rounded-control border border-border bg-surface p-3"
    >
      <div className="flex items-baseline justify-between gap-2">
        <h2 className="text-h4">Hoạt động gần đây</h2>
        <Link className="text-link underline" to={seeAllTo}>
          Xem tất cả
        </Link>
      </div>
      {q.isPending ? (
        <Spinner />
      ) : q.isError ? (
        <Alert tone="danger">{errorOf(q.error).message}</Alert>
      ) : q.data.length === 0 ? (
        <StateView kind="empty" title="Chưa có hoạt động" headingLevel={2}>
          Hoạt động hiện sau buổi học đầu tiên của em.
        </StateView>
      ) : (
        <ul className="divide-y divide-border">
          {q.data.map((a) => {
            const t = activityText(a);
            return (
              <li key={`${a.kind}-${a.session_id}`} className="flex items-start gap-3 py-2">
                {/* Artifact GV13: chấm màu 8px đầu dòng theo loại hoạt động (luôn kèm chữ ở thẻ bên phải). */}
                <span
                  aria-hidden="true"
                  className={`mt-1.5 size-2 shrink-0 rounded-full ${ACTIVITY_DOT[t.tone] ?? 'bg-neutral-400'}`}
                />
                <div className="min-w-0 flex-1">
                  <p className={`font-semibold ${PHONE_TEXT}`}>{t.title}</p>
                  <p className={CAPTION}>{t.detail}</p>
                </div>
                <Tag tone={t.tone}>{t.kind}</Tag>
              </li>
            );
          })}
        </ul>
      )}
    </section>
  );
}
