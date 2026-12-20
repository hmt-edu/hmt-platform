import { useState } from 'react';
import { GvStepFooter } from './GvStepFooter';
import { EmptySessionNotice } from './EmptySessionNotice';
import { useEmptySessionNotice } from './useEmptySessionNotice';
import { TEXT_SAVE_DELAY_MS, useAutoSave } from './useAutoSave';
import { Navigate, useParams } from 'react-router';
import { Button, ButtonLink } from '../../ui/Button';
import { SessionHeader } from './SessionHeader';
import { SessionStepBar } from './SessionStepBar';
import { Tag } from '../../ui/Data';
import { Icon } from '../../ui/icons';
import { ConfirmDialog, UnsavedGuard } from '../../ui/Dialogs';
import { cn } from '../../ui/cn';
import { INPUT_CLASS, TEXTAREA_CLASS } from '../../ui/Field';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { errorOf, FORBIDDEN_CODE } from '../../lib/db';
import {
  anyDirty,
  buildExamSave,
  entryOf,
  EXAM_STATUSES,
  examCounts,
  gradingBlocked,
  hasSave,
  initialDraft,
  isExamEditable,
  isMarked,
  scoreLabel,
  withStatus,
  type ExamConfig,
  type ExamCounts,
  type ExamDraft,
  type ExamDrafts,
  type ExamSheet,
  type ExamStatus,
  type ExamStudent,
} from './exam';
import type { MenuItem } from '../../ui/Overlays';
import { ChoiceButton } from './ChoiceButton';
import { ClassReportExport } from './ClassReportExport';
import { buildExamCard } from './exportCard';
import { ExportPanel } from './ExportPanel';
import { ReviewSessionActions } from './ReviewSessionActions';
import { PRESENT_CODES } from './review';
import { ScoreBoxLocked } from './ScorePicker';
import { useExportedStudents } from './useExported';
import { useExamSheet, useSaveExam } from './useExam';

/**
 * GV-07K · Chấm kiểm tra (S08 bản 4, theo khuôn S09; Q-58): mỗi em một tình trạng (Đã làm bài, Kiểm tra bù, Vắng), điểm tổng và nhận xét.
 * Tình trạng đặt sẵn theo điểm danh, thầy cô đổi được; điểm chỉ mở khi Đã làm bài. Ô trống là chưa chấm, khác điểm 0.
 * Tự lưu: bấm tình trạng thì lưu ngay, gõ thì lưu khi rời ô hoặc ngừng gõ; ô điểm sai chỉ giữ lại đúng ô đó (R-V2-20, R-GV-04).
 */
export function ExamGradingPage() {
  const { sessionId } = useParams();
  const query = useExamSheet(sessionId);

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
        title={forbidden ? 'Bạn không xem được buổi này' : 'Không mở được màn chấm kiểm tra'}
        actions={
          forbidden ? (
            <ButtonLink to="/gv" variant="primary">
              Về Trang chủ
            </ButtonLink>
          ) : (
            <Button variant="primary" onClick={() => void query.refetch()}>
              Thử lại
            </Button>
          )
        }
      >
        {forbidden
          ? 'Giáo viên và trợ giảng chỉ thấy buổi của lớp mình được phân công.'
          : error.message}
      </StateView>
    );
  }
  // Buổi thường chấm bằng 9 tiêu chí, không ở màn này.
  if (query.data.session.review_form !== 'DIEM') {
    return <Navigate to={`/gv/buoi/${query.data.session.session_id}/cham-nhan-xet`} replace />;
  }
  return <ExamForm key={query.data.session.session_id} sheet={query.data} />;
}

function ExamForm({ sheet }: { sheet: ExamSheet }) {
  const sessionId = sheet.session.session_id;
  const save = useSaveExam(sessionId);
  const [drafts, setDrafts] = useState<ExamDrafts>({});
  // Em đang có điểm mà đổi sang Kiểm tra bù, Vắng: hỏi lại vì điểm bị xoá.
  const [dropping, setDropping] = useState<{ student: ExamStudent; status: ExamStatus } | null>(
    null,
  );
  const exam = sheet.exam;
  const editable = isExamEditable(sheet.session.status_code, exam);
  const done = sheet.session.status_code === 'DONE';
  const changed = anyDirty(sheet, drafts);
  const payload = buildExamSave(sheet, drafts);
  const waiting = hasSave(payload);
  const auto = useAutoSave({
    enabled: editable,
    signature: waiting ? JSON.stringify(payload) : '',
    run: async () => {
      await save.mutateAsync(payload);
    },
  });
  const counts = examCounts(sheet, drafts);
  // Còn ô sai thì phần đó vẫn là chưa lưu dù các em khác đã lưu xong.
  const dirty = changed && (counts.invalid > 0 || auto.pending);
  const saveError = auto.status.state === 'error' ? auto.status.message : null;
  const unmarked = counts.unmarked > 0;
  const exported = useExportedStudents(sessionId);
  const exportedSet = new Set(exported.data ?? []);
  // Buổi không còn em nào (Chat 10:26 15/12): nói rõ vì sao thay bảng rỗng «0 / 0», khoá đánh dấu xong.
  const empty = useEmptySessionNotice(sessionId, sheet.students.length === 0);
  const exportItems = sheet.students.map((s) => ({
    studentId: s.student_id,
    name: s.full_name,
    card: buildExamCard(sheet, s),
    exported: exportedSet.has(s.student_id),
  }));
  // Chat 03:24 15/12: buổi Kiểm tra không qua S07 nên hai lối xuất nằm ở menu ⌄ cạnh «Đánh dấu đã xong» (đang chấm)
  // và ở đầu trang khi buổi đã Hoàn thành (chân trang không còn), để không mất lối xuất phiếu điểm, báo cáo lớp.
  const [exportOpen, setExportOpen] = useState<'scores' | 'report' | null>(null);
  const exportMenu: MenuItem[] = [
    ...(exam
      ? [
          {
            kind: 'action' as const,
            label: 'Xuất phiếu điểm cả lớp',
            icon: 'download' as const,
            onSelect: () => setExportOpen('scores'),
            ...(dirty
              ? { unavailable: 'Lưu xong mới xuất' }
              : exportItems.every((i) => i.card === null)
                ? { unavailable: 'Chưa có em chấm xong' }
                : {}),
          },
        ]
      : []),
    {
      kind: 'action',
      label: 'Xuất báo cáo lớp',
      icon: 'download',
      onSelect: () => setExportOpen('report'),
      ...(dirty ? { unavailable: 'Lưu xong mới xuất' } : {}),
    },
  ];

  const blocked = empty?.title ?? (exam ? gradingBlocked(counts) : null) ?? undefined;
  const graded = counts.total > 0 && counts.graded === counts.total;

  const draftOf = (s: ExamStudent): ExamDraft => drafts[s.student_id] ?? initialDraft(s);
  /** Bấm tình trạng: lưu ngay; gõ điểm, nhận xét: chờ rời ô hoặc ngừng gõ. */
  const setDraft = (s: ExamStudent, next: ExamDraft, typing: boolean) => {
    setDrafts((current) => ({ ...current, [s.student_id]: next }));
    auto.schedule(typing ? TEXT_SAVE_DELAY_MS : 0);
  };
  const pickStatus = (s: ExamStudent, status: ExamStatus) => {
    const draft = draftOf(s);
    if (draft.status === status) return;
    if (status !== 'DA_LAM' && draft.total.trim() !== '') setDropping({ student: s, status });
    else setDraft(s, withStatus(draft, status), false);
  };

  // Laptop cao đúng phần còn lại của cửa sổ, danh sách cuộn trong thẻ (khuôn S09); điện thoại cuộn trang.
  return (
    <div
      className="flex w-full flex-1 flex-col gap-3 p-4 lg:h-[calc(100dvh-var(--topbar-height)-2.5rem)] lg:flex-none lg:p-0 short:gap-2"
      onBlurCapture={() => void auto.flush()}
    >
      <UnsavedGuard
        when={dirty && (counts.invalid > 0 || !auto.onlySaving)}
        title="Rời trang khi còn phần chưa lưu?"
        description="Có điểm nhập sai hoặc chưa lưu được. Rời trang thì các thay đổi này sẽ mất."
      />
      <ConfirmDialog
        open={dropping !== null}
        onOpenChange={(open) => !open && setDropping(null)}
        title={dropping ? `Đổi sang «${labelOf(dropping.status)}»?` : ''}
        description={
          dropping &&
          `${dropping.student.full_name} đang có điểm ${draftOf(dropping.student).total.trim()}. Đổi tình trạng thì điểm này bị xoá.`
        }
        confirmLabel="Đổi và xoá điểm"
        cancelLabel="Giữ nguyên"
        tone="danger"
        onConfirm={() => {
          if (!dropping) return;
          const { student, status } = dropping;
          setDropping(null);
          setDraft(student, withStatus(draftOf(student), status), false);
        }}
      />
      <SessionHeader
        sessionId={sessionId}
        heading={`${sheet.session.session_no ? `Buổi ${sheet.session.session_no} · ` : ''}Chấm kiểm tra`}
        session={sheet.session}
        badge={
          <>
            {exam && !empty && (
              <Tag pill tone={graded ? 'success' : 'warning'} icon={graded ? 'check' : 'clock'}>
                Đã chấm {counts.graded} / {counts.total}
              </Tag>
            )}
            {done && exam && (
              <ExportPanel
                compact
                showOne={false}
                sessionId={sessionId}
                classCode={sheet.session.class_code}
                sessionDate={sheet.session.session_date}
                currentStudentId={null}
                dirty={dirty}
                items={exportItems}
              />
            )}
            <ReviewSessionActions
              sessionId={sessionId}
              unsaved={dirty}
              ticketLabel="Gửi ticket sửa điểm"
              ticketOnly
            />
          </>
        }
      />
      <SessionStepBar sessionId={sessionId} current={3} exam />

      {empty ? (
        <EmptySessionNotice notice={empty} />
      ) : exam ? (
        <section
          aria-label="Thông tin bài kiểm tra"
          className="flex flex-wrap items-center gap-x-4 gap-y-2 rounded-panel border border-brand-100 bg-brand-50 px-4 py-3 shadow-panel"
        >
          <span
            aria-hidden="true"
            className="flex size-10 shrink-0 items-center justify-center rounded-box bg-surface text-brand-700"
          >
            <Icon name="lessonContent" />
          </span>
          <div className="min-w-0 flex-1">
            <p className="text-caption text-fg-muted">
              Bài kiểm tra · thang {scoreLabel(exam.max_score)}
            </p>
            <p className="text-body-lg font-semibold">
              {exam.scope_text ?? 'Chưa nhập phạm vi kiến thức.'}
            </p>
          </div>
          <CountChips counts={counts} />
        </section>
      ) : (
        <Alert tone="warning" title="Buổi kiểm tra chưa đặt điểm tối đa.">
          Nhờ người xếp lịch đặt cấu hình buổi kiểm tra trước, rồi mới nhập điểm được.
        </Alert>
      )}
      {done && (
        <Alert tone="info" title="Buổi đã hoàn tất · muốn sửa điểm, gửi ticket.">
          Bấm «Gửi ticket sửa điểm» ở đầu trang để gửi quản lý đào tạo; chỉ quản lý đào tạo sửa điểm
          và phải ghi lý do.
        </Alert>
      )}
      {unmarked && !done && !empty && (
        <Alert tone="info" title="Chưa điểm danh đủ.">
          Điểm danh trước thì mới biết em nào làm bài, em nào vắng.{' '}
          <ButtonLink to={`/gv/buoi/${sessionId}/diem-danh`} size="sm">
            Đi điểm danh
          </ButtonLink>
        </Alert>
      )}
      {saveError && (
        <Alert tone="danger" title="Chưa lưu được điểm.">
          {saveError} Dữ liệu vừa nhập vẫn còn trên màn hình.{' '}
          <Button size="sm" onClick={() => void auto.flush()}>
            Thử lại
          </Button>
        </Alert>
      )}

      {exam && !empty && (
        <div
          role="region"
          aria-label="Danh sách chấm kiểm tra"
          tabIndex={0}
          className="focus-ring relative lg:min-h-32 lg:flex-1 lg:overflow-y-auto lg:rounded-panel lg:border lg:border-[var(--gv-cool-100)] lg:bg-surface lg:shadow-panel"
        >
          <div
            aria-hidden="true"
            className={cn(
              'sticky top-0 z-[2] hidden bg-info-subtle px-4 py-2.5 text-caption font-semibold',
              ROW,
            )}
          >
            <span>#</span>
            <span>Học sinh</span>
            <span>Tình trạng bài kiểm tra</span>
            <span className="text-center">Điểm (thang {scoreLabel(exam.max_score)})</span>
            <span className="pl-2.5">Nhận xét</span>
          </div>
          <ul className="flex flex-col gap-2 lg:gap-0" aria-label="Học sinh">
            {sheet.students.map((s, i) => (
              <StudentRow
                key={s.student_id}
                no={i + 1}
                student={s}
                exam={exam}
                draft={draftOf(s)}
                editable={editable}
                onStatus={(status) => pickStatus(s, status)}
                onType={(next) => setDraft(s, next, true)}
              />
            ))}
          </ul>
        </div>
      )}
      <GvStepFooter
        sessionId={sessionId}
        status={auto.status}
        flush={auto.flush}
        unsaved={dirty}
        showStatus={editable && auto.status.state !== 'error'}
        canComplete={sheet.session.status_code === 'DA_CHOT'}
        blocked={blocked}
        start={
          editable &&
          blocked && (
            <span className="flex items-center gap-1.5 text-caption text-on-warning-subtle lg:text-body">
              <Icon name="alert" size={16} />
              {blocked}
            </span>
          )
        }
        menu={editable ? exportMenu : undefined}
        showDraft={false}
        backAtEnd
        autoLabel
        unsavedNote={counts.invalid > 0 ? `Còn ${counts.invalid} ô chưa lưu` : undefined}
      />
      {editable && exam && (
        <ExportPanel
          sessionId={sessionId}
          classCode={sheet.session.class_code}
          sessionDate={sheet.session.session_date}
          currentStudentId={null}
          dirty={dirty}
          items={exportItems}
          allOpen={exportOpen === 'scores'}
          onAllOpenChange={(open) => setExportOpen(open ? 'scores' : null)}
        />
      )}
      {editable && (
        <ClassReportExport
          sessionId={sessionId}
          disabled={dirty}
          open={exportOpen === 'report'}
          onOpenChange={(open) => setExportOpen(open ? 'report' : null)}
        />
      )}
    </div>
  );
}

const labelOf = (status: ExamStatus): string =>
  EXAM_STATUSES.find((s) => s.code === status)?.label ?? '';

/** Số em theo tình trạng; Chưa hợp lệ, Kiểm tra bù, Vắng chỉ hiện khi có em. */
function CountChips({ counts }: { counts: ExamCounts }) {
  return (
    <ul aria-label="Số em theo tình trạng" className="flex flex-wrap gap-2">
      <li>
        <Tag pill tone="success" icon="check">
          Đã chấm {counts.graded}
        </Tag>
      </li>
      <li>
        <Tag pill tone="warning" icon="clock">
          Chưa chấm {counts.empty}
        </Tag>
      </li>
      {counts.invalid > 0 && (
        <li>
          <Tag pill tone="danger" icon="alert">
            Chưa hợp lệ {counts.invalid}
          </Tag>
        </li>
      )}
      {counts.makeup > 0 && (
        <li>
          <Tag pill tone="info" icon="clock">
            Kiểm tra bù {counts.makeup}
          </Tag>
        </li>
      )}
      {counts.absent > 0 && (
        <li>
          <Tag pill icon="minusCircle">
            Vắng {counts.absent}
          </Tag>
        </li>
      )}
    </ul>
  );
}

// Khung S08 bản 4: laptop là một bảng (#, Học sinh, Tình trạng, Điểm, Nhận xét) như S09; điện thoại mỗi em một thẻ.
const ROW =
  'lg:grid lg:grid-cols-[2rem_minmax(9rem,18rem)_11rem_9rem_minmax(8rem,1fr)] lg:items-center lg:gap-3';

/** Nhận xét trong bảng không viền; rê chuột hoặc bấm vào mới hiện khung. Ô tự cao theo chữ. */
const NOTE_CLASS =
  'min-h-control resize-none [field-sizing:content] lg:border-transparent lg:bg-transparent lg:hover:border-border-strong lg:focus-visible:border-focus lg:disabled:border-transparent lg:disabled:bg-transparent lg:disabled:text-fg';

const PICKED: Record<ExamStatus, string> = {
  DA_LAM:
    'aria-pressed:border-success-solid aria-pressed:bg-success-solid aria-pressed:text-neutral-0',
  KIEM_TRA_BU:
    'aria-pressed:border-info-solid aria-pressed:bg-info-solid aria-pressed:text-neutral-0',
  VANG: 'aria-pressed:border-neutral-600 aria-pressed:bg-neutral-600 aria-pressed:text-neutral-0',
};
const ICON_TINT: Record<ExamStatus, string> = {
  DA_LAM: 'text-success-solid',
  KIEM_TRA_BU: 'text-info-solid',
  VANG: 'text-neutral-500',
};

function StudentRow({
  no,
  student,
  exam,
  draft,
  editable,
  onStatus,
  onType,
}: {
  no: number;
  student: ExamStudent;
  exam: ExamConfig;
  draft: ExamDraft;
  editable: boolean;
  onStatus: (status: ExamStatus) => void;
  onType: (next: ExamDraft) => void;
}) {
  const marked = isMarked(student);
  const absent = marked && !PRESENT_CODES.includes(student.attendance_code ?? '');
  const open = marked && draft.status === 'DA_LAM';
  const { error } = entryOf(draft, exam);
  const errorId = `gv07k-loi-${student.student_id}`;
  return (
    <li
      className={cn(
        'flex flex-col gap-2 rounded-panel border border-border p-3',
        'lg:rounded-none lg:border-x-0 lg:border-t-0 lg:border-b-[var(--gv-cool-100)] lg:px-4 lg:py-2',
        ROW,
        error ? 'bg-danger-subtle/40' : 'bg-surface',
      )}
    >
      <span aria-hidden="true" className="hidden text-fg-muted tabular lg:block">
        {no}
      </span>
      <div className="flex flex-wrap items-center gap-2">
        <span className="text-body font-medium">{student.full_name}</span>
        {!marked && <Tag pill>Chưa điểm danh</Tag>}
        {student.attendance_code === 'DI_MUON' && (
          <Tag pill tone="warning">
            Đi muộn
          </Tag>
        )}
        {student.is_trial && (
          <Tag pill tone="brand">
            Học thử
          </Tag>
        )}
        {absent && (
          <span className="rounded-full border border-border px-2 py-0.5 text-caption">
            Vắng buổi kiểm tra
          </span>
        )}
      </div>
      {absent && draft.status === 'VANG' && (
        <p className="text-caption text-fg-muted lg:order-last lg:col-span-full">
          Em vắng buổi kiểm tra (theo điểm danh): đặt sẵn Vắng, không tính điểm.
          {editable && ' Thầy cô đổi được nếu em vẫn làm bài.'}
        </p>
      )}
      <div
        role="group"
        aria-label={`Tình trạng bài kiểm tra của ${student.full_name}`}
        className="grid grid-cols-3 gap-1.5 lg:flex"
      >
        {EXAM_STATUSES.map((option) => {
          const selected = marked && draft.status === option.code;
          return (
            <ChoiceButton
              key={option.code}
              tone="none"
              className={cn(
                'h-11 gap-1 px-0.5 lg:h-9 lg:w-9 lg:px-0',
                !selected && 'lg:border-border lg:bg-surface',
                PICKED[option.code],
              )}
              aria-label={option.label}
              title={option.label}
              selected={selected}
              disabled={!editable || !marked}
              onClick={() => onStatus(option.code)}
            >
              <Icon
                name={option.icon}
                size={16}
                className={cn('shrink-0', !selected && ICON_TINT[option.code])}
              />
              <span className="lg:hidden">{option.label}</span>
            </ChoiceButton>
          );
        })}
      </div>
      {open ? (
        <label className="flex items-center gap-2 text-caption text-fg-muted lg:justify-center">
          <span className="whitespace-nowrap lg:sr-only">
            Điểm (thang {scoreLabel(exam.max_score)})
          </span>
          <input
            className={cn(
              INPUT_CLASS,
              'h-11 max-w-24 text-center font-semibold lg:h-9 lg:max-w-16',
              error ? 'text-on-danger-subtle' : 'text-on-success-subtle',
            )}
            inputMode="decimal"
            autoComplete="off"
            aria-label={`Điểm của ${student.full_name}`}
            value={draft.total}
            disabled={!editable}
            aria-invalid={error ? true : undefined}
            aria-describedby={error ? errorId : undefined}
            onChange={(event) => onType({ ...draft, total: event.target.value })}
          />
        </label>
      ) : (
        <span className="hidden justify-center lg:flex">
          <ScoreBoxLocked
            reason={marked ? 'Chỉ nhập điểm khi Đã làm bài' : 'Điểm danh em này trước'}
          />
        </span>
      )}
      {error && (
        <p
          id={errorId}
          role="alert"
          className="flex items-center gap-1 text-caption text-danger lg:order-last lg:col-span-full"
        >
          <Icon name="alert" size={16} />
          {error}
        </p>
      )}
      <textarea
        className={cn(TEXTAREA_CLASS, NOTE_CLASS)}
        rows={1}
        placeholder={editable && marked ? 'Thêm nhận xét…' : undefined}
        aria-label={`Nhận xét của ${student.full_name}`}
        value={draft.comment}
        disabled={!editable || !marked}
        onChange={(event) => onType({ ...draft, comment: event.target.value })}
      />
    </li>
  );
}
