// GV2-05 Hồ sơ học sinh (cổng giáo viên, chỉ đọc), đợt 1: tab Tổng quan, Chuyên cần, Lời nhắn, lọc theo thời gian.
// Máy chủ quyết quyền xem (app.teacher_student_profile, R-GV-08, R-GV-13) và tính chuyên cần, BTVN, điểm nhận xét theo khoảng lọc
// (app.teacher_class_student_stats, R-GV-12, R-GV-26); KHÔNG có số điện thoại, học phí, thông tin phụ huynh.
import { useQuery } from '@tanstack/react-query';
import type { ReactNode } from 'react';
import { Link, useParams, useSearchParams } from 'react-router';
import { errorOf, rpc, useDb } from '../../lib/db';
import { vnDayBounds } from '../../lib/vnDay';
import { useCrumbTail } from '../../layout/CrumbTail';
import { Button, ButtonLink } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { Alert, Spinner } from '../../ui/Feedback';
import { Select, Tabs } from '../../ui/Overlays';
import { AttendanceTab, MessagesTab, OverviewTab, type RangeStats } from './StudentDashboardTabs';
import { inRange, rangeOptions, scopeSessions } from './studentDashboardLogic';
import type { StudentProfile } from './studentProfileLogic';
import type { StudentStat } from './studentStatText';
import type { ClassOverview } from './classOverviewLogic';
import { GvForbidden } from './GvForbidden';
import { isForbidden } from './forbidden';

type ClassStats = { class: RangeStats['class']; rows: StudentStat[] };

export function TeacherStudentPage() {
  const supabase = useDb();
  const { classId = '', studentId = '' } = useParams();
  const [params, setParams] = useSearchParams();
  const query = useQuery({
    queryKey: ['gv-student', classId, studentId],
    queryFn: () =>
      rpc<StudentProfile>(supabase, 'teacher_student_profile', {
        p_class_id: classId,
        p_student_id: studentId,
      }),
    refetchOnWindowFocus: true,
  });
  const overview = useQuery({
    queryKey: ['gv-class', classId],
    queryFn: () => rpc<ClassOverview>(supabase, 'teacher_class_overview', { p_class_id: classId }),
  });
  const scope = scopeSessions(query.data?.sessions ?? [], vnDayBounds().dateKey);
  const ranges = rangeOptions(scope);
  const range = ranges.find((r) => r.key === params.get('khoang')) ?? ranges[0]!;
  const stats = useQuery({
    queryKey: ['gv-student-stats', classId, range.from, range.to],
    enabled: query.isSuccess,
    queryFn: () =>
      rpc<ClassStats>(supabase, 'teacher_class_student_stats', {
        p_class_id: classId,
        ...(range.from === null ? {} : { p_from: range.from }),
        ...(range.to === null ? {} : { p_to: range.to }),
      }),
    refetchOnWindowFocus: true,
  });
  useCrumbTail(query.data?.student.full_name ?? null);
  const back = (
    <Link className="text-link underline" to={`/gv/lop/${classId}`}>
      Về lớp
    </Link>
  );
  if (query.isPending)
    return (
      <div className="mx-auto flex max-w-5xl flex-col gap-3">
        <h1 className="text-h2">Học sinh</h1>
        <Spinner />
      </div>
    );
  if (query.isError)
    return (
      <div className="mx-auto flex max-w-5xl flex-col gap-3">
        <h1 className="text-h2">Học sinh</h1>
        {isForbidden(query.error) ? (
          <GvForbidden kind="generic" />
        ) : (
          <Alert tone="danger">{errorOf(query.error).message}</Alert>
        )}
        <div className="flex gap-3">
          <Button onClick={() => void query.refetch()}>Thử lại</Button>
          {back}
        </div>
      </div>
    );
  const p = query.data;
  const own = stats.data?.rows.find((r) => r.student_id === studentId) ?? null;
  const grade = (overview.data?.class as { grade_name?: string | null } | undefined)?.grade_name;
  const total = overview.data?.class.total_sessions ?? null;
  const lastNo = scope[0]?.session_no ?? null;
  const shown = inRange(scope, range);
  const setParam = (key: string, value: string) =>
    setParams(
      (current) => {
        const next = new URLSearchParams(current);
        next.set(key, value);
        return next;
      },
      { replace: true },
    );
  // Ba tab đọc cùng một lần gọi số liệu; đang tải hoặc lỗi thì báo ngay trong tab.
  const withStats = (render: (s: RangeStats) => ReactNode) =>
    stats.isPending ? (
      <Spinner />
    ) : stats.isError ? (
      <div className="flex flex-col gap-3">
        <Alert tone="danger">{errorOf(stats.error).message}</Alert>
        <div>
          <Button onClick={() => void stats.refetch()}>Thử lại</Button>
        </div>
      </div>
    ) : (
      render({ own, class: stats.data.class })
    );

  return (
    <div className="mx-auto flex max-w-5xl flex-col gap-4">
      <div className="flex flex-wrap items-start justify-between gap-3">
        {/* D-30-12: điện thoại là thẻ đầu trang như Chi tiết lớp (tên, hàng nhãn, dòng thông tin). */}
        <div className="flex flex-col gap-1 max-md:w-full max-md:rounded-control max-md:border max-md:border-border max-md:bg-surface max-md:p-3">
          <h1 className="text-h2">{p.student.full_name}</h1>
          <p className="flex flex-wrap gap-2 empty:hidden">
            {lastNo !== null && total !== null && (
              <Tag>
                Buổi {lastNo}/{total}
              </Tag>
            )}
            {own?.attention.map((a) => (
              <Tag key={a.code} tone="warning" icon="warning">
                {a.text}
              </Tag>
            ))}
          </p>
          <p className="text-body text-fg-muted max-md:text-[14px] max-md:leading-5">
            {[
              p.class.subject_name,
              p.class.code,
              grade ? `Khối ${grade.replace(/^Khối\s+/i, '')}` : null,
              p.student.code,
              p.branch_name,
            ]
              .filter(Boolean)
              .join(' · ')}
          </p>
        </div>
        <ButtonLink
          to={`/gv/ho-tro/tao?lop=${classId}&hs=${studentId}`}
          variant="primary"
          className="max-md:min-h-11 max-md:w-full max-md:text-[14px]"
        >
          Tạo yêu cầu về em này
        </ButtonLink>
      </div>
      <div className="max-w-xs max-md:max-w-none max-md:[&_[role=combobox]]:text-[14px]">
        <p className="text-caption text-fg-muted max-md:text-[14px]">Khoảng thời gian</p>
        <Select
          label="Khoảng thời gian"
          value={range.key}
          onChange={(v) => setParam('khoang', v)}
          options={ranges.map((r) => ({ value: r.key, label: r.label }))}
          className="w-full"
        />
      </div>
      <div className="max-md:[&_[role=tab]]:min-h-11 max-md:[&_[role=tab]]:text-[14px] max-md:[&_section_div]:text-[14px]">
        <Tabs
          label="Hồ sơ học sinh"
          value={params.get('tab') ?? 'tong-quan'}
          onChange={(v) => setParam('tab', v)}
          items={[
            {
              value: 'tong-quan',
              label: 'Tổng quan',
              content: withStats((s) => <OverviewTab stats={s} sessions={shown} />),
            },
            {
              value: 'chuyen-can',
              label: 'Chuyên cần',
              content: withStats((s) => <AttendanceTab stats={s} sessions={shown} />),
            },
            { value: 'loi-nhan', label: 'Lời nhắn', content: <MessagesTab sessions={shown} /> },
          ]}
        />
      </div>
      <p className="max-md:text-[14px] max-md:[&_a]:inline-flex max-md:[&_a]:min-h-11 max-md:[&_a]:items-center">
        {back}
      </p>
    </div>
  );
}
