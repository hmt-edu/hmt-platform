// Ngăn kéo nhận xét một em ở màn Buổi dạy (khung GV2-01_ngan_keo, GV2-01_ngan_keo_thieu_o). Luật: R-GV-04, R-V2-19, R-V2-39.
// Bấm Lưu mới ghi (QĐ-Đ18); còn tiêu chí «Chưa đánh giá» thì tô viền, cuộn tới ô đầu và chưa ghi.
import { useState } from 'react';
import { errorOf } from '../../lib/db';
import { Button } from '../../ui/Button';
import { ConfirmDialog } from '../../ui/Dialogs';
import { Alert, Spinner } from '../../ui/Feedback';
import { TextAreaField } from '../../ui/Field';
import { Drawer } from '../../ui/Overlays';
import { useToast } from '../../ui/toastContext';
import { AttendanceSegment } from './AttendanceSegment';
import type { AttendanceStatus } from './attendanceLogic';
import { CriterionRow } from './CriterionRow';
import { DrawerReviewExtras } from './DrawerReviewExtras';
import {
  buildSave,
  cellOf,
  EMPTY_DRAFT,
  GROUP_LABEL,
  GROUP_ORDER,
  isEnabled,
  isPresent,
  isReviewDirty,
  isReviewEditable,
  missingCriteria,
  noteOf,
  previewAverage,
  progressOfStudent,
  setCell,
  type NoteDraft,
  type ReviewDraft,
  type ReviewSheet,
} from './review';
import { useParentHint, useSaveReview } from './useReview';

/** Điểm danh sửa được ngay trong ngăn kéo (khung GV2-01_ngan_keo): dùng CHUNG bản nháp điểm danh của màn buổi. */
export type DrawerAttendance = {
  statuses: AttendanceStatus[];
  /** Trạng thái đang hiện của em: bản nháp nếu có, không thì bản đã lưu. */
  value: string | null;
  /** Màn buổi còn điểm danh chưa lưu (em này hoặc em khác): phải lưu trước khi lưu nhận xét, vì lưu nhận xét có thể làm buổi Done. */
  changed: boolean;
  disabled: boolean;
  saving: boolean;
  onChoose: (code: string | null) => void;
  /** Lưu điểm danh (cùng nút «Lưu điểm danh» của màn buổi: ghi mọi ô điểm danh chưa lưu). */
  onSave: () => void;
};

export function ReviewDrawer({
  sheet,
  studentId,
  onSelect,
  onClose,
  classId = null,
  attendance = null,
}: {
  sheet: ReviewSheet;
  studentId: string;
  onSelect: (studentId: string) => void;
  onClose: () => void;
  /** Mã lớp của buổi: có thì hiện radar «So với trung bình n buổi trước» và «BTVN buổi trước» (khung GV2-01_ngan_keo). */
  classId?: string | null;
  /** Có thì hiện dải điểm danh sửa được; không có thì chỉ hiện chữ trạng thái đã lưu. */
  attendance?: DrawerAttendance | null;
}) {
  const toast = useToast();
  const sessionId = sheet.session.session_id;
  const save = useSaveReview(sessionId);
  const [draft, setDraft] = useState<ReviewDraft>(EMPTY_DRAFT);
  const [checked, setChecked] = useState(false);
  const [showHint, setShowHint] = useState(false);
  const [saveError, setSaveError] = useState<string | null>(null);
  // Việc đang chờ người dùng đồng ý bỏ thay đổi chưa lưu.
  const [leaving, setLeaving] = useState<(() => void) | null>(null);
  const dirty = isReviewDirty(sheet, draft);
  const hint = useParentHint(sessionId, studentId, showHint && !dirty);
  const hintPhrases = hint.data?.phrases ?? [];

  const index = sheet.students.findIndex((s) => s.student_id === studentId);
  const student = sheet.students[index];
  if (!student) return null;
  const previous = sheet.students[index - 1];
  const next = sheet.students[index + 1];
  const editable = isReviewEditable(sheet.session.status_code, sheet.session.review_form);
  const present = isPresent(student);
  const note = noteOf(draft, student);
  const missing = present ? missingCriteria(draft, student, sheet.criteria) : [];
  const progress = progressOfStudent(draft, student, sheet.criteria);
  const average = previewAverage(draft, student, sheet.criteria);

  function reset() {
    setDraft(EMPTY_DRAFT);
    setChecked(false);
    setShowHint(false);
    setSaveError(null);
  }

  function leave(action: () => void) {
    if (dirty) setLeaving(() => action);
    else {
      reset();
      action();
    }
  }

  function submit(then?: () => void) {
    if (attendance?.changed) {
      setSaveError('Bấm Lưu điểm danh trước khi lưu nhận xét.');
      return;
    }
    setSaveError(null);
    const first = missing[0];
    if (first) {
      setChecked(true);
      document.getElementById(`tieu-chi-${first.criterion_id}`)?.scrollIntoView({
        block: 'center',
      });
      return;
    }
    save.mutate(buildSave(sheet, draft), {
      onSuccess: () => {
        reset();
        toast({ tone: 'success', title: 'Đã lưu nhận xét' });
        then?.();
      },
      onError: (error) => setSaveError(errorOf(error).message),
    });
  }

  function setNote(patch: Partial<NoteDraft>) {
    setDraft({ ...draft, notes: { ...draft.notes, [studentId]: { ...note, ...patch } } });
  }

  return (
    <>
      <Drawer
        open
        onOpenChange={(open) => !open && leave(onClose)}
        side="right"
        wide
        title={`[${index + 1}/${sheet.students.length}] ${student.full_name}`}
        footer={
          <>
            <Button onClick={() => leave(onClose)}>Đóng</Button>
            {editable && present && (
              <>
                <Button disabled={!dirty || save.isPending} onClick={() => submit()}>
                  Lưu
                </Button>
                <Button
                  variant="primary"
                  loading={save.isPending}
                  disabled={!next && !dirty}
                  onClick={() => submit(() => (next ? onSelect(next.student_id) : onClose()))}
                >
                  {next ? 'Lưu & sang em tiếp' : 'Lưu & đóng'}
                </Button>
              </>
            )}
          </>
        }
      >
        <div className="flex flex-col gap-3 p-4">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <Button
              disabled={!previous}
              onClick={() => previous && leave(() => onSelect(previous.student_id))}
            >
              ‹ Em trước
            </Button>
            <p className="text-caption text-fg-muted">
              {student.attendance_name ?? 'Chưa điểm danh'}
              {present && ` · Đã chấm ${progress.done}/${progress.total}`}
              {present &&
                average !== null &&
                ` · Điểm TB nhận xét ${average.toLocaleString('vi-VN', { maximumFractionDigits: 1 })}`}
            </p>
            <Button disabled={!next} onClick={() => next && leave(() => onSelect(next.student_id))}>
              Em sau ›
            </Button>
          </div>

          {attendance && (
            <div className="flex flex-wrap items-center gap-3">
              <span className="text-body font-semibold">Điểm danh</span>
              <AttendanceSegment
                studentName={student.full_name}
                statuses={attendance.statuses}
                value={attendance.value}
                disabled={attendance.disabled}
                onChange={attendance.onChoose}
              />
              {attendance.changed && (
                <Button
                  size="sm"
                  variant="primary"
                  disabled={attendance.saving}
                  onClick={attendance.onSave}
                >
                  Lưu điểm danh
                </Button>
              )}
            </div>
          )}

          {saveError && <Alert tone="danger">{saveError}</Alert>}
          {checked && missing.length > 0 && (
            <Alert tone="danger">
              Còn {missing.length} tiêu chí chưa chọn mức. Chọn mức rồi bấm Lưu lại.
            </Alert>
          )}
          {!present ? (
            <Alert tone="info">
              {student.attendance_code === null
                ? attendance
                  ? 'Em chưa được điểm danh nên chưa chấm được. Chọn điểm danh ở trên rồi bấm Lưu điểm danh.'
                  : 'Em chưa được điểm danh nên chưa chấm được. Lưu điểm danh ở bảng trước.'
                : 'Em vắng: không chấm nhận xét.'}
            </Alert>
          ) : (
            <>
              <p className="text-caption text-fg-muted">
                Ô chưa chọn = Chưa đánh giá (khác điểm 0)
              </p>
              {GROUP_ORDER.map((group) => {
                const items = sheet.criteria.filter((c) => c.group_code === group);
                if (items.length === 0) return null;
                return (
                  <fieldset key={group} className="flex flex-col divide-y divide-border">
                    <legend className="mb-1 text-body font-semibold">
                      {GROUP_LABEL[group] ?? group}
                    </legend>
                    {items.map((criterion) => {
                      const invalid =
                        checked && missing.some((m) => m.criterion_id === criterion.criterion_id);
                      return (
                        <div
                          key={criterion.criterion_id}
                          id={`tieu-chi-${criterion.criterion_id}`}
                          className={invalid ? 'rounded-lg ring-2 ring-danger' : undefined}
                        >
                          <CriterionRow
                            criterion={criterion}
                            enabled={isEnabled(draft, criterion)}
                            cell={cellOf(draft, student, criterion.criterion_id)}
                            editable={editable}
                            onChange={(cell) =>
                              setDraft(setCell(draft, studentId, criterion.criterion_id, cell))
                            }
                            studentName={student.full_name}
                          />
                        </div>
                      );
                    })}
                  </fieldset>
                );
              })}
              {classId && (
                <DrawerReviewExtras
                  classId={classId}
                  sessionId={sessionId}
                  sessionDate={sheet.session.session_date}
                  draft={draft}
                  student={student}
                  criteria={sheet.criteria}
                />
              )}
              <TextAreaField
                label="Lời nhắn cho phụ huynh"
                help="Không bắt buộc. Có trên phiếu xuất. Có thể điền gợi ý theo điểm đã lưu, thầy cô sửa trước khi lưu."
                value={note.comment}
                disabled={!editable}
                onChange={(event) => setNote({ comment: event.target.value })}
              />
              <div>
                <Button size="sm" variant="text" onClick={() => setShowHint((v) => !v)}>
                  {showHint ? 'Ẩn gợi ý lời nhắn' : 'Xem gợi ý lời nhắn theo điểm'}
                </Button>
                {showHint &&
                  (dirty ? (
                    <p className="text-caption text-fg-muted">
                      Lưu trước để xem gợi ý theo điểm đã lưu.
                    </p>
                  ) : hint.isPending ? (
                    <Spinner />
                  ) : hint.data && hint.data.phrases.length > 0 ? (
                    <ul className="list-disc pl-5 text-body">
                      {hint.data.phrases.map((phrase) => (
                        <li key={phrase}>{phrase}</li>
                      ))}
                    </ul>
                  ) : (
                    <p className="text-caption text-fg-muted">Chưa có điểm để gợi ý lời nhắn.</p>
                  ))}
                {showHint && !dirty && editable && hintPhrases.length > 0 && (
                  <Button
                    size="sm"
                    variant="secondary"
                    onClick={() => setNote({ comment: hintPhrases.join(' ') })}
                  >
                    Điền gợi ý vào lời nhắn
                  </Button>
                )}
              </div>
              <TextAreaField
                label="Định hướng cải thiện"
                help="Không bắt buộc. Có trên phiếu xuất."
                value={note.improvement}
                disabled={!editable}
                onChange={(event) => setNote({ improvement: event.target.value })}
              />
            </>
          )}
        </div>
      </Drawer>
      <ConfirmDialog
        open={leaving !== null}
        onOpenChange={(open) => !open && setLeaving(null)}
        title="Bỏ thay đổi chưa lưu?"
        description="Điểm và lời nhắn bạn vừa sửa cho em này chưa được lưu."
        confirmLabel="Bỏ thay đổi"
        cancelLabel="Ở lại để lưu"
        onConfirm={() => {
          const action = leaving;
          setLeaving(null);
          reset();
          action?.();
        }}
      />
    </>
  );
}
