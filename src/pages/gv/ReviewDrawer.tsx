// Ngăn kéo nhận xét một em ở màn Buổi dạy (khung GV2-01_ngan_keo, GV2-01_ngan_keo_thieu_o). Luật: R-GV-04, R-V2-19, R-V2-39.
// Tự lưu (Chat 08/12 23:51): bấm mức thì lưu ngay, ô chữ lưu khi rời ô hoặc ngừng gõ; bỏ «Lưu», «Lưu & sang em tiếp». Bắt buộc mức 1–5
// cho mọi tiêu chí (mig 819): còn tiêu chí chưa chọn thì ghi rõ số tiêu chí còn thiếu.
import { useEffect, useState } from 'react';
import { Button } from '../../ui/Button';
import { ConfirmDialog } from '../../ui/Dialogs';
import { Alert, Spinner } from '../../ui/Feedback';
import { TextAreaField } from '../../ui/Field';
import { Drawer } from '../../ui/Overlays';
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
import { AutoSaveStatusView } from './AutoSaveStatusView';
import { TEXT_SAVE_DELAY_MS, useAutoSave } from './useAutoSave';

/** Điểm danh sửa được ngay trong ngăn kéo (khung GV2-01_ngan_keo): dùng CHUNG bản nháp điểm danh của màn buổi. */
export type DrawerAttendance = {
  statuses: AttendanceStatus[];
  /** Trạng thái đang hiện của em: bản nháp nếu có, không thì bản đã lưu. */
  value: string | null;
  /** Màn buổi còn điểm danh chưa lưu (em này hoặc em khác): chờ màn buổi tự lưu xong mới lưu nhận xét, vì lưu nhận xét có thể làm buổi Done. */
  changed: boolean;
  disabled: boolean;
  saving: boolean;
  onChoose: (code: string | null) => void;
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
  const sessionId = sheet.session.session_id;
  const save = useSaveReview(sessionId);
  const [draft, setDraft] = useState<ReviewDraft>(EMPTY_DRAFT);
  const [showHint, setShowHint] = useState(false);
  // Việc đang chờ người dùng đồng ý bỏ phần chưa lưu được.
  const [leaving, setLeaving] = useState<(() => void) | null>(null);
  const dirty = isReviewDirty(sheet, draft);
  const hint = useParentHint(sessionId, studentId, showHint && !dirty);
  const hintPhrases = hint.data?.phrases ?? [];
  const editable = isReviewEditable(sheet.session.status_code, sheet.session.review_form);
  const auto = useAutoSave({
    // Điểm danh trên màn buổi chưa lưu xong thì chờ (màn buổi tự lưu ngay), rồi mới lưu nhận xét.
    enabled: editable && !attendance?.changed,
    signature: dirty ? JSON.stringify(buildSave(sheet, draft)) : '',
    run: () => save.mutateAsync(buildSave(sheet, draft)).then(() => undefined),
  });
  const { schedule } = auto;
  const attendanceChanged = attendance?.changed ?? false;
  useEffect(() => {
    if (!attendanceChanged) schedule(0);
  }, [attendanceChanged, schedule]);

  const index = sheet.students.findIndex((s) => s.student_id === studentId);
  const student = sheet.students[index];
  if (!student) return null;
  const previous = sheet.students[index - 1];
  const next = sheet.students[index + 1];
  const present = isPresent(student);
  const note = noteOf(draft, student);
  const missing = present ? missingCriteria(draft, student, sheet.criteria) : [];
  const progress = progressOfStudent(draft, student, sheet.criteria);
  const average = previewAverage(draft, student, sheet.criteria);

  function change(nextDraft: ReviewDraft, typing = false) {
    setDraft(nextDraft);
    schedule(typing ? TEXT_SAVE_DELAY_MS : 0);
  }

  /** Rời em hoặc đóng: lưu ngay phần đang gõ; lưu lỗi thì hỏi lại. */
  async function leave(action: () => void) {
    if (dirty && !(await auto.flush())) {
      setLeaving(() => action);
      return;
    }
    setShowHint(false);
    action();
  }

  function setNote(patch: Partial<NoteDraft>) {
    change({ ...draft, notes: { ...draft.notes, [studentId]: { ...note, ...patch } } }, true);
  }

  return (
    <>
      <Drawer
        open
        onOpenChange={(open) => !open && void leave(onClose)}
        side="right"
        wide
        title={`[${index + 1}/${sheet.students.length}] ${student.full_name}`}
        footer={
          <>
            <AutoSaveStatusView status={auto.status} onRetry={() => void auto.flush()} />
            <Button onClick={() => void leave(onClose)}>Đóng</Button>
            {next && (
              <Button variant="primary" onClick={() => void leave(() => onSelect(next.student_id))}>
                Em sau ›
              </Button>
            )}
          </>
        }
      >
        <div className="flex flex-col gap-3 p-4">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <Button
              disabled={!previous}
              onClick={() => previous && void leave(() => onSelect(previous.student_id))}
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
            <Button
              disabled={!next}
              onClick={() => next && void leave(() => onSelect(next.student_id))}
            >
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
                <span className="text-caption text-fg-muted">Đang lưu điểm danh…</span>
              )}
            </div>
          )}

          {editable && missing.length > 0 && (
            <p role="status" className="text-caption text-on-warning-subtle">
              Còn {missing.length} tiêu chí chưa chọn mức. Mọi tiêu chí phải chọn mức 1–5.
            </p>
          )}
          {!present ? (
            <Alert tone="info">
              {student.attendance_code === null
                ? attendance
                  ? 'Em chưa được điểm danh nên chưa chấm được. Chọn điểm danh ở trên (tự lưu) rồi chấm.'
                  : 'Em chưa được điểm danh nên chưa chấm được. Lưu điểm danh ở bảng trước.'
                : 'Em vắng: không chấm nhận xét.'}
            </Alert>
          ) : (
            <>
              {GROUP_ORDER.map((group) => {
                const items = sheet.criteria.filter((c) => c.group_code === group);
                if (items.length === 0) return null;
                return (
                  <fieldset key={group} className="flex flex-col divide-y divide-border">
                    <legend className="mb-1 text-body font-semibold">
                      {GROUP_LABEL[group] ?? group}
                    </legend>
                    {items.map((criterion) => {
                      return (
                        <div key={criterion.criterion_id} id={`tieu-chi-${criterion.criterion_id}`}>
                          <CriterionRow
                            criterion={criterion}
                            enabled={isEnabled(draft, criterion)}
                            cell={cellOf(draft, student, criterion.criterion_id)}
                            editable={editable}
                            onChange={(cell) =>
                              change(setCell(draft, studentId, criterion.criterion_id, cell))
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
                help="Không bắt buộc. Có trên phiếu xuất. Có thể điền gợi ý theo điểm đã lưu rồi sửa lại."
                value={note.comment}
                disabled={!editable}
                onBlur={() => void auto.flush()}
                onChange={(event) => setNote({ comment: event.target.value })}
              />
              <div>
                <Button size="sm" variant="text" onClick={() => setShowHint((v) => !v)}>
                  {showHint ? 'Ẩn gợi ý lời nhắn' : 'Xem gợi ý lời nhắn theo điểm'}
                </Button>
                {showHint &&
                  (dirty ? (
                    <p className="text-caption text-fg-muted">
                      Đang lưu, chờ giây lát để xem gợi ý theo điểm đã lưu.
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
                onBlur={() => void auto.flush()}
                onChange={(event) => setNote({ improvement: event.target.value })}
              />
            </>
          )}
        </div>
      </Drawer>
      <ConfirmDialog
        open={leaving !== null}
        onOpenChange={(open) => !open && setLeaving(null)}
        title="Bỏ thay đổi chưa lưu được?"
        description="Điểm và lời nhắn bạn vừa sửa chưa lưu được (lỗi mạng hoặc máy chủ từ chối). Rời đi thì các thay đổi này sẽ mất."
        confirmLabel="Bỏ thay đổi"
        cancelLabel="Ở lại để thử lại"
        onConfirm={() => {
          const action = leaving;
          setLeaving(null);
          setDraft(EMPTY_DRAFT);
          setShowHint(false);
          action?.();
        }}
      />
    </>
  );
}
