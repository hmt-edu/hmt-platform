// «Chấm theo cột» của màn Buổi dạy (khung GV2-01_cham_theo_cot): lưới tiêu chí × học sinh, gõ 1–5, Tab sang ô kế;
// thanh điền ô trống, lọc em còn thiếu, thanh mô tả năm mức theo ô đang chọn. Luật: R-V2-19, R-GV-02, R-GV-04.
import { useState } from 'react';
import { Button } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { INPUT_CLASS } from '../../ui/Field';
import { cn } from '../../ui/cn';
import {
  cellOf,
  clearCell,
  GROUP_LABEL,
  isPresent,
  LEVELS,
  pickInsufficient,
  pickLevel,
  previewAverage,
  progressOfStudent,
  setCell,
  type Cell,
  type ReviewDraft,
  type ReviewSheet,
} from './review';
import { fillBlankCells, gridColumns, typedLevel, visibleRows } from './columnGrading';

const ALL = '';
const LOW_SCORE = 2; // allow-number: khung tô nhạt ô điểm 1–2
const HEAD = 'border-b border-border bg-surface-subtle px-2 py-2 text-caption font-semibold';
const STICKY_LEFT = 'sticky left-0 z-[1] text-left';
const STICKY_RIGHT = 'sticky right-0 z-[1] text-center';

export function ReviewGrid({
  sheet,
  draft,
  setDraft,
  disabled = false,
}: {
  sheet: ReviewSheet;
  draft: ReviewDraft;
  setDraft: (next: ReviewDraft) => void;
  disabled?: boolean;
}) {
  const [level, setLevel] = useState<number>(LEVELS[2]);
  const [target, setTarget] = useState(ALL);
  const [onlyMissing, setOnlyMissing] = useState(false);
  const [active, setActive] = useState<{ student: string; criterion: string } | null>(null);
  const columns = gridColumns(draft, sheet.criteria);
  const rows = visibleRows(sheet.students, sheet.criteria, onlyMissing);
  const groups = [...new Set(columns.map((c) => c.group_code))];
  const activeStudent = sheet.students.find((s) => s.student_id === active?.student);
  const activeCriterion = columns.find((c) => c.criterion_id === active?.criterion);

  function write(studentId: string, criterionId: string, cell: Cell) {
    setDraft(setCell(draft, studentId, criterionId, cell));
  }

  return (
    <div>
      <div className="flex flex-wrap items-center gap-2 border-b border-border bg-surface-subtle px-4 py-2">
        <label className="flex items-center gap-2 text-body">
          Điền ô trống với mức
          <select
            className={cn(INPUT_CLASS, 'w-20')}
            value={level}
            onChange={(e) => setLevel(Number(e.target.value))}
          >
            {LEVELS.map((l) => (
              <option key={l} value={l}>
                {l}
              </option>
            ))}
          </select>
        </label>
        <label className="flex items-center gap-2 text-body">
          cho
          <select
            className={cn(INPUT_CLASS, 'w-48')}
            value={target}
            onChange={(e) => setTarget(e.target.value)}
          >
            <option value={ALL}>Cả bảng</option>
            {columns.map((c) => (
              <option key={c.criterion_id} value={c.criterion_id}>
                {c.name}
              </option>
            ))}
          </select>
        </label>
        <Button
          disabled={disabled}
          onClick={() =>
            setDraft(
              fillBlankCells(
                draft,
                sheet.students,
                target === ALL ? columns : columns.filter((c) => c.criterion_id === target),
                level,
              ),
            )
          }
        >
          Điền ô trống
        </Button>
        <span className="text-caption text-fg-muted">
          Chỉ điền ô trống, không ghi đè ô đã chấm, không chạm em vắng.
        </span>
        <label className="ml-auto flex items-center gap-2 text-body">
          <input
            type="checkbox"
            checked={onlyMissing}
            onChange={(e) => setOnlyMissing(e.target.checked)}
          />
          Chỉ em còn thiếu
        </label>
      </div>

      <div className="overflow-x-auto">
        <table className="w-full border-collapse text-body">
          <thead>
            <tr>
              <th rowSpan={2} scope="col" className={cn(HEAD, STICKY_LEFT, 'min-w-48')}>
                Học sinh
              </th>
              {groups.map((group) => (
                <th
                  key={group}
                  scope="colgroup"
                  colSpan={columns.filter((c) => c.group_code === group).length}
                  className={cn(HEAD, 'border-l')}
                >
                  {GROUP_LABEL[group] ?? group}
                </th>
              ))}
              <th rowSpan={2} scope="col" className={cn(HEAD, STICKY_RIGHT, 'w-24')}>
                Điểm TB nhận xét
              </th>
            </tr>
            <tr>
              {columns.map((c) => (
                <th
                  key={c.criterion_id}
                  scope="col"
                  title={c.name}
                  className={cn(HEAD, 'min-w-24 max-w-32 whitespace-normal break-words')}
                >
                  {c.name}
                </th>
              ))}
            </tr>
          </thead>
          <tbody>
            {rows.map((student) => {
              const present = isPresent(student);
              const progress = progressOfStudent(draft, student, sheet.criteria);
              const average = previewAverage(draft, student, sheet.criteria);
              return (
                <tr key={student.student_id} className="border-b border-border">
                  <th
                    scope="row"
                    className={cn(STICKY_LEFT, 'bg-surface px-2 font-semibold', present && 'h-14')}
                  >
                    {student.full_name}{' '}
                    {student.attendance_code !== 'CO_MAT' && student.attendance_name && (
                      <Tag tone={present ? 'warning' : 'info'}>{student.attendance_name}</Tag>
                    )}
                  </th>
                  {!present ? (
                    <td
                      colSpan={columns.length}
                      className="py-1 text-center text-caption text-fg-muted"
                    >
                      {student.attendance_code === null ? 'Chưa điểm danh' : 'Không cần nhận xét'}
                    </td>
                  ) : (
                    columns.map((c) => {
                      const cell = cellOf(draft, student, c.criterion_id);
                      const blank = cell.state === 'CHUA_DANH_GIA';
                      const low = cell.score !== null && cell.score <= LOW_SCORE;
                      return (
                        <td key={c.criterion_id} className="p-1">
                          <input
                            aria-label={`${c.name} của ${student.full_name}`}
                            inputMode="numeric"
                            autoComplete="off"
                            disabled={disabled}
                            placeholder={cell.state === 'CHUA_DU_CAN_CU' ? 'CĐ' : '–'}
                            title={cell.state === 'CHUA_DU_CAN_CU' ? 'Chưa đủ căn cứ' : undefined}
                            value={cell.state === 'DA_DANH_GIA' ? String(cell.score) : ''}
                            onFocus={() =>
                              setActive({ student: student.student_id, criterion: c.criterion_id })
                            }
                            onChange={(e) => {
                              const typed = typedLevel(e.target.value);
                              if (typed !== null) {
                                write(student.student_id, c.criterion_id, pickLevel(cell, typed));
                              } else if (e.target.value === '') {
                                write(student.student_id, c.criterion_id, clearCell());
                              }
                            }}
                            className={cn(
                              'focus-ring h-10 w-full rounded-control border bg-transparent text-center font-semibold tabular-nums',
                              blank ? 'border-dashed border-border-strong' : 'border-transparent',
                              low && 'bg-danger-subtle text-on-danger-subtle',
                            )}
                          />
                        </td>
                      );
                    })
                  )}
                  <td className={cn(STICKY_RIGHT, 'bg-surface px-2 font-semibold tabular-nums')}>
                    {!present
                      ? '—'
                      : progress.done === progress.total && average !== null
                        ? average.toLocaleString('vi-VN', { maximumFractionDigits: 1 })
                        : `${progress.done}/${progress.total}`}
                  </td>
                </tr>
              );
            })}
          </tbody>
        </table>
      </div>
      {rows.length === 0 && (
        <p className="p-4 text-center text-body text-fg-muted">Không còn em nào thiếu nhận xét.</p>
      )}

      {activeStudent && activeCriterion && (
        <div className="flex flex-wrap items-stretch gap-2 border-t border-border bg-surface-subtle px-4 py-2">
          <p className="min-w-44 text-body">
            <b className="block">Đang chọn: {activeStudent.full_name}</b>
            <span className="text-caption text-fg-muted">{activeCriterion.name}</span>
          </p>
          {LEVELS.map((l) => {
            const cell = cellOf(draft, activeStudent, activeCriterion.criterion_id);
            const on = cell.state === 'DA_DANH_GIA' && cell.score === l;
            return (
              <button
                key={l}
                type="button"
                aria-pressed={on}
                disabled={disabled}
                onClick={() =>
                  write(activeStudent.student_id, activeCriterion.criterion_id, pickLevel(cell, l))
                }
                className={cn(
                  'focus-ring min-w-32 flex-1 rounded-control border p-2 text-left',
                  on
                    ? 'border-border-strong bg-selected text-on-selected'
                    : 'border-border bg-surface',
                )}
              >
                <b className="block text-body">Mức {l}</b>
                <span className="text-caption">{activeCriterion.levels?.[l - 1] ?? ''}</span>
              </button>
            );
          })}
          <Button
            variant="text"
            disabled={disabled}
            onClick={() =>
              write(
                activeStudent.student_id,
                activeCriterion.criterion_id,
                pickInsufficient(cellOf(draft, activeStudent, activeCriterion.criterion_id)),
              )
            }
          >
            Chưa đủ căn cứ
          </Button>
        </div>
      )}
      <p className="border-t border-border px-4 py-2 text-caption text-fg-muted">
        Gõ 1 đến 5, Tab sang ô kế. Rê chuột lên tiêu đề cột để xem tên đầy đủ. Ô đỏ nhạt là điểm
        1–2.
      </p>
    </div>
  );
}
