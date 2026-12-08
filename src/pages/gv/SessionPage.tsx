// Màn Buổi dạy của cổng Giáo viên (khung GV2-01): một trang cho cả buổi. Luật: R-GV-08, R-GV-17, R-GV-19, R-GV-20, R-GV-21, R-V2-35, R-V2-36.
// Tự lưu (Chat chốt 08/12 23:51, thay «Bấm Lưu mới ghi»): điểm danh lưu ngay khi bấm; nội dung, BTVN giao mới, nhận xét chung lưu khi
// rời ô hoặc ngừng gõ. Anh Trường 08/12 23:21: laptop hai cột (Thiết lập chung trái, Học sinh phải); bỏ «Theo từng em»,
// «Chấm theo cột», «Chấm BTVN buổi trước» trên màn này; nhận xét từng em mở bằng chính ô «Nhận xét» của bảng.
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { useEffect, useRef, useState } from 'react';
import { useNavigate, useParams } from 'react-router';
import { useBoolSetting, errorOf, FORBIDDEN_CODE, useDb } from '../../lib/db';
import { formatDate, formatNumber } from '../../lib/format';
import { Button, ButtonLink } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { UnsavedGuard } from '../../ui/Dialogs';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { useMedia } from '../../ui/useMedia';
import { useToast } from '../../ui/toastContext';
import { AttendanceDialogs } from './AttendanceDialogs';
import { ClassReportExport } from './ClassReportExport';
import { sessionExportKey } from './classReport';
import { countMarked, effectiveStatus } from './attendanceLogic';
import { CompleteDialog } from './CompleteDialog';
import { ContentConflictDialog } from './ContentConflictDialog';
import { MissingAlert } from './MissingAlert';
import { ProgressStrip } from './ProgressStrip';
import { stepPathOf } from './sessionCompletion';
import { EMPTY_DRAFT, isReviewEditable, isStudentComplete } from './review';
import { buildReviewCard } from './exportCard';
import { ExportPanel } from './ExportPanel';
import { useExportedStudents } from './useExported';
import { ReviewDrawer } from './ReviewDrawer';
import { reviewSummary } from './reviewSummary';
import { cleanLines, EXAM_FORM, type SessionOverview } from './sessionContent';
import { useReviewSheet } from './useReview';
import { dayChip } from './scheduleLogic';
import { hasEnded, missingNotice, progressCards } from './sessionProgress';
import { SessionSetupSection } from './SessionSetupSection';
import { attendanceSheetQuery, usePrefetchSessionSheets } from './sessionSheets';
import { buildSteps } from './sessionSteps';
import { gradingNextStep } from './sessionNextStep';
import { sessionMainAction } from './sessionMainAction';
import { SessionStudentTable } from './SessionStudentTable';
import { EditTicketDialog, OpsReportDialog } from './SessionTicketDialogs';
import { needsOpsReport, type EditTarget } from './sessionTicket';
import { contentGoesFirst, runSaves } from './sessionSave';
import { useAttendanceDraft } from './useAttendanceDraft';
import { AutoSaveStatusView } from './AutoSaveStatusView';
import { TEXT_SAVE_DELAY_MS, useAutoSave } from './useAutoSave';
import { useContentDraft } from './useContentDraft';
import { useSessionOverview } from './useSessionContent';

export function SessionPage() {
  const { sessionId } = useParams();
  const query = useSessionOverview(sessionId);
  usePrefetchSessionSheets(sessionId);

  if (query.isPending) {
    return (
      <div className="flex min-h-40 items-center justify-center p-4">
        <Spinner />
      </div>
    );
  }
  if (query.isError) {
    const error = errorOf(query.error);
    const forbidden = error.code === FORBIDDEN_CODE;
    return (
      <StateView
        kind={forbidden ? 'forbidden' : 'error'}
        title={forbidden ? 'Bạn không có quyền xem buổi này' : 'Không mở được buổi'}
        actions={
          forbidden ? undefined : (
            <Button variant="primary" onClick={() => void query.refetch()}>
              Thử lại
            </Button>
          )
        }
      >
        {error.message}
      </StateView>
    );
  }
  // key theo buổi: đổi buổi thì bỏ bản nháp của buổi trước.
  return (
    <SessionView
      key={query.data.session_id}
      overview={query.data}
      reload={() => void query.refetch()}
    />
  );
}

/** Dưới ngưỡng `lg`: bố cục điện thoại. */
const BELOW_LAPTOP = '(max-width: 1023px)';

const STATUS_TAG: Record<string, string> = {
  NHAP: 'Nháp',
  DA_CHOT: 'Chốt lịch',
  DONE: 'Hoàn thành',
};

function Header({ overview }: { overview: SessionOverview }) {
  const { completion } = overview;
  return (
    <div className="min-w-0">
      <h1 className="text-h2">
        {overview.subject_name ?? overview.class_code}
        {/* Quy ước canvas v7: tên buổi luôn kèm thứ và ngày, «Buổi 20 · T2 30/11». */}
        {overview.session_no ? ` · Buổi ${overview.session_no}` : ''}
        {` · ${dayChip(overview.session_date).weekday} ${formatDate(overview.session_date).slice(0, 5)}`}
      </h1>
      <p className="mt-1 flex flex-wrap items-center gap-2">
        <Tag>{STATUS_TAG[overview.status_code] ?? 'Đã huỷ'}</Tag>
        {completion && (
          <Tag tone={completion.late ? 'danger' : 'success'}>
            {completion.late ? `Trễ hạn ${formatNumber(completion.late_hours)} giờ` : 'Đúng hạn'}
          </Tag>
        )}
      </p>
      <p className="mt-1 flex flex-wrap gap-x-4 text-body text-fg-muted">
        <span>
          {formatDate(overview.session_date)} · {overview.start_time.slice(0, 5)}–
          {overview.end_time.slice(0, 5)}
        </span>
        {overview.type_name && <span>{overview.type_name}</span>}
        {overview.room_name && <span>Phòng {overview.room_name}</span>}
        {overview.teacher_name && <span>Giáo viên {overview.teacher_name}</span>}
        {overview.assistant_name && <span>Trợ giảng {overview.assistant_name}</span>}
        <span className="text-caption">{overview.class_code}</span>
      </p>
    </div>
  );
}

function SessionView({ overview, reload }: { overview: SessionOverview; reload: () => void }) {
  const supabase = useDb();
  const toast = useToast();
  const client = useQueryClient();
  const requiresReview = useBoolSetting('session_done_requires_review');
  const id = overview.session_id;
  const navigate = useNavigate();
  const sheet = useQuery({ ...attendanceSheetQuery(supabase, id), refetchOnWindowFocus: false });
  const attendance = useAttendanceDraft(id, sheet.data);
  const content = useContentDraft(overview, reload);
  const [completing, setCompleting] = useState(false);
  const [editTicket, setEditTicket] = useState<EditTarget | null>(null);
  const [reportingOps, setReportingOps] = useState(false);
  const [reviewing, setReviewing] = useState<string | null>(null);
  const rows = useRef<Record<string, HTMLElement | null>>({});

  const phone = useMedia(BELOW_LAPTOP);
  // Buổi Kiểm tra chấm bằng điểm ở màn riêng, không có ngăn kéo nhận xét.
  const usesCriteria = overview.review_form !== EXAM_FORM;
  const reviewable =
    usesCriteria && (overview.status_code === 'DA_CHOT' || overview.status_code === 'DONE');
  const reviewSheet = useReviewSheet(reviewable ? id : undefined);
  // Lượt tải sớm có thể đã lấy màn chấm của buổi không chấm theo tiêu chí: chỉ dùng khi buổi chấm được.
  const review = reviewable && reviewSheet.data?.criteria.length ? reviewSheet.data : null;
  const reviewEditable = review
    ? isReviewEditable(review.session.status_code, review.session.review_form)
    : false;
  const exported = useExportedStudents(id, reviewable);
  // Cột «Xuất báo cáo» (Chat 08/12 23:50): phiếu từng em, chỉ khi em đã chấm đủ và đã lưu (cùng luật với màn Nhận xét).
  const exportSet = new Set(exported.data ?? []);
  const exportItems = review
    ? review.students.map((s) => ({
        studentId: s.student_id,
        name: s.full_name,
        card: isStudentComplete(EMPTY_DRAFT, s, review.criteria)
          ? buildReviewCard(review, s)
          : null,
        exported: exportSet.has(s.student_id),
      }))
    : [];
  const now = new Date();
  const listed = overview.status_code === 'DA_CHOT' || overview.status_code === 'DONE';
  const done = overview.status_code === 'DONE';
  const notice = missingNotice(overview, now, requiresReview);
  const steps = buildSteps(overview);
  const dirty = content.dirty || attendance.dirty;
  const noStudents = sheet.data?.students.length === 0;
  const next = gradingNextStep(steps, {
    isExam: overview.review_form === EXAM_FORM,
    done,
    dirty,
    hasContent: cleanLines(content.lines).length > 0,
    allMarked:
      !!sheet.data &&
      sheet.data.students.length > 0 &&
      countMarked(sheet.data.students, attendance.draft) === sheet.data.students.length,
  });
  const drawerStudent = sheet.data?.students.find((s) => s.student_id === reviewing);
  const drawerAttendance =
    sheet.data && drawerStudent
      ? {
          statuses: sheet.data.statuses,
          value: effectiveStatus(drawerStudent, attendance.draft),
          changed: attendance.dirty,
          disabled: done,
          saving: attendance.saving,
          onChoose: (code: string | null) => attendance.choose(drawerStudent, code),
        }
      : null;

  // Tự lưu. Nội dung đang bị chặn (chưa có dòng nào) thì chưa gửi phần nội dung, báo ngay dưới (không đổi luật «cần ít nhất một dòng»).
  const contentReady = content.dirty && content.blocker === null;
  const contentSig = contentReady
    ? JSON.stringify({ l: content.lines, h: content.homework, c: content.comment })
    : '';
  const attendanceSig = attendance.dirty ? JSON.stringify(attendance.draft) : '';
  const auto = useAutoSave({
    enabled: content.editable || !done,
    signature: contentSig || attendanceSig ? `${contentSig}|${attendanceSig}` : '',
    run: async () => {
      const saveContent = contentReady ? [() => content.submit(undefined, true)] : [];
      const saveAttendance = attendance.dirty ? [() => attendance.save(true)] : [];
      // Thứ tự quan trọng: xem sessionSave.ts (mỗi lần ghi máy chủ có thể làm buổi Done ngay).
      const ok = await runSaves(
        contentGoesFirst(overview, content.blocker !== null)
          ? [...saveContent, ...saveAttendance]
          : [...saveAttendance, ...saveContent],
      );
      // Nội dung buổi, BTVN cũng in trong báo cáo lớp: lưu xong thì dữ liệu xuất trong bộ nhớ đệm coi như cũ (RS-30-42 (6)).
      await client.invalidateQueries({ queryKey: sessionExportKey(id) });
      if (!ok) throw new Error('xem báo lỗi ngay phần đó trên màn.');
    },
  });
  const { schedule } = auto;
  // Bấm điểm danh: lưu ngay. Gõ chữ: chờ ngừng gõ (rời ô thì lưu ngay, xem onBlurCapture ở khối Thiết lập chung).
  useEffect(() => {
    if (attendanceSig) schedule(0);
  }, [attendanceSig, schedule]);
  useEffect(() => {
    if (contentSig) schedule(TEXT_SAVE_DELAY_MS);
  }, [contentSig, schedule]);

  /** Lưu nhận xét có thể làm buổi Done ngay, khi đó phần đang sửa trên trang bị từ chối: lưu trang trước rồi mới mở ngăn kéo. */
  async function openReview(studentId: string) {
    if (dirty && !(await auto.flush())) {
      toast({
        tone: 'warning',
        title: 'Còn thay đổi trên trang chưa lưu được. Thử lại rồi mới chấm nhận xét.',
      });
      return;
    }
    setReviewing(studentId);
  }

  /** Hai em trùng họ tên thì nhảy tới em đứng trước. */
  function jumpTo(name: string) {
    const first = sheet.data?.students.find((s) => s.full_name === name);
    const row = first ? rows.current[first.student_id] : null;
    row?.scrollIntoView({ block: 'center' });
    row?.focus();
  }

  /** Nút «Nhập nội dung buổi» của dải Còn thiếu: đưa tới dòng nội dung đầu; không có ô (chỉ xem) thì mở màn nội dung. */
  function goToContent() {
    const line = document.querySelector<HTMLInputElement>('#thiet-lap-chung input');
    if (!line) {
      void navigate(`/gv/buoi/${id}/noi-dung`);
      return;
    }
    line.scrollIntoView({ block: 'center' });
    line.focus();
  }

  // B4: mỗi lúc chỉ một nút cam chính trên màn (nút Lưu ở thanh dưới chỉ bấm được khi có thay đổi).
  const mainAction = sessionMainAction({
    unsaved: dirty,
    opsReport: needsOpsReport(overview, now),
    nextIsPrimary: Boolean(next.button?.primary),
    canExport: Boolean(listed) && done,
  });
  const students = listed && (
    <section aria-labelledby="gv2-students" className="rounded-lg border border-border bg-surface">
      <div className="flex flex-wrap items-center gap-2 border-b border-border px-4 py-3">
        <h2 id="gv2-students" className="text-h4">
          Học sinh
        </h2>
        {sheet.data && !noStudents && (
          <span className="text-caption text-fg-muted">
            {sheet.data.students.length} em · đã điểm danh{' '}
            {countMarked(sheet.data.students, attendance.draft)}/{sheet.data.students.length}
          </span>
        )}
        <span className="grow" />
        {!done && !noStudents && sheet.data?.statuses[0] && (
          // R-GV-20: điểm danh để trống, nút này chỉ điền các em còn trống.
          <Button
            icon="check"
            className="max-lg:min-h-11"
            onClick={() => attendance.fillEmpty(sheet.data.statuses[0]!.code)}
          >
            Cả lớp có mặt
          </Button>
        )}
      </div>
      {sheet.isPending && (
        <div className="p-4">
          <Spinner />
        </div>
      )}
      {sheet.isError && (
        <div className="flex flex-col items-start gap-2 p-4">
          <Alert tone="danger">{errorOf(sheet.error).message}</Alert>
          <Button onClick={() => void sheet.refetch()}>Thử lại</Button>
        </div>
      )}
      {noStudents && (
        <p className="p-4 text-body text-fg-muted">Buổi chưa có học sinh trong danh sách.</p>
      )}
      {sheet.data && !noStudents && (
        <>
          <SessionStudentTable
            students={sheet.data.students}
            statuses={sheet.data.statuses}
            draft={attendance.draft}
            disabled={done}
            onChoose={(student, code) => attendance.choose(student, code)}
            {...(review
              ? {
                  review: {
                    summaryOf: (studentId: string) => {
                      const row = review.students.find((s) => s.student_id === studentId);
                      return row ? reviewSummary(row, review.criteria, reviewEditable) : null;
                    },
                    onOpen: (studentId: string) => void openReview(studentId),
                    exportCell: (studentId: string, studentName: string) =>
                      review.students.some((s) => s.student_id === studentId) ? (
                        <ExportPanel
                          compact
                          showAll={false}
                          oneLabel="Xuất"
                          label={`Xuất báo cáo ${studentName}`}
                          oneAriaLabel={`Xuất: ${studentName}`}
                          sessionId={id}
                          classCode={review.session.class_code}
                          sessionDate={review.session.session_date}
                          currentStudentId={studentId}
                          dirty={false}
                          items={exportItems}
                        />
                      ) : (
                        <span />
                      ),
                  },
                }
              : {})}
            rowRef={(studentId, el) => {
              rows.current[studentId] = el;
            }}
          />
          <AttendanceDialogs attendance={attendance} statuses={sheet.data.statuses} />
        </>
      )}
      {/* Chân khối: bước tiếp theo sau điểm danh, một lối sang màn chấm. */}
      <div
        hidden={noStudents}
        className="flex flex-wrap items-center gap-2 border-t border-border bg-surface-subtle px-4 py-3 [&[hidden]]:hidden"
      >
        <p className="min-w-0 grow text-body max-lg:basis-full max-lg:text-[14px]">{next.text}</p>
        {next.button.enabled ? (
          <ButtonLink
            to={stepPathOf(id, 'grading')}
            variant={mainAction === 'next' ? 'primary' : 'secondary'}
            className="max-lg:min-h-11 max-lg:grow"
          >
            {next.button.label}
          </ButtonLink>
        ) : (
          // Chưa đủ nội dung buổi và điểm danh: nút xám, không bấm được (anh Trường 08/12 23:21).
          <Button disabled className="max-lg:min-h-11 max-lg:grow">
            {next.button.label}
          </Button>
        )}
      </div>
    </section>
  );

  return (
    <div className="flex w-full flex-col gap-4 p-4">
      {/* Đang lưu thì không hỏi; còn phần chưa lưu được (đang chờ, lỗi, nội dung bị chặn) thì hỏi lại. */}
      <UnsavedGuard
        when={dirty && auto.status.state !== 'saving'}
        title="Rời trang khi còn phần chưa lưu?"
        description="Có thay đổi chưa lưu được. Rời trang thì các thay đổi này sẽ mất."
      />
      <header className="flex flex-wrap items-start justify-between gap-3">
        <Header overview={overview} />
        <div className="flex flex-wrap items-center gap-2">
          {/* R-GV-22: báo cáo lớp (ảnh dài, PDF) cho buổi Đã chốt hoặc Done; hàm ghi cờ tự chặn buổi chưa tới giờ. */}
          {listed && (
            <ClassReportExport sessionId={id} primary={mainAction === 'export'} disabled={dirty} />
          )}
          {/* R-GV-19: Done tay là nút phụ, chỉ hiện sau giờ kết thúc. */}
          {overview.status_code === 'DA_CHOT' && hasEnded(overview, now) && (
            <Button onClick={() => setCompleting(true)}>Kiểm và hoàn tất</Button>
          )}
          {needsOpsReport(overview, now) && (
            <Button
              variant={mainAction === 'ops' ? 'primary' : 'secondary'}
              icon="headset"
              onClick={() => setReportingOps(true)}
            >
              Báo vận hành
            </Button>
          )}
        </div>
      </header>
      <AutoSaveStatusView status={auto.status} onRetry={() => void auto.flush()} />
      {content.dirty && content.blocker && (
        <p role="status" className="text-caption text-on-warning-subtle">
          Chưa lưu được nội dung buổi: {content.blocker}
        </p>
      )}

      {!listed && (
        <Alert tone="info" title="Buổi chưa chốt lịch.">
          Chưa có dòng điểm danh nên chưa điểm danh, chưa chấm được. Giáo viên không tạo dòng điểm
          danh. Danh sách sẽ được hệ thống chốt trước giờ học. Nội dung và BTVN nhập trước được.
        </Alert>
      )}
      {/* Điện thoại: điểm danh đứng ngay dưới đầu trang (khung GV2-01_dien_thoai). */}
      {phone && students}
      {listed && <ProgressStrip cards={progressCards(overview, now)} onSelect={{}} />}
      {notice && <MissingAlert notice={notice} onJump={jumpTo} onContent={goToContent} />}
      {done && (
        <Alert tone="info">
          <div className="flex flex-wrap items-center gap-x-4 gap-y-2">
            <p className="min-w-0 flex-1">
              <b>Buổi đã Hoàn thành.</b> Muốn sửa điểm danh hoặc nhận xét, thầy cô gửi ticket để
              quản lý duyệt. BTVN «Nộp sau» thầy cô sửa thẳng được.
            </p>
            {/* Điện thoại đứng ở màn điểm danh nên chọn sẵn loại sửa điểm danh. */}
            <Button icon="headset" onClick={() => setEditTicket(phone ? 'DIEM_DANH' : 'NHAN_XET')}>
              {phone ? 'Gửi ticket sửa điểm danh' : 'Gửi ticket sửa nhận xét'}
            </Button>
          </div>
        </Alert>
      )}

      {/* Laptop: Thiết lập chung bên trái, Học sinh bên phải để lớp đông không phải cuộn nhiều (anh Trường 08/12 23:21). Điện thoại một cột. */}
      {phone || !students ? (
        <div onBlurCapture={() => void auto.flush()}>
          <SessionSetupSection overview={overview} content={content} />
        </div>
      ) : (
        <div className="grid grid-cols-2 items-start gap-4">
          <div onBlurCapture={() => void auto.flush()}>
            <SessionSetupSection overview={overview} content={content} />
          </div>
          {students}
        </div>
      )}

      {attendance.saveError && <Alert tone="danger">{attendance.saveError}</Alert>}

      <CompleteDialog
        overview={overview}
        unsaved={dirty}
        requiresReview={requiresReview}
        open={completing}
        onOpenChange={setCompleting}
      />
      <ContentConflictDialog content={content} />
      {/* Chỉ gắn khi mở: đóng hộp là bỏ chữ đang gõ và lỗi cũ. */}
      {editTicket && (
        <EditTicketDialog
          overview={overview}
          preferred={editTicket}
          onClose={() => setEditTicket(null)}
        />
      )}
      {reportingOps && (
        <OpsReportDialog overview={overview} onClose={() => setReportingOps(false)} />
      )}
      {review && reviewing && (
        <ReviewDrawer
          sheet={review}
          studentId={reviewing}
          onSelect={setReviewing}
          onClose={() => setReviewing(null)}
          classId={overview.class_id ?? null}
          attendance={drawerAttendance}
        />
      )}
    </div>
  );
}
