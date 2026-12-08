import { useState, type ReactNode } from 'react';
import { Navigate, useParams } from 'react-router';
import { Button, ButtonLink } from '../../ui/Button';
import { StickyActionBar } from '../../ui/StickyActionBar';
import { UnsavedGuard } from '../../ui/Dialogs';
import { TextAreaField } from '../../ui/Field';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { Tag, type TagTone } from '../../ui/Data';
import { ProgressBar } from '../../ui/Lms';
import { useToast } from '../../ui/toastContext';
import { useCrumbTail } from '../../layout/CrumbTail';
import { errorOf, FORBIDDEN_CODE } from '../../lib/db';
import { formatDate } from '../../lib/format';
import {
  buildSave,
  cellOf,
  classProgress,
  countCellStates,
  EMPTY_DRAFT,
  GROUP_LABEL,
  GROUP_ORDER,
  isEnabled,
  isPresent,
  isReviewDirty,
  isReviewEditable,
  noteOf,
  previewAverage,
  progressOfStudent,
  savedCell,
  setCell,
  type ReviewCriterion,
  type ReviewDraft,
  type ReviewSheet,
  type ReviewStudent,
} from './review';
import { buildReviewCard } from './exportCard';
import { ExportPanel } from './ExportPanel';
import { ReviewColumn } from './ReviewColumn';
import { CriterionRow } from './CriterionRow';
import { ChoiceButton } from './ChoiceButton';
import { saveHint } from './reviewLayout';
import { sessionCrumb } from './scheduleLogic';
import { useExportedStudents } from './useExported';
import { useOpenReview, useParentHint, useReviewSheet, useSaveReview } from './useReview';

/**
 * GV-07 · Chấm nhận xét: bố cục «Theo từng em» và «Chấm theo cột» (ReviewColumn). Mỗi ô có 4 trạng thái: Đã đánh giá (1–5), Không áp dụng (cả buổi, công tắc tiêu chí),
 * Chưa đủ căn cứ (từng em), Chưa đánh giá (mặc định, khác điểm 0). Em vắng không chấm. Không tự lưu: bấm Lưu (R-V2-19, R-GV-02, R-GV-04).
 * Bố cục B-30-70 (anh Cao 01/12 chê dài, khó thao tác): mỗi tiêu chí một dòng, thanh em dính đầu, thanh Lưu dính đáy nói lý do khi khoá,
 * «Tiêu chí của buổi» thu gọn ở đầu trang, ghi chú và xuất phiếu cột phải trên laptop. Chỉ đổi bố cục và nhãn, không đổi luật.
 * Buổi Kiểm tra chấm bằng điểm ở GV-07K. Chưa làm: chống ghi đè nhận xét (sau 17/11).
 */
export function ReviewGradingPage() {
  const { sessionId } = useParams();
  // Đường dẫn trên thanh trên ghi tên buổi thật thay «Buổi dạy» (G3). Chỉ ở cổng GV: bản xem CRM dùng ReviewScreen riêng.
  const sheet = useReviewSheet(sessionId).data;
  useCrumbTail(sheet ? sessionCrumb(sheet.session) : null);
  return <ReviewScreen sessionId={sessionId} />;
}

/** `readOnly`: bản xem của cổng CRM (mở từ nút «Nhận xét buổi» ở BUOI-02): không sửa, không nút đi tiếp trong cổng giáo viên; vẫn xuất được phiếu. */
export function ReviewScreen({
  sessionId,
  readOnly = false,
}: {
  sessionId: string | undefined;
  readOnly?: boolean;
}) {
  const query = useReviewSheet(sessionId);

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
        title={forbidden ? 'Bạn không xem được buổi này' : 'Không mở được màn chấm nhận xét'}
        actions={
          forbidden ? (
            <ButtonLink to={readOnly ? '/crm/buoi-hoc' : '/gv'} variant="primary">
              {readOnly ? 'Về danh sách buổi học' : 'Về trang Hôm nay'}
            </ButtonLink>
          ) : (
            <Button variant="primary" onClick={() => void query.refetch()}>
              Thử lại
            </Button>
          )
        }
      >
        {forbidden && !readOnly
          ? 'Giáo viên và trợ giảng chỉ thấy buổi của lớp mình được phân công.'
          : error.message}
      </StateView>
    );
  }
  // Buổi Kiểm tra chấm bằng điểm ở màn GV-07K.
  if (query.data.session.review_form === 'DIEM') {
    if (readOnly) {
      return (
        <StateView kind="empty" title="Buổi kiểm tra chấm bằng điểm">
          Chưa có màn xem điểm kiểm tra ở cổng CRM.
        </StateView>
      );
    }
    return <Navigate to={`/gv/buoi/${query.data.session.session_id}/cham-kiem-tra`} replace />;
  }
  return <ReviewForm key={query.data.session.session_id} sheet={query.data} readOnly={readOnly} />;
}

function ReviewForm({ sheet, readOnly }: { sheet: ReviewSheet; readOnly: boolean }) {
  const toast = useToast();
  const sessionId = sheet.session.session_id;
  const save = useSaveReview(sessionId);
  const open = useOpenReview(sessionId);
  const [draft, setDraft] = useState<ReviewDraft>(EMPTY_DRAFT);
  const [selected, setSelected] = useState(0);
  const [mode, setMode] = useState<'student' | 'column'>('student');
  const [column, setColumn] = useState<string | null>(null);
  const [showCriteria, setShowCriteria] = useState(false);
  const activeCriteria = sheet.criteria.filter((c) => isEnabled(draft, c));
  // Tiêu chí đang chọn bị tắt (hoặc chưa chọn) thì về tiêu chí đang áp dụng đầu tiên.
  const columnIndex = Math.max(
    0,
    activeCriteria.findIndex((c) => c.criterion_id === column),
  );
  const nextCriterion = activeCriteria[columnIndex + 1];
  const [showHint, setShowHint] = useState(false);
  const [saveError, setSaveError] = useState<string | null>(null);
  const editable =
    !readOnly && isReviewEditable(sheet.session.status_code, sheet.session.review_form);
  const dirty = isReviewDirty(sheet, draft);
  const progress = classProgress(draft, sheet.students, sheet.criteria);
  const index = Math.min(selected, sheet.students.length - 1);
  const student = sheet.students[index];
  const isLast = index >= sheet.students.length - 1;
  const hint = useParentHint(sessionId, student?.student_id ?? null, showHint && !dirty);
  const exported = useExportedStudents(sessionId);
  const exportedSet = new Set(exported.data ?? []);
  const goPrev = () => setSelected((current) => Math.max(current - 1, 0));
  const goNext = () => setSelected((current) => Math.min(current + 1, sheet.students.length - 1));

  function submit(then?: () => void) {
    setSaveError(null);
    save.mutate(buildSave(sheet, draft), {
      onSuccess: () => {
        setDraft(EMPTY_DRAFT);
        toast({ tone: 'success', title: 'Đã lưu nhận xét' });
        then?.();
      },
      onError: (error) => setSaveError(errorOf(error).message),
    });
  }

  const activeCount = activeCriteria.length;
  // Lưu & sang em tiếp là nút chính khi còn em sau; em cuối chỉ Lưu (D-30-70 mục 1.3).
  const saveNextShown = mode === 'student' && editable && dirty && !isLast;

  return (
    <div className="mx-auto flex w-full max-w-6xl flex-col gap-3 p-4">
      <UnsavedGuard when={dirty} />
      <header className="flex flex-wrap items-end justify-between gap-x-6 gap-y-3">
        <div className="flex min-w-0 flex-col gap-1">
          <div className="flex flex-wrap items-center gap-2">
            <h1 className="text-h1">
              {sheet.session.session_no ? `Buổi ${sheet.session.session_no} · ` : ''}
              {readOnly ? 'Nhận xét buổi' : 'Chấm nhận xét'}
            </h1>
            {STATUS_LABEL[sheet.session.status_code] && (
              <Tag tone={STATUS_LABEL[sheet.session.status_code]?.tone}>
                {STATUS_LABEL[sheet.session.status_code]?.text}
              </Tag>
            )}
          </div>
          <p className="text-body text-fg-muted">
            {sheet.session.class_code}
            {sheet.session.subject_name ? ` · ${sheet.session.subject_name}` : ''} ·{' '}
            {formatDate(sheet.session.session_date)} · {sheet.session.start_time.slice(0, 5)}–
            {sheet.session.end_time.slice(0, 5)}
          </p>
        </div>
        {sheet.criteria.length > 0 && (
          <section aria-labelledby="gv07-progress" className="flex w-full flex-col gap-1.5 sm:w-72">
            <h2 id="gv07-progress" className="sr-only">
              Tiến độ nhận xét
            </h2>
            <p className="text-body">
              <span className="font-semibold">
                Đã chấm đủ {progress.done}/{progress.total}
              </span>{' '}
              em có mặt
            </p>
            <ProgressBar
              className="h-2"
              value={progress.total > 0 ? (progress.done / progress.total) * 100 : 0} // allow-number: phần trăm
              label={`Đã chấm đủ ${progress.done}/${progress.total} em có mặt`}
            />
          </section>
        )}
      </header>

      {!editable && (
        <Alert tone="info">
          {readOnly
            ? 'Chỉ xem. Giáo viên là người chấm và sửa nhận xét.'
            : 'Buổi này đã Hoàn thành hoặc chưa chốt lịch nên chỉ xem. Cần sửa thì tạo ticket cho vận hành.'}
        </Alert>
      )}
      {saveError && (
        <Alert tone="danger">
          {saveError}{' '}
          <Button size="sm" onClick={() => submit()}>
            Thử lại
          </Button>
        </Alert>
      )}

      {sheet.criteria.length === 0 ? (
        <StateView kind="empty" title="Chưa mở nhận xét của buổi">
          {readOnly
            ? 'Giáo viên chưa mở nhận xét của buổi này.'
            : 'Mở nhận xét để dùng 9 tiêu chí của môn này (3 tiêu chí thái độ chung mọi môn, 3 tiêu chí tiếp thu, 3 tiêu chí vận dụng).'}
          {editable && (
            <span className="mt-2 block">
              <Button variant="primary" loading={open.isPending} onClick={() => open.mutate()}>
                Mở nhận xét của buổi
              </Button>
            </span>
          )}
        </StateView>
      ) : (
        <>
          <div className="flex flex-wrap items-center justify-between gap-2">
            {!readOnly ? (
              <div
                role="group"
                aria-label="Cách chấm"
                className="inline-flex rounded-control border border-border-strong p-0.5"
              >
                <ChoiceButton selected={mode === 'student'} onClick={() => setMode('student')}>
                  Theo từng em
                </ChoiceButton>
                <ChoiceButton selected={mode === 'column'} onClick={() => setMode('column')}>
                  Chấm theo cột
                </ChoiceButton>
              </div>
            ) : (
              <span />
            )}
            <Button
              size="sm"
              aria-expanded={showCriteria}
              aria-controls="gv07-criteria-panel"
              onClick={() => setShowCriteria((v) => !v)}
            >
              Tiêu chí của buổi · Đang áp dụng {activeCount}/{sheet.criteria.length}{' '}
              {showCriteria ? '▴' : '▾'}
            </Button>
          </div>

          {showCriteria && (
            <CriteriaSwitches
              criteria={sheet.criteria}
              draft={draft}
              setDraft={setDraft}
              editable={editable}
            />
          )}

          {mode === 'column' && activeCriteria[columnIndex] && (
            <ReviewColumn
              students={sheet.students}
              criteria={activeCriteria}
              criterion={activeCriteria[columnIndex]}
              draft={draft}
              setDraft={setDraft}
              editable={editable && !save.isPending}
              onSelectCriterion={setColumn}
              onOpenStudent={(i) => {
                setSelected(i);
                setMode('student');
              }}
            />
          )}

          {mode === 'student' && (
            <>
              <section
                aria-labelledby="gv07-students"
                className="sticky top-topbar z-[4] -mx-4 flex items-center gap-2 border-b border-border bg-canvas px-4 py-2"
              >
                <h2
                  id="gv07-students"
                  className="shrink-0 text-caption font-semibold text-fg-muted"
                >
                  Học sinh · {sheet.students.length}
                </h2>
                <ul className="flex min-w-0 gap-1.5 overflow-x-auto lg:flex-wrap">
                  {sheet.students.map((s, i) => (
                    <li key={s.student_id} className="shrink-0">
                      <ChoiceButton
                        tone="strong"
                        className="h-9"
                        selected={i === index}
                        onClick={() => setSelected(i)}
                      >
                        <span>{s.full_name}</span>
                        <span className="shrink-0">
                          · {studentTag(draft, s, sheet.criteria)}
                          {exportedSet.has(s.student_id) ? ' · Đã xuất' : ''}
                        </span>
                      </ChoiceButton>
                    </li>
                  ))}
                </ul>
              </section>

              {student && (
                <StudentCard
                  key={student.student_id}
                  sheet={sheet}
                  student={student}
                  index={index}
                  draft={draft}
                  setDraft={setDraft}
                  editable={editable}
                  onNext={goNext}
                  onPrev={goPrev}
                  showHint={showHint}
                  toggleHint={() => setShowHint((v) => !v)}
                  readOnly={readOnly}
                  hintQuery={hint}
                  dirty={dirty}
                  exportPanel={
                    <ExportPanel
                      sessionId={sessionId}
                      classCode={sheet.session.class_code}
                      sessionDate={sheet.session.session_date}
                      currentStudentId={student.student_id}
                      dirty={dirty}
                      items={sheet.students.map((s) => ({
                        studentId: s.student_id,
                        name: s.full_name,
                        card: buildReviewCard(sheet, s),
                        exported: exportedSet.has(s.student_id),
                      }))}
                    />
                  }
                />
              )}
            </>
          )}

          {!readOnly && (
            <StickyActionBar>
              {mode === 'student' && (
                <div className="mr-auto flex gap-1.5">
                  <Button size="sm" onClick={goPrev} disabled={index === 0}>
                    ‹ Em trước
                  </Button>
                  <Button size="sm" onClick={goNext} disabled={isLast}>
                    Em sau ›
                  </Button>
                </div>
              )}
              <span className="text-caption text-fg-muted">{saveHint({ editable, dirty })}</span>
              {!dirty && (
                <ButtonLink
                  to={`/gv/buoi/${sessionId}`}
                  variant={
                    progress.total > 0 && progress.done === progress.total ? 'primary' : 'secondary'
                  }
                >
                  ‹ Về buổi dạy
                </ButtonLink>
              )}
              <Button
                variant={
                  !dirty || saveNextShown || (mode === 'column' && nextCriterion)
                    ? 'secondary'
                    : 'primary'
                }
                loading={save.isPending}
                disabled={!editable || !dirty}
                onClick={() => submit()}
              >
                Lưu
              </Button>
              {saveNextShown && (
                <Button variant="primary" loading={save.isPending} onClick={() => submit(goNext)}>
                  Lưu & sang em tiếp
                </Button>
              )}
              {mode === 'column' && editable && nextCriterion && (
                <Button
                  variant="primary"
                  loading={save.isPending}
                  onClick={() => {
                    const move = () => setColumn(nextCriterion.criterion_id);
                    if (dirty) submit(move);
                    else move();
                  }}
                >
                  Lưu và tiêu chí kế: {nextCriterion.name}
                </Button>
              )}
            </StickyActionBar>
          )}
        </>
      )}
    </div>
  );
}

function studentTag(
  draft: ReviewDraft,
  student: ReviewStudent,
  criteria: ReviewCriterion[],
): string {
  if (student.attendance_code === null) return 'Chưa điểm danh';
  if (!isPresent(student)) return 'Vắng: không có điểm';
  const p = progressOfStudent(draft, student, criteria);
  return p.total > 0 && p.done === p.total ? '✓ Đủ' : `${p.done}/${p.total}`;
}

function StudentCard({
  sheet,
  student,
  index,
  draft,
  setDraft,
  editable,
  onNext,
  onPrev,
  showHint,
  toggleHint,
  hintQuery,
  dirty,
  readOnly,
  exportPanel,
}: {
  sheet: ReviewSheet;
  student: ReviewStudent;
  index: number;
  draft: ReviewDraft;
  setDraft: (next: ReviewDraft) => void;
  editable: boolean;
  onNext: () => void;
  onPrev: () => void;
  showHint: boolean;
  toggleHint: () => void;
  hintQuery: ReturnType<typeof useParentHint>;
  dirty: boolean;
  readOnly: boolean;
  /** Xuất nhận xét em này / cả lớp: cột phải trên laptop, dưới ghi chú trên điện thoại. */
  exportPanel: ReactNode;
}) {
  const present = isPresent(student);
  const avg = previewAverage(draft, student, sheet.criteria);
  const note = noteOf(draft, student);
  const progress = progressOfStudent(draft, student, sheet.criteria);

  return (
    <section aria-label={`Thẻ chấm ${student.full_name}`} className="flex flex-col gap-3">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <div>
          <p className="text-h4">
            Em {index + 1}/{sheet.students.length} · {student.full_name}
          </p>
          <p className="text-caption text-fg-muted">
            {student.attendance_name ?? 'Chưa điểm danh'}
            {present && ` · Đã chấm ${progress.done}/${progress.total}`}
            {present &&
              avg !== null &&
              ` · Điểm trung bình ${avg.toLocaleString('vi-VN', { maximumFractionDigits: 1 })}`}
          </p>
        </div>
        {/* Bản xem CRM không có thanh dưới: chuyển em ngay trên thẻ. */}
        {readOnly && (
          <div className="flex gap-1.5">
            <Button size="sm" onClick={onPrev} disabled={index === 0}>
              ‹ Em trước
            </Button>
            <Button size="sm" onClick={onNext} disabled={index >= sheet.students.length - 1}>
              Em sau ›
            </Button>
          </div>
        )}
      </div>

      {!present ? (
        <>
          <Alert tone="info">
            {student.attendance_code === null
              ? readOnly
                ? 'Em chưa được điểm danh.'
                : 'Em chưa được điểm danh. Điểm danh em này trước khi chấm. Chưa biết em có mặt hay vắng nên chưa chấm được.'
              : student.attendance_code === 'VANG_CO_PHEP'
                ? 'Em vắng có phép: không chấm. Không nhập điểm, không cần nhận xét.'
                : 'Em vắng: không chấm nhận xét.'}
          </Alert>
          {student.attendance_code === null && !readOnly ? (
            <div>
              <ButtonLink to={`/gv/buoi/${sheet.session.session_id}/diem-danh`} variant="primary">
                Điểm danh em này
              </ButtonLink>
            </div>
          ) : student.attendance_code === null ? null : (
            <ul className="flex flex-col gap-1.5">
              {sheet.criteria.map((criterion) => {
                const saved = savedCell(student, criterion.criterion_id);
                const kept = saved.state === 'DA_DANH_GIA' && saved.score !== null;
                return (
                  <li
                    key={criterion.criterion_id}
                    className="flex items-center justify-between gap-2 rounded-lg border border-dashed border-border p-2 text-body"
                  >
                    <span>{criterion.name}</span>
                    <span className="text-caption text-fg-muted">
                      {kept ? `Giữ, không tính · Mức ${saved.score}` : 'Không chấm'}
                    </span>
                  </li>
                );
              })}
            </ul>
          )}
        </>
      ) : (
        <div className="grid gap-4 lg:grid-cols-[minmax(0,7fr)_minmax(0,4fr)]">
          <div className="flex min-w-0 flex-col gap-3">
            <CellCounts counts={countCellStates(draft, student, sheet.criteria)} />
            <p className="text-caption text-fg-muted">Ô chưa chọn = Chưa đánh giá (khác điểm 0)</p>
            {GROUP_ORDER.map((group) => {
              const items = sheet.criteria.filter((c) => c.group_code === group);
              if (items.length === 0) return null;
              return (
                <fieldset
                  key={group}
                  className="rounded-lg border border-border bg-surface px-3 pt-2 pb-1"
                >
                  <legend className="float-left mb-1 w-full border-b border-border pb-1.5 text-body font-semibold uppercase">
                    {GROUP_LABEL[group] ?? group}
                  </legend>
                  <div className="clear-both divide-y divide-border">
                    {items.map((criterion) => (
                      <CriterionRow
                        key={criterion.criterion_id}
                        criterion={criterion}
                        enabled={isEnabled(draft, criterion)}
                        cell={cellOf(draft, student, criterion.criterion_id)}
                        editable={editable}
                        onChange={(cell) =>
                          setDraft(setCell(draft, student.student_id, criterion.criterion_id, cell))
                        }
                        studentName={student.full_name}
                      />
                    ))}
                  </div>
                </fieldset>
              );
            })}
          </div>
          <div className="flex min-w-0 flex-col gap-3 self-start rounded-lg border border-border bg-surface p-3">
            <TextAreaField
              label="Lời nhắn cho phụ huynh"
              help="Không bắt buộc. Có trên phiếu xuất."
              value={note.comment}
              disabled={!editable}
              onChange={(event) =>
                setDraft({
                  ...draft,
                  notes: {
                    ...draft.notes,
                    [student.student_id]: { ...note, comment: event.target.value },
                  },
                })
              }
            />
            <TextAreaField
              label="Định hướng cải thiện"
              help="Không bắt buộc. Có trên phiếu xuất."
              value={note.improvement}
              disabled={!editable}
              onChange={(event) =>
                setDraft({
                  ...draft,
                  notes: {
                    ...draft.notes,
                    [student.student_id]: { ...note, improvement: event.target.value },
                  },
                })
              }
            />
            <div className="flex flex-col gap-2">
              <div>
                <Button size="sm" onClick={toggleHint}>
                  {showHint ? 'Ẩn lời nhắn phụ huynh' : 'Xem trước lời nhắn phụ huynh'}
                </Button>
              </div>
              {showHint &&
                (dirty ? (
                  <p className="text-caption text-fg-muted">
                    Lưu trước để xem gợi ý theo điểm đã lưu.
                  </p>
                ) : hintQuery.isPending ? (
                  <Spinner />
                ) : hintQuery.data && hintQuery.data.phrases.length > 0 ? (
                  <ul className="list-disc pl-5 text-body">
                    {hintQuery.data.phrases.map((phrase) => (
                      <li key={phrase}>{phrase}</li>
                    ))}
                  </ul>
                ) : (
                  <p className="text-caption text-fg-muted">Chưa có điểm để gợi ý lời nhắn.</p>
                ))}
            </div>
            {exportPanel}
          </div>
        </div>
      )}
      {!present && exportPanel}
    </section>
  );
}

function CriteriaSwitches({
  criteria,
  draft,
  setDraft,
  editable,
}: {
  criteria: ReviewCriterion[];
  draft: ReviewDraft;
  setDraft: (next: ReviewDraft) => void;
  editable: boolean;
}) {
  const active = criteria.filter((c) => isEnabled(draft, c)).length;
  return (
    <section
      id="gv07-criteria-panel"
      aria-labelledby="gv07-criteria"
      className="flex flex-col gap-2 rounded-lg border border-border bg-surface p-3"
    >
      <h2 id="gv07-criteria" className="text-h4">
        Tiêu chí của buổi
      </h2>
      <p className="text-caption text-fg-muted">
        Tắt tiêu chí nào thì cả lớp ghi Không áp dụng cho tiêu chí đó. Chỉ tắt khi buổi không có
        hoạt động cho tiêu chí; em làm không được thì chấm điểm thấp, không tắt. Phải còn ít nhất
        một tiêu chí.
      </p>
      <ul className="flex flex-col gap-1.5">
        {criteria.map((criterion) => {
          const on = isEnabled(draft, criterion);
          return (
            <li key={criterion.criterion_id} className="flex items-center justify-between gap-2">
              <span className="text-body">
                {criterion.name}{' '}
                <span className="text-caption text-fg-muted">
                  · {GROUP_LABEL[criterion.group_code] ?? criterion.group_code}
                </span>
              </span>
              <Button
                size="sm"
                variant={on ? 'secondary' : 'primary'}
                aria-pressed={!on}
                aria-label={`${on ? 'Đang áp dụng' : 'Không áp dụng cả buổi'}: ${on ? 'Tắt' : 'Bật'} tiêu chí ${criterion.name}`}
                disabled={!editable || (on && active <= 1)}
                onClick={() =>
                  setDraft({
                    ...draft,
                    enabled: { ...draft.enabled, [criterion.criterion_id]: !on },
                  })
                }
              >
                {on ? 'Đang áp dụng' : 'Không áp dụng cả buổi'}
              </Button>
            </li>
          );
        })}
      </ul>
    </section>
  );
}

/** Nhãn trạng thái buổi cạnh tiêu đề (như đầu trang Buổi dạy, canvas GV2-01: «Đã chốt»). */
const STATUS_LABEL: Record<string, { text: string; tone: TagTone }> = {
  NHAP: { text: 'Nháp', tone: 'neutral' },
  DA_CHOT: { text: 'Chốt lịch', tone: 'info' },
  DONE: { text: 'Hoàn thành', tone: 'success' },
  HUY: { text: 'Huỷ', tone: 'neutral' },
};

/** Bốn ô số của em đang chấm (anh duyệt 11:36): ô đã đánh giá màu cam nhạt, ô còn lại xám. */
function CellCounts({ counts }: { counts: ReturnType<typeof countCellStates> }) {
  const items = [
    { label: 'Đã đánh giá', value: counts.DA_DANH_GIA, strong: true },
    { label: 'Chưa đánh giá', value: counts.CHUA_DANH_GIA, strong: false },
    { label: 'Chưa đủ căn cứ', value: counts.CHUA_DU_CAN_CU, strong: false },
    { label: 'Không áp dụng', value: counts.KHONG_AP_DUNG, strong: false },
  ];
  return (
    <dl className="grid grid-cols-2 gap-2 sm:grid-cols-4">
      {items.map((item) => (
        <div
          key={item.label}
          className={
            item.strong
              ? 'rounded-lg border border-border-selected bg-selected px-3 py-1.5 text-on-selected'
              : 'rounded-lg border border-border bg-surface px-3 py-1.5 text-fg-muted'
          }
        >
          <dt className="text-caption">{item.label}</dt>
          <dd className="text-h4">{item.value}</dd>
        </div>
      ))}
    </dl>
  );
}
