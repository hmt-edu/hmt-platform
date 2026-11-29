import { Button } from '../../ui/Button';
import { useIntSetting } from '../../lib/db';
import {
  applyClassLevel,
  cellOf,
  clearCell,
  columnProgress,
  GROUP_LABEL,
  isPresent,
  LEVELS,
  pickInsufficient,
  pickLevel,
  setCell,
  unratedForClass,
  type Cell,
  type ReviewCriterion,
  type ReviewDraft,
  type ReviewStudent,
} from './review';

/**
 * GV-07 bố cục «Theo tiêu chí» (canvas GV07_cot_dt, GV07_cot_pc): chọn một tiêu chí đang áp dụng, mỗi dòng một em.
 * «Cả lớp mức N» (N = tham số review_all_class_level) chỉ gán cho em có mặt chưa đánh giá, chỉ đổi bản nháp, không tự lưu.
 */
export function ReviewColumn({
  students,
  criteria,
  criterion,
  draft,
  setDraft,
  editable,
  onSelectCriterion,
  onOpenStudent,
}: {
  students: ReviewStudent[];
  /** Chỉ các tiêu chí đang áp dụng. */
  criteria: ReviewCriterion[];
  criterion: ReviewCriterion;
  draft: ReviewDraft;
  setDraft: (next: ReviewDraft) => void;
  editable: boolean;
  onSelectCriterion: (criterionId: string) => void;
  onOpenStudent: (index: number) => void;
}) {
  const level = useIntSetting('review_all_class_level');
  const id = criterion.criterion_id;
  const progress = columnProgress(draft, students, id);
  const unrated = unratedForClass(draft, students, id).length;

  return (
    <>
      <div role="group" aria-label="Chọn tiêu chí" className="flex flex-wrap gap-1.5">
        {criteria.map((c) => {
          const p = columnProgress(draft, students, c.criterion_id);
          return (
            <Button
              key={c.criterion_id}
              size="sm"
              className="h-11"
              variant={c.criterion_id === id ? 'primary' : 'secondary'}
              aria-pressed={c.criterion_id === id}
              onClick={() => onSelectCriterion(c.criterion_id)}
            >
              {c.name} · {p.done}/{p.total}
            </Button>
          );
        })}
      </div>

      <section
        aria-labelledby="gv07-column"
        className="flex flex-col gap-3 rounded-lg border border-border p-3"
      >
        <div>
          <h2 id="gv07-column" className="text-h4">
            {criterion.name}
          </h2>
          <p className="text-caption text-fg-muted">
            {GROUP_LABEL[criterion.group_code] ?? criterion.group_code} · Đã đánh giá{' '}
            {progress.done}/{progress.total} em có mặt
          </p>
        </div>

        {level !== null && (
          <div className="flex flex-col items-start gap-1">
            <Button
              disabled={!editable || unrated === 0}
              onClick={() => setDraft(applyClassLevel(draft, students, id, level))}
            >
              Cả lớp mức {level}
            </Button>
            <p className="text-caption text-fg-muted">
              Gán mức {level} cho em có mặt chưa đánh giá, rồi sửa em khác biệt.
            </p>
          </div>
        )}

        <ul className="flex flex-col gap-2">
          {students.map((student, index) => (
            <li
              key={student.student_id}
              className="flex flex-col gap-1.5 rounded-lg border border-border p-2"
            >
              <div className="flex flex-wrap items-center justify-between gap-2">
                <Button variant="text" className="h-11" onClick={() => onOpenStudent(index)}>
                  {student.full_name}
                </Button>
                <span className="text-caption text-fg-muted">
                  {statusText(student, cellOf(draft, student, id))}
                </span>
              </div>
              {isPresent(student) && (
                <ColumnCell
                  label={`${criterion.name} của ${student.full_name}`}
                  cell={cellOf(draft, student, id)}
                  editable={editable}
                  onChange={(cell) => setDraft(setCell(draft, student.student_id, id, cell))}
                />
              )}
            </li>
          ))}
        </ul>
        <p className="text-caption text-fg-muted">
          Tiêu chí đang tắt cho cả buổi không hiện ở đây. Chạm tên em để chấm đủ các ô.
        </p>
        <p className="text-caption text-fg-muted">
          {criteria.length} tiêu chí đang áp dụng. Không tự lưu.
        </p>
      </section>
    </>
  );
}

function statusText(student: ReviewStudent, cell: Cell): string {
  if (student.attendance_code === null) return 'Chưa điểm danh';
  if (!isPresent(student)) return `${student.attendance_name ?? 'Vắng'} · không chấm`;
  if (cell.state === 'DA_DANH_GIA') return `Đã đánh giá · Mức ${cell.score}`;
  if (cell.state === 'CHUA_DU_CAN_CU') return 'Chưa đủ căn cứ';
  return 'Chưa đánh giá (khác điểm 0)';
}

function ColumnCell({
  label,
  cell,
  editable,
  onChange,
}: {
  label: string;
  cell: Cell;
  editable: boolean;
  onChange: (cell: Cell) => void;
}) {
  const insufficient = cell.state === 'CHUA_DU_CAN_CU';
  return (
    <div role="group" aria-label={label} className="flex flex-wrap items-center gap-1.5">
      {LEVELS.map((level) => {
        const on = cell.state === 'DA_DANH_GIA' && cell.score === level;
        return (
          <Button
            key={level}
            size="sm"
            variant={on ? 'primary' : 'secondary'}
            className="h-11 min-w-11 justify-center"
            aria-pressed={on}
            aria-label={`Mức ${level}`}
            disabled={!editable || insufficient}
            onClick={() => onChange(pickLevel(cell, level))}
          >
            {level}
          </Button>
        );
      })}
      {cell.state === 'CHUA_DANH_GIA' && (
        <Button
          size="sm"
          variant="text"
          className="h-11"
          disabled={!editable}
          onClick={() => onChange(pickInsufficient(cell))}
        >
          Chưa đủ căn cứ
        </Button>
      )}
      {insufficient && (
        <Button
          size="sm"
          variant="text"
          className="h-11"
          disabled={!editable}
          onClick={() => onChange(clearCell())}
        >
          Chấm lại em này
        </Button>
      )}
    </div>
  );
}
