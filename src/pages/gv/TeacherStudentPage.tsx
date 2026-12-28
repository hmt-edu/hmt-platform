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
import { DateInput } from '../../ui/Inputs';
import { toIsoDate } from '../../lib/dateText';
import { Tag } from '../../ui/Data';
import { Alert, Spinner } from '../../ui/Feedback';
import { GvAvatar } from '../../ui/GvAvatar';
import { Select } from '../../ui/Overlays';
import { GvPillTabs } from '../../ui/GvPillTabs';
import { scheduleOfClass } from '../../nav/teacherNav';
import {
  AttendanceTab,
  MessagesTab,
  OverviewTab,
  SummaryCards,
  type RangeStats,
} from './StudentDashboardTabs';
import {
  customRange,
  inRange,
  latestReviewedSessionId,
  onlyCurrentCriteria,
  rangeOptions,
  scopeSessions,
} from './studentDashboardLogic';
import { reviewSheetQuery } from './sessionSheets';
import { ReviewTab } from './StudentReviewTab';
import { HomeworkTab } from './StudentHomeworkTab';
import type { StudentProfile } from './studentProfileLogic';
import type { StudentDashboard } from './studentDashboardData';
import { ExamTab } from './StudentExamTab';
import { ReviewCharts } from './StudentDashboardCharts';
import type { StudentStat } from './studentStatText';
import {
  classSessionProgress,
  sessionByOtherTeacher,
  type ClassOverview,
} from './classOverviewLogic';
import { GvForbidden } from './GvForbidden';
import { isForbidden } from './forbidden';

type ClassStats = { class: RangeStats['class']; rows: StudentStat[] };

/** Số của cả lớp và từng em trong một khoảng ngày (null là không chặn). */
function useRangeStats(classId: string, from: string | null, to: string | null, enabled: boolean) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['gv-student-stats', classId, from, to],
    enabled,
    queryFn: () =>
      rpc<ClassStats>(supabase, 'teacher_class_student_stats', {
        p_class_id: classId,
        ...(from === null ? {} : { p_from: from }),
        ...(to === null ? {} : { p_to: to }),
      }),
    refetchOnWindowFocus: true,
  });
}

/** Số liệu hồ sơ trong một khoảng ngày (app.teacher_student_dashboard, mig 756). */
function useDashboard(
  classId: string,
  studentId: string,
  from: string | null,
  to: string | null,
  enabled: boolean,
) {
  const supabase = useDb();
  return useQuery({
    queryKey: ['gv-student-dashboard', classId, studentId, from, to],
    enabled,
    queryFn: () =>
      rpc<StudentDashboard>(supabase, 'teacher_student_dashboard', {
        p_class_id: classId,
        p_student_id: studentId,
        ...(from === null ? {} : { p_from: from }),
        ...(to === null ? {} : { p_to: to }),
      }),
    refetchOnWindowFocus: true,
  });
}

/** "2026-11-05" → Date 00:00 giờ máy, cho ô ngày. */
const dayOf = (iso: string | null) => (iso === null ? null : new Date(`${iso}T00:00:00`));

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
  const ranges = [...rangeOptions(scope), customRange(params.get('tu'), params.get('den'))];
  const range = ranges.find((r) => r.key === params.get('khoang')) ?? ranges[0]!;
  const stats = useRangeStats(classId, range.from, range.to, query.isSuccess);
  const courseStats = useRangeStats(classId, null, null, query.isSuccess);
  // V3 (Ra soát, Tester 13/12): chỉ hiện tiêu chí của bộ đang dùng, tên lấy từ phiếu nhận xét của buổi GẦN NHẤT ĐÃ CÓ nhận xét
  // (buổi mới nhất chưa mở nhận xét thì phiếu rỗng). Giáo viên không đọc được cấu hình rubric (chỉ quản trị), nên không có nguồn khác ở giao diện.
  const rawBoard = useDashboard(classId, studentId, range.from, range.to, query.isSuccess);
  const rawCourseBoard = useDashboard(classId, studentId, null, null, query.isSuccess);
  // Nhóm 1(b) RS-1409: buổi do giáo viên khác dạy thì review_grading_sheet trả 400; bỏ các buổi đó (cờ is_mine từ lớp, mig 844).
  const notMine = new Set(
    (overview.data?.sessions ?? []).filter(sessionByOtherTeacher).map((s) => s.id),
  );
  const reviewedSession = latestReviewedSessionId(rawCourseBoard.data?.sessions ?? [], notMine);
  const currentSheet = useQuery({
    ...reviewSheetQuery(supabase, reviewedSession ?? undefined),
    enabled: reviewedSession !== null,
    retry: false,
  });
  const currentNames = currentSheet.data?.criteria.map((c) => c.name);
  const onlyCurrent = <T extends { data?: StudentDashboard | undefined }>(q: T): T =>
    q.data
      ? { ...q, data: { ...q.data, criteria: onlyCurrentCriteria(q.data.criteria, currentNames) } }
      : q;
  const board = onlyCurrent(rawBoard);
  const courseBoard = onlyCurrent(rawCourseBoard);
  useCrumbTail(query.data?.student.full_name ?? null);
  const back = (
    <Link className="text-link underline" to={`/gv/lop/${classId}`}>
      Về lớp
    </Link>
  );
  if (query.isPending)
    return (
      <div className="flex max-w-5xl flex-col gap-3">
        <h1 className="text-h2">Học sinh</h1>
        <Spinner />
      </div>
    );
  if (query.isError)
    return (
      <div className="flex max-w-5xl flex-col gap-3">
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
  const ownRow = (data: ClassStats) => data.rows.find((r) => r.student_id === studentId) ?? null;
  const own = courseStats.data ? ownRow(courseStats.data) : null;
  const grade = (overview.data?.class as { grade_name?: string | null } | undefined)?.grade_name;
  const total = overview.data?.class.total_sessions ?? null;
  // F3: cùng chuẩn «Buổi Done / tổng» với Chi tiết lớp và Danh sách lớp.
  const progress = overview.data ? classSessionProgress(overview.data) : null;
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
  const failed = (error: unknown, retry: () => void) => (
    <div className="flex flex-col gap-3">
      <Alert tone="danger">{errorOf(error).message}</Alert>
      <div>
        <Button onClick={retry}>Thử lại</Button>
      </div>
    </div>
  );
  // Mỗi tab cần bảng số (dashboard) và, ở hai tab đầu, số của cả lớp trong cùng khoảng.
  const withBoard = (b: typeof board, render: (d: StudentDashboard) => ReactNode) =>
    b.isPending ? (
      <Spinner />
    ) : b.isError ? (
      failed(b.error, () => void b.refetch())
    ) : (
      render(b.data)
    );
  const withData = (
    q: typeof stats,
    b: typeof board,
    render: (s: RangeStats, d: StudentDashboard) => ReactNode,
  ) =>
    q.isPending ? (
      <Spinner />
    ) : q.isError ? (
      failed(q.error, () => void q.refetch())
    ) : (
      withBoard(b, (d) => render({ own: ownRow(q.data), class: q.data.class }, d))
    );
  // Artifact GV13 (Ra soát 00:59): ô «Tháng 12/2026 ⌄» cùng hàng với hai nút, không chữ nhìn thấy phía trên; ô ngày hiện dưới khi «Tự chọn».
  const filterSelect = (
    <Select
      label="Khoảng thời gian"
      icon="calendar"
      className="w-full max-w-xs md:w-56"
      value={range.key}
      onChange={(v) => setParam('khoang', v)}
      options={ranges.map((r) => ({ value: r.key, label: r.label }))}
    />
  );
  const filterDates =
    range.key === 'custom' ? (
      <div className="flex flex-wrap gap-3">
        <DateInput
          label="Từ ngày"
          value={dayOf(range.from)}
          max={dayOf(range.to) ?? undefined}
          onChange={(d) => setParam('tu', d ? toIsoDate(d) : '')}
        />
        <DateInput
          label="Đến ngày"
          value={dayOf(range.to)}
          min={dayOf(range.from) ?? undefined}
          onChange={(d) => setParam('den', d ? toIsoDate(d) : '')}
        />
      </div>
    ) : null;

  return (
    <div className="flex flex-col gap-4">
      {/* Điện thoại (ảnh GV2-05_dt_ho_so): một thẻ đầu trang, nút rộng hết thẻ nằm trong thẻ. Laptop (artifact GV13):
          thẻ trắng bo 14px, viền nhạt, bóng nhẹ như PANEL. */}
      <div className="flex flex-wrap items-start justify-between gap-3 bg-surface max-md:rounded-control max-md:border max-md:border-border max-md:p-3 md:rounded-panel md:border md:border-[var(--gv-cool-100)] md:px-4 md:py-3.5 md:shadow-panel">
        <div className="flex items-start gap-3">
          <GvAvatar name={p.student.full_name} size="lg" />
          <div className="flex flex-col gap-1">
            <h1 className="text-h2">{p.student.full_name}</h1>
            {/* Artifact GV13: chip trạng thái học «Đang học» (không phải cảnh báo điểm). */}
            <p className="flex flex-wrap gap-2">
              <Tag tone={own === null && courseStats.data ? 'neutral' : 'success'}>
                {own === null && courseStats.data ? 'Không còn xếp lớp' : 'Đang học'}
              </Tag>
            </p>
            <p className="flex flex-wrap gap-x-3 text-body text-fg-muted max-md:text-[14px] max-md:leading-5">
              {p.class.subject_name && (
                <span>
                  Môn <b className="text-fg">{p.class.subject_name}</b>
                </span>
              )}
              {progress !== null && (
                <span>
                  Buổi <b className="text-fg">{progress}</b>
                </span>
              )}
              {grade && (
                <span>
                  Khối <b className="text-fg">{grade.replace(/^Khối\s+/i, '')}</b>
                </span>
              )}
            </p>
            <p className="text-caption text-fg-muted max-md:text-[14px] max-md:leading-5">
              {/* Artifact GV13: lớp, cơ sở, và mã có nhãn «Mã học sinh». */}
              {[
                p.class.code,
                p.branch_name,
                p.student.code ? `Mã học sinh ${p.student.code}` : null,
              ]
                .filter(Boolean)
                .join(' · ')}
            </p>
          </div>
        </div>
        {/* UX HS-1, HS-2 (khung GV2-05_ho_so_dashboard, ảnh GV2-05_dt_ho_so_*): hai nút đứng cạnh nhau bên phải;
            artifact GV13: nút cam «Gửi yêu cầu» đứng cuối bên phải (laptop); điện thoại đảo ngược nên nằm trên. */}
        <div className="flex flex-col gap-3 max-md:w-full md:items-end">
          <div className="flex flex-wrap items-center gap-2 max-md:w-full max-md:flex-col-reverse md:justify-end">
            {filterSelect}
            {/* Canvas GV13: «Mở buổi học của lớp» mở Lịch dạy lọc theo lớp. */}
            <ButtonLink
              to={scheduleOfClass(classId)}
              icon="calendar"
              className="max-md:min-h-11 max-md:w-full max-md:text-[14px]"
            >
              Mở buổi học của lớp
            </ButtonLink>
            <ButtonLink
              to={`/gv/ho-tro/tao?class_id=${classId}&student_id=${studentId}&tu=ho-so`}
              variant="primary"
              icon="send"
              className="max-md:min-h-11 max-md:w-full max-md:text-[14px]"
            >
              Gửi yêu cầu
            </ButtonLink>
          </div>
          {filterDates}
        </div>
      </div>
      {withData(stats, board, (s, d) => (
        <SummaryCards stats={s} dashboard={d} />
      ))}
      <div className="max-md:[&_[role=tab]]:min-h-11 max-md:[&_[role=tab]]:text-[14px] max-md:[&_section_div]:text-[14px]">
        <GvPillTabs
          label="Hồ sơ học sinh"
          value={params.get('tab') ?? 'tong-quan'}
          onChange={(v) => setParam('tab', v)}
          items={[
            {
              value: 'tong-quan',
              label: 'Tổng quan',
              // Hàng nút lọc đứng ngoài phần chờ số, để không biến mất mỗi lần đổi khoảng.
              content: (
                <div className="flex flex-col gap-4">
                  {withData(stats, board, (s) => (
                    <OverviewTab
                      stats={s}
                      classId={classId}
                      studentId={studentId}
                      range={{ from: range.from, to: range.to }}
                    />
                  ))}
                </div>
              ),
            },
            {
              value: 'chuyen-can',
              label: 'Lịch sử chuyên cần',
              content: withData(courseStats, courseBoard, (s, d) => (
                <AttendanceTab stats={s} dashboard={d} sessions={scope} total={total} />
              )),
            },
            {
              value: 'nhan-xet',
              label: 'Nhận xét',
              content: (
                <div className="flex flex-col gap-4">
                  {withBoard(board, (d) => (
                    <ReviewCharts dashboard={d} />
                  ))}
                  {withData(stats, board, (s, d) => (
                    <ReviewTab
                      sessions={shown}
                      criteria={d.criteria}
                      series={d.sessions}
                      average={s.own?.review_avg ?? null}
                    />
                  ))}
                </div>
              ),
            },
            {
              value: 'btvn',
              label: 'Bài tập về nhà',
              content: withData(courseStats, courseBoard, (s, d) => (
                <HomeworkTab stats={s} sessions={d.sessions} />
              )),
            },
            {
              value: 'kiem-tra',
              label: 'Bài kiểm tra',
              content: withBoard(courseBoard, (d) => <ExamTab exams={d.exams} />),
            },
            {
              value: 'loi-nhan',
              label: 'Lời nhắn',
              content: withBoard(courseBoard, (d) => (
                <MessagesTab dashboard={d} sessionCount={scope.length} />
              )),
            },
          ]}
        />
      </div>
      <p className="max-md:text-[14px] max-md:[&_a]:inline-flex max-md:[&_a]:min-h-11 max-md:[&_a]:items-center">
        {back}
      </p>
    </div>
  );
}
