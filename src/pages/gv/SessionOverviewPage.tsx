// Buổi dạy (canvas «Cổng Giáo viên» S03, S03a–c; đường dẫn /gv/buoi/:id): tổng quan buổi, danh sách học sinh cuộn trong thẻ,
// bên phải là nút «Điểm danh» với đồng hồ (app.session_attendance_clock; hạn do máy chủ tính, R-GV-16). Các việc khác của buổi
// đi bằng thanh bước. Không hiện lý do liên hệ phụ huynh (R-DD-05, R-GV-13).
import { deadlineLabel } from './scheduleLogic';
import { Icon } from '../../ui/icons';
import { useQuery } from '@tanstack/react-query';
import type { ReactNode } from 'react';
import { useParams } from 'react-router';
import { errorOf, FORBIDDEN_CODE, rpc, useDb } from '../../lib/db';
import { Button, ButtonLink } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { GvAvatar } from '../../ui/GvAvatar';
import { GvStatusChip } from '../../ui/GvStatusChip';
import { attendanceStatusTone } from '../../ui/gvStatusTone';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { PANEL } from './panelClass';
import { clockRefetchMs, isHeroState, type AttendanceClock } from './attendanceClock';
import { AttendanceHero } from './AttendanceHero';
import { opsExcusedText, type AttendanceSheet } from './attendanceLogic';
import { SessionHeader } from './SessionHeader';
import { EXAM_FORM, shownStamp, type SessionOverview } from './sessionContent';
import { attendanceSheetQuery } from './sessionSheets';
import { SessionStepBar } from './SessionStepBar';
import { useSessionOverview } from './useSessionContent';

export function SessionOverviewPage() {
  const { sessionId = '' } = useParams();
  const supabase = useDb();
  const overview = useSessionOverview(sessionId);
  const sheet = useQuery(attendanceSheetQuery(supabase, sessionId));
  const clock = useQuery({
    queryKey: ['gv-attendance-clock', sessionId],
    queryFn: () =>
      rpc<AttendanceClock>(supabase, 'session_attendance_clock', { p_session_id: sessionId }),
    refetchOnMount: 'always',
    refetchOnWindowFocus: 'always',
    refetchInterval: (q) => clockRefetchMs(q.state.data?.state),
  });

  if (overview.isPending) {
    return (
      <div className="flex min-h-40 items-center justify-center p-4">
        <Spinner />
      </div>
    );
  }
  if (overview.isError) {
    const error = errorOf(overview.error);
    const forbidden = error.code === FORBIDDEN_CODE;
    return (
      <StateView
        kind={forbidden ? 'forbidden' : 'error'}
        title={forbidden ? 'Bạn không xem được buổi này' : 'Không mở được buổi'}
        actions={
          forbidden ? (
            <ButtonLink to="/gv" variant="primary">
              Về Trang chủ
            </ButtonLink>
          ) : (
            <Button variant="primary" onClick={() => void overview.refetch()}>
              Thử lại
            </Button>
          )
        }
      >
        {forbidden ? 'Buổi này không còn thuộc lịch của bạn.' : error.message}
      </StateView>
    );
  }
  const data = overview.data;
  const stamp = shownStamp(data);
  const title = `${data.subject_name ?? data.class_code}${
    data.session_no ? ` · Buổi ${data.session_no}` : ''
  }`;

  return (
    <div className="flex w-full flex-col gap-3 p-4 lg:p-0">
      <SessionHeader
        sessionId={sessionId}
        heading={title}
        session={data}
        badge={
          // Nhãn Đúng hạn, Trễ hạn chỉ hiện ở buổi Hoàn thành (R-GV-15), theo dấu hệ thống đã đóng (R-GV-05).
          stamp && (
            <Tag tone={stamp.late ? 'danger' : 'success'}>
              {stamp.late ? deadlineLabel(`Trễ hạn ${stamp.late_hours}h`) : 'Đúng hạn'}
            </Tag>
          )
        }
      />
      <SessionStepBar sessionId={sessionId} current={0} exam={data?.review_form === 'DIEM'} />
      <div className="grid gap-3 lg:h-[calc(100dvh-14rem)] lg:min-h-96 lg:grid-cols-[minmax(0,3fr)_minmax(0,2fr)]">
        <div className="flex min-h-0 flex-col gap-3">
          <Overview data={data} students={sheet.data?.students.length} />
          <Students
            sheet={sheet.data}
            error={sheet.isError ? errorOf(sheet.error).message : null}
          />
        </div>
        <Side
          clock={clock.data}
          error={clock.isError ? errorOf(clock.error).message : null}
          receivedAt={clock.dataUpdatedAt}
          status={data.status_code}
          exam={data.review_form === EXAM_FORM}
          sessionId={sessionId}
          reload={() => void clock.refetch()}
        />
      </div>
    </div>
  );
}

/** «CS1-… · Buổi 16 / 24». */
function classLine(data: SessionOverview): string {
  if (!data.session_no) return data.class_code;
  const total = data.total_sessions ? ` / ${data.total_sessions}` : '';
  return `${data.class_code} · Buổi ${data.session_no}${total}`;
}

function homeworkLine(data: SessionOverview, prevName: string): string {
  if (data.prev_homework_state !== 'CAN_CHAM') return 'Không có';
  const text = data.prev_homework_text
    ? `${data.prev_homework_text} (giao ở ${prevName})`
    : 'Bài giao buổi trước';
  return `${text} · đã chấm ${data.homework_graded ?? data.homework_done}/${data.homework_present} em`;
}

const CARD = `${PANEL} bg-surface p-4`;

function Overview({ data, students }: { data: SessionOverview; students: number | undefined }) {
  const prevName = data.prev_session_no ? `Buổi ${data.prev_session_no}` : 'buổi trước';
  const rows: [string, ReactNode][] = [
    ['Lớp', classLine(data)],
    // Artifact S03: «Thầy Ngọc Hoàng (giáo viên chính)»; trợ giảng ở dòng riêng.
    ['Giáo viên', data.teacher_name && `${data.teacher_name} (giáo viên chính)`],
    ['Trợ giảng', data.assistant_name],
    [
      'Địa điểm',
      [
        data.branch_name,
        data.room_name && `Phòng ${data.room_name}`,
        students === undefined ? null : `Sĩ số ${students} học sinh`,
      ]
        .filter(Boolean)
        .join(' · '),
    ],
    // «Buổi trước (Buổi n)»: buổi đầu lớp không có buổi trước thì ẩn cả dòng; buổi trước chưa ghi nội dung thì nói rõ.
    [
      `Buổi trước (Buổi ${data.prev_session_no ?? ''})`,
      data.prev_session_no
        ? data.prev_lines?.length
          ? data.prev_lines.join(' · ')
          : 'Chưa ghi nội dung'
        : null,
    ],
    ['BTVN cần chấm', homeworkLine(data, prevName)],
  ];
  return (
    <section aria-labelledby="gv-overview" className={CARD}>
      <h2 id="gv-overview" className="mb-1 text-h3">
        Tổng quan buổi học
      </h2>
      <dl className="divide-y divide-border">
        {rows
          .filter(([, value]) => Boolean(value))
          .map(([label, value]) => (
            <div key={label} className="grid grid-cols-[9rem_minmax(0,1fr)] gap-2 py-2">
              <dt className="text-fg-muted">{label}</dt>
              <dd>{value}</dd>
            </div>
          ))}
      </dl>
    </section>
  );
}

function Students({ sheet, error }: { sheet: AttendanceSheet | undefined; error: string | null }) {
  return (
    <section aria-labelledby="gv-students" className={`${CARD} flex min-h-48 flex-1 flex-col`}>
      <h2 id="gv-students" className="mb-1 text-h3">
        Danh sách học sinh{sheet ? ` (${sheet.students.length})` : ''}
      </h2>
      {error ? (
        <Alert tone="danger">{error}</Alert>
      ) : !sheet ? (
        <Spinner />
      ) : sheet.students.length === 0 ? (
        <p className="text-fg-muted">Buổi chưa có học sinh trong danh sách.</p>
      ) : (
        <ol className="min-h-0 flex-1 divide-y divide-border overflow-y-auto" tabIndex={0}>
          {sheet.students.map((s, i) => {
            const status = sheet.statuses.find((x) => x.code === s.teacher_status_code);
            const excused = opsExcusedText(s, sheet.statuses);
            return (
              // Artifact S03b: dòng cao ~59px, ô chữ tắt 38px, tên ~17px (Ra soát đo 01:33 15/12).
              <li key={s.student_id} className="flex items-center gap-3 py-2.5">
                {/* Artifact S03: số thứ tự nằm trong ô xám nhỏ. */}
                <span className="inline-flex size-6 shrink-0 items-center justify-center rounded-tag bg-[var(--gv-cool-100)] text-[var(--gv-cool-700)] tabular">
                  {i + 1}
                </span>
                <GvAvatar name={s.full_name} size="list" />
                <span className="min-w-0 flex-1 text-h4 font-semibold">{s.full_name}</span>
                {s.is_trial && <Tag tone="info">Học thử</Tag>}
                {excused && (
                  <GvStatusChip tone="info" pill>
                    {excused}
                  </GvStatusChip>
                )}
                <GvStatusChip tone={attendanceStatusTone(s.teacher_status_code)} pill>
                  {status?.name ?? 'Chưa điểm danh'}
                </GvStatusChip>
              </li>
            );
          })}
        </ol>
      )}
    </section>
  );
}

function Side({
  clock,
  error,
  receivedAt,
  status,
  exam,
  sessionId,
  reload,
}: {
  clock: AttendanceClock | undefined;
  error: string | null;
  receivedAt: number;
  status: string;
  /** Buổi Kiểm tra: bước nội dung không bắt buộc nên nút kế tiếp sang Chấm điểm (Q-231). */
  exam: boolean;
  sessionId: string;
  reload: () => void;
}) {
  const attendance = `/gv/buoi/${sessionId}/diem-danh`;
  if (error) {
    return (
      <div className={CARD}>
        <Alert tone="danger">{error}</Alert>
        <Button onClick={reload}>Thử lại</Button>
      </div>
    );
  }
  if (!clock) {
    return (
      <div className={`${CARD} flex items-center justify-center`}>
        <Spinner />
      </div>
    );
  }
  if (isHeroState(clock.state)) {
    return (
      <AttendanceHero
        state={clock.state}
        secondsLeft={clock.seconds_left}
        receivedAt={receivedAt}
        to={attendance}
        onExpire={reload}
      />
    );
  }
  if (clock.state === 'CHUA_CHOT_DS') {
    return (
      <StateView
        kind="empty"
        title="Buổi chưa chốt lịch"
        actions={
          <ButtonLink to={attendance} variant="primary">
            Báo vận hành
          </ButtonLink>
        }
      >
        Chưa có danh sách học sinh nên chưa điểm danh được. Nội dung và BTVN nhập trước được.
      </StateView>
    );
  }
  if (clock.state === 'DA_DIEM_DANH' && clock.attendance_total === 0) {
    return (
      <StateView kind="empty" title="Buổi chưa có học sinh">
        Không có em nào để điểm danh.
      </StateView>
    );
  }
  if (clock.state === 'DA_DIEM_DANH') {
    return (
      <StateView
        kind="empty"
        title={`Đã điểm danh ${clock.attendance_done}/${clock.attendance_total}`}
        actions={
          <>
            <ButtonLink
              to={`/gv/buoi/${sessionId}/${exam ? 'cham-kiem-tra' : 'noi-dung'}`}
              variant="primary"
            >
              {exam ? 'Tiếp theo: Chấm điểm' : 'Tiếp theo: Ghi nội dung buổi'}
              <Icon name="arrowRight" size={16} />
            </ButtonLink>
            <ButtonLink to={attendance}>Xem điểm danh</ButtonLink>
          </>
        }
      >
        Các việc còn lại của buổi ở thanh bước phía trên.
      </StateView>
    );
  }
  const done = status === 'DONE';
  return (
    <StateView
      kind="empty"
      title={done ? 'Buổi đã Hoàn thành.' : 'Buổi đã huỷ'}
      actions={
        done ? (
          <ButtonLink to={`/gv/buoi/${sessionId}/${exam ? 'cham-kiem-tra' : 'cham-nhan-xet'}`}>
            {exam ? 'Xem điểm kiểm tra' : 'Xem nhận xét'}
          </ButtonLink>
        ) : undefined
      }
    >
      {done
        ? `Muốn sửa điểm danh hoặc ${exam ? 'điểm kiểm tra' : 'nhận xét'} thì gửi ticket ở màn của bước đó.`
        : 'Buổi huỷ không điểm danh.'}
    </StateView>
  );
}
