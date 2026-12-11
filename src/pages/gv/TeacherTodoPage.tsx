// GV-12 Việc cần làm (cổng giáo viên): buổi chưa hoàn tất kèm hạn, và bài BTVN «Nộp sau» chờ cập nhật. Bấm Mở tới GV-04 (buổi) hoặc GV-08 (BTVN).
// Mục «phiếu test chờ chấm» (R-CRM-11): phiếu kiểm tra đầu vào giao cho giáo viên chấm, bấm Mở tới GV-15. Luật R-GV-05, R-GV-11. Chỉ đọc: màn không đổi tình trạng buổi hay bài.
import { useQuery } from '@tanstack/react-query';
import { errorOf, rpc, useDb } from '../../lib/db';
import { vnDayBounds } from '../../lib/vnDay';
import { Button, ButtonLink } from '../../ui/Button';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { formatDateTime } from '../../lib/format';
import type { PendingTestsResult } from './testGrading';
import { cn } from '../../ui/cn';
import { formatDayHeading, hhmm, type MySessionsResult } from './todayLogic';
import {
  deadlineLeftText,
  groupLate,
  isOverdue,
  LOOKBACK_DAYS,
  type LateClass,
  type LateGroup,
  sessionLine,
  sortByDeadline,
} from './todoLogic';
import { GvForbidden } from './GvForbidden';
import { isForbidden } from './forbidden';

const MAX_ROWS = 100; // allow-number: trần phân trang của máy chủ (app.teacher_my_sessions)

/** `testsOnly` (KHO 5.12): chỉ còn mục phiếu chờ chấm; hai mục kia đã có ở Lịch dạy lọc «Việc còn nợ». */
export function TeacherTodoPage({ testsOnly = false }: { testsOnly?: boolean }) {
  const supabase = useDb();
  const todayKey = vnDayBounds().dateKey;
  const open = useQuery({
    queryKey: ['gv-todo-open'],
    enabled: !testsOnly,
    queryFn: () =>
      rpc<MySessionsResult>(supabase, 'teacher_my_sessions', {
        p_mode: 'CAN_LAM',
        p_limit: MAX_ROWS,
      }),
    refetchOnWindowFocus: true,
  });
  // Một lần gọi cho mọi lớp (app.teacher_my_late_homework); lớp không có bài thì máy chủ không trả về.
  const late = useQuery({
    queryKey: ['gv-todo-late'],
    enabled: !testsOnly,
    queryFn: () =>
      rpc<LateClass[]>(supabase, 'teacher_my_late_homework', { p_days: LOOKBACK_DAYS }),
    refetchOnWindowFocus: true,
  });
  const tests = useQuery({
    queryKey: ['gv-todo-tests'],
    queryFn: () =>
      rpc<PendingTestsResult>(supabase, 'teacher_my_pending_tests', { p_limit: MAX_ROWS }),
    refetchOnWindowFocus: true,
  });
  const lateGroups = (late.data ?? []).flatMap((c) => groupLate(c) ?? []);
  // Canvas GV12_trong: cả ba mục đều trống (và tải đủ, không lỗi) thì hiện một trạng thái trống chung.
  const allEmpty =
    open.data?.rows.length === 0 && tests.data?.rows.length === 0 && late.data?.length === 0;
  const now = new Date();
  const title = testsOnly ? 'Phiếu kiểm tra đầu vào chờ chấm' : 'Việc còn nợ';
  if (allEmpty) {
    return (
      <div className="mx-auto flex w-full max-w-xl flex-col gap-4">
        <h1 className="text-h2">Việc còn nợ</h1>
        <div>
          <ButtonLink to="/gv/lich">Xem lịch dạy</ButtonLink>
        </div>
        <StateView
          kind="empty"
          title="Bạn đã làm hết việc"
          headingLevel={2}
          actions={<ButtonLink to="/gv">Về trang Hôm nay</ButtonLink>}
        >
          Không có buổi chưa hoàn tất, bài Nộp sau hay phiếu Test chờ chấm.
        </StateView>
      </div>
    );
  }
  return (
    <div className="mx-auto flex w-full max-w-xl flex-col gap-4">
      <div>
        <div className="flex flex-wrap items-center justify-between gap-2">
          <h1 className="text-h2">{title}</h1>
          <ButtonLink to="/gv/lich">Xem lịch dạy</ButtonLink>
        </div>
        <p className="text-body text-fg-muted">{formatDayHeading(todayKey)}</p>
        {!testsOnly && (
          <p className="text-caption text-fg-muted">
            Sắp theo hạn gần nhất. Chỉ hiện việc của bạn.
          </p>
        )}
      </div>

      {!testsOnly && (
        <>
          <section aria-labelledby="gv12-open" className="flex flex-col gap-2">
            <h2 id="gv12-open" className="text-caption font-semibold text-fg-label">
              BUỔI CHƯA HOÀN TẤT{open.data ? ` · ${open.data.total}` : ''}
            </h2>
            {open.isPending ? (
              <Spinner />
            ) : open.isError && isForbidden(open.error) ? (
              <GvForbidden />
            ) : open.isError ? (
              <Alert tone="danger">
                {errorOf(open.error).message}{' '}
                <Button size="sm" onClick={() => void open.refetch()}>
                  Thử lại
                </Button>
              </Alert>
            ) : open.data.rows.length === 0 ? (
              <p
                className="rounded-control border border-border p-3 text-body"
                data-testid="gv12-empty"
              >
                <span className="font-semibold">Không có buổi nào chưa hoàn tất.</span> Thầy cô đã
                làm đủ việc của các buổi đã dạy.
              </p>
            ) : (
              <ul className="flex flex-col gap-2" aria-label="Buổi chưa hoàn tất">
                {sortByDeadline(open.data.rows).map((s) => {
                  const late = isOverdue(s.deadline_at, now);
                  return (
                    <li
                      key={s.session_id}
                      className={cn(
                        'flex items-center gap-3 rounded-control border p-3',
                        late
                          ? 'border-border bg-danger-subtle text-on-danger-subtle'
                          : 'border-border bg-warning-subtle text-on-warning-subtle',
                      )}
                    >
                      <div className="min-w-0 flex-1">
                        <p className="font-semibold">{sessionLine(s)}</p>
                        <p className="text-caption">
                          {formatDayHeading(s.session_date)} · {hhmm(s.start_time)}–
                          {hhmm(s.end_time)}
                        </p>
                        <p className="text-caption font-medium" data-testid="gv12-deadline">
                          {deadlineLeftText(s.deadline_at, now)}
                        </p>
                        {s.pending_reason && <p className="text-caption">{s.pending_reason}</p>}
                      </div>
                      <ButtonLink to={`/gv/buoi/${s.session_id}`} size="sm">
                        Mở
                      </ButtonLink>
                    </li>
                  );
                })}
              </ul>
            )}
          </section>

          <section aria-labelledby="gv12-late" className="flex flex-col gap-2">
            <h2 id="gv12-late" className="text-caption font-semibold text-fg-label">
              BÀI NỘP SAU CHỜ CẬP NHẬT
            </h2>
            {late.isPending ? (
              <Spinner />
            ) : late.isError ? (
              <Alert tone="danger">
                {errorOf(late.error).message}{' '}
                <Button size="sm" onClick={() => void late.refetch()}>
                  Thử lại
                </Button>
              </Alert>
            ) : (
              <LateList groups={lateGroups} />
            )}
          </section>
        </>
      )}

      <section aria-labelledby="gv12-tests" className="flex flex-col gap-2">
        <h2 id="gv12-tests" className="text-caption font-semibold text-fg-label">
          PHIẾU TEST CHỜ CHẤM{tests.data ? ` · ${tests.data.total}` : ''}
        </h2>
        {tests.isPending ? (
          <Spinner />
        ) : tests.isError ? (
          <Alert tone="danger">
            {errorOf(tests.error).message}{' '}
            <Button size="sm" onClick={() => void tests.refetch()}>
              Thử lại
            </Button>
          </Alert>
        ) : tests.data.rows.length === 0 ? (
          <p
            className="rounded-control border border-border p-3 text-body"
            data-testid="gv12-tests-empty"
          >
            <span className="font-semibold">Không có phiếu Test chờ chấm.</span>
          </p>
        ) : (
          <ul className="flex flex-col gap-2" aria-label="Phiếu Test chờ chấm">
            {tests.data.rows.map((p) => (
              <li
                key={p.test_id}
                className="flex items-center gap-3 rounded-control border border-border bg-surface p-3"
              >
                <div className="min-w-0 flex-1">
                  <p className="font-semibold">{p.student_name ?? 'Học sinh'}</p>
                  <p className="text-caption text-fg-muted">
                    {p.exam_name ?? p.subject_name ?? 'Phiếu Test'} · làm bài{' '}
                    {formatDateTime(p.scheduled_at)}
                  </p>
                  <p className="text-caption font-medium">Chờ chấm</p>
                </div>
                <ButtonLink to={`/gv/phieu-test/${p.test_id}`} size="sm">
                  Mở
                </ButtonLink>
              </li>
            ))}
          </ul>
        )}
      </section>
    </div>
  );
}

function LateList({ groups }: { groups: LateGroup[] }) {
  return (
    <>
      {groups.length === 0 ? (
        <p className="rounded-control border border-border p-3 text-body" data-testid="gv12-empty">
          <span className="font-semibold">Không có bài Nộp sau chờ cập nhật.</span> Các bài BTVN của
          em vắng đều đã có kết quả.
        </p>
      ) : (
        <ul className="flex flex-col gap-2" aria-label="Bài Nộp sau chờ cập nhật">
          {groups.map((g) => (
            <li
              key={g.openSessionId}
              className="flex items-start gap-3 rounded-control border border-border bg-surface p-3"
            >
              <div className="min-w-0 flex-1">
                <p className="font-semibold">
                  {g.title} · {g.total} bài
                </p>
                {g.items.map((item) => (
                  <p key={item.assignedSessionId} className="text-caption text-fg-muted">
                    {item.sessionNo ? `Buổi ${item.sessionNo}` : 'BTVN'} ({item.date.slice(8, 10)}/
                    {item.date.slice(5, 7)}): {item.names.join(', ')}
                  </p>
                ))}
              </div>
              <ButtonLink to={`/gv/buoi/${g.openSessionId}/cham-btvn`} size="sm">
                Mở
              </ButtonLink>
            </li>
          ))}
        </ul>
      )}
    </>
  );
}
