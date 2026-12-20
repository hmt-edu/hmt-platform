// Bảng nhận xét cả lớp trên laptop (canvas «Cổng Giáo viên» S07): mỗi em một dòng, 9 tiêu chí theo ba nhóm. Bấm một ô mở
// hộp chọn mức của cả nhóm; «Điền cả lớp» điền ô còn trống; cột cuối là lời nhắn gửi phụ huynh và nút xuất của em.
// Điện thoại vẫn chấm từng em. Luật: R-V2-19 (thang 1–5), R-GV-02, R-GV-04 (em vắng không chấm).
import { createContext, useContext, useState, type ReactElement } from 'react';
import { Button } from '../../ui/Button';
import { cn } from '../../ui/cn';
import { Icon } from '../../ui/icons';
import { Tag } from '../../ui/Data';
import { TextAreaField } from '../../ui/Field';
import { Popover } from '../../ui/Overlays';
import {
  cellOf,
  clearCell,
  criterionTip,
  GROUP_LABEL,
  GROUP_ORDER,
  isAbsentMarked,
  isEnabled,
  isPresent,
  isRated,
  LEVELS,
  noteOf,
  pickLevel,
  setCell,
  type ReviewCriterion,
  type ReviewDraft,
  type ReviewSheet,
  type ReviewStudent,
} from './review';
import { fillClass, fillStudent } from './reviewFill';
import { LEVEL_FILL } from './reviewLook';

type Change = (next: ReviewDraft, typing?: boolean) => void;

/** Gợi ý ⓘ của cột lời nhắn (chữ của artifact S07); ⓘ chỉ đặt khi có nội dung (Chat 02:56 15/12 mục 6). */
const PARENT_NOTE_TIP = 'Ghi ngắn gọn nhận xét để gửi tới phụ huynh sau buổi học.';

/** Đã tự lưu xong (artifact S07: chân hộp chọn mức hiện «✓ Đã lưu tự động»); chỉ để hiển thị, không đổi cách lưu. */
const SavedContext = createContext(false);

export function ReviewGrid({
  sheet,
  draft,
  editable,
  onChange,
  onTextBlur,
  saved = false,
}: {
  sheet: ReviewSheet;
  draft: ReviewDraft;
  editable: boolean;
  onChange: Change;
  onTextBlur: () => void;
  saved?: boolean;
}) {
  const groups = GROUP_ORDER.map((code) => ({
    code,
    label: GROUP_LABEL[code] ?? code,
    items: sheet.criteria.filter((c) => c.group_code === code),
  })).filter((g) => g.items.length > 0);
  const head = 'border-b border-l border-border px-1 py-1.5 text-center align-bottom';
  // Hộp mở từ nút «Nhận xét»: giữ nút tới khi đóng hộp. Đổi sang ô điểm ngay sau mức đầu tiên thì hộp bị đóng giữa chừng.
  const [opened, setOpened] = useState<string | null>(null);
  // Hộp mở từ ô điểm: giữ ô tới khi đóng hộp. Xoá điểm cuối cùng của nhóm mà đổi ngay sang nút «Nhận xét» thì hộp bị đóng giữa chừng.
  const [scoring, setScoring] = useState<string | null>(null);
  // Artifact S07 (Ra soát 11:58 15/12): bảng chỉ có em đi học; em vắng ghi ở dòng «Vắng không chấm» dưới bảng.
  const rows = sheet.students.filter((s) => !isAbsentMarked(s));
  const presentCount = sheet.students.filter(isPresent).length;
  return (
    <SavedContext.Provider value={saved}>
      <div className="max-h-[calc(100dvh-26.5rem)] min-h-64 overflow-auto rounded-panel lg:flex-1 border border-[var(--gv-cool-100)] bg-surface shadow-panel">
        {/* Artifact S07 (Ra soát 01:12 16/12): bảng cột cố định, STT 46px, Học sinh 185px, Lời nhắn 230px; 9 cột tiêu chí chia đều phần còn lại. */}
        <table
          aria-label="Bảng nhận xét cả lớp"
          className="w-full table-fixed border-collapse text-body"
        >
          <thead className="sticky top-0 z-[2] bg-surface text-caption">
            <tr>
              <th
                rowSpan={2}
                className="w-[46px] border-b border-border bg-info-subtle px-2 text-center"
              >
                STT
              </th>
              <th rowSpan={2} className="w-[185px] border-b border-border bg-info-subtle px-2">
                <span className="flex items-center justify-between gap-1">
                  <span className="flex-1 text-center">
                    Học sinh
                    <span className="block font-normal text-fg-muted">
                      ({presentCount} HS có mặt)
                    </span>
                  </span>
                  <Icon name="chevronDown" size={16} className="shrink-0 text-fg-muted" />
                </span>
              </th>
              {groups.map((g) => (
                <th
                  key={g.code}
                  colSpan={g.items.length}
                  className={cn(head, GROUP_HEAD_BG[g.code] ?? 'bg-brand-100')}
                >
                  <span className="block text-body font-bold uppercase">{g.label}</span>
                  {editable && (
                    <FillClass
                      label={g.label}
                      onPick={(level) => onChange(fillClass(draft, sheet.students, g.items, level))}
                    />
                  )}
                </th>
              ))}
              <th
                rowSpan={2}
                title={PARENT_NOTE_TIP}
                className="w-[230px] cursor-help border-b border-l border-border bg-info-subtle px-2 text-center"
              >
                Lời nhắn gửi
                <br />
                phụ huynh{' '}
                <Icon name="info" size={16} className="inline align-text-bottom text-fg-muted" />
              </th>
            </tr>
            <tr>
              {groups.flatMap((g) =>
                g.items.map((c) => (
                  <th
                    key={c.criterion_id}
                    title={criterionTip(c) ?? undefined}
                    className={cn(
                      head,
                      'font-semibold break-words',
                      GROUP_CRITERIA_BG[g.code] ?? 'bg-brand-50',
                      criterionTip(c) && 'cursor-help',
                    )}
                  >
                    {c.name}
                    {criterionTip(c) && (
                      <span aria-hidden="true" className="mt-0.5 block text-fg-muted">
                        ⓘ
                      </span>
                    )}
                  </th>
                )),
              )}
            </tr>
          </thead>
          <tbody>
            {rows.map((student, index) => (
              <tr key={student.student_id} className="border-b border-border">
                <td className="px-2 py-1 text-fg-muted tabular">{index + 1}</td>
                <th scope="row" className="px-2 py-1 text-left font-semibold">
                  {student.full_name}{' '}
                  {student.attendance_code === 'DI_MUON' && <Tag tone="warning">Đi muộn</Tag>}
                </th>
                {isPresent(student) ? (
                  groups.flatMap((g) => {
                    const on = g.items.filter((c) => isEnabled(draft, c));
                    const key = `${student.student_id}|${g.code}`;
                    const untouched =
                      editable &&
                      on.length > 0 &&
                      (opened === key ||
                        (scoring !== key &&
                          on.every((c) => !isRated(cellOf(draft, student, c.criterion_id)))));
                    if (untouched)
                      return [
                        <td
                          key={g.code}
                          colSpan={g.items.length}
                          className="border-l border-border p-1 text-center"
                        >
                          <GroupPopover
                            student={student}
                            group={g}
                            draft={draft}
                            editable={editable}
                            onChange={onChange}
                            onOpenChange={(open) => setOpened(open ? key : null)}
                            trigger={
                              <button
                                type="button"
                                aria-label={`Nhận xét ${g.label} của ${student.full_name}`}
                                className="focus-ring inline-flex h-10 w-full items-center justify-center gap-1 rounded-control border border-dashed border-border-strong text-fg-muted hover:bg-hover"
                              >
                                <Icon name="edit" size={16} />
                                Nhận xét
                              </button>
                            }
                          />
                        </td>,
                      ];
                    return g.items.map((c) => (
                      <td key={c.criterion_id} className="border-l border-border p-1 text-center">
                        <ScoreCell
                          student={student}
                          criterion={c}
                          group={g}
                          draft={draft}
                          editable={editable}
                          onChange={onChange}
                          onOpenChange={(open) => setScoring(open ? key : null)}
                        />
                      </td>
                    ));
                  })
                ) : (
                  <td
                    colSpan={sheet.criteria.length}
                    className="border-l border-border px-2 text-fg-muted"
                  >
                    {student.attendance_code === null
                      ? 'Chưa điểm danh nên chưa chấm được.'
                      : 'Em vắng: không chấm.'}
                  </td>
                )}
                <td className="border-l border-border px-2 py-1">
                  {isPresent(student) && (
                    <div className="flex items-center gap-2">
                      <NoteCell
                        student={student}
                        draft={draft}
                        editable={editable}
                        onChange={onChange}
                        onBlur={onTextBlur}
                      />
                    </div>
                  )}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </SavedContext.Provider>
  );
}

/** Màu nền đầu ba nhóm theo artifact S07: Thái độ cam, Kiến thức vàng, Kỹ năng cam; hàng tiêu chí cùng màu, nhạt hơn. */
const GROUP_HEAD_BG: Record<string, string> = {
  THAI_DO: 'bg-brand-100',
  TIEP_THU: 'bg-warning-subtle',
  VAN_DUNG: 'bg-brand-100',
};
const GROUP_CRITERIA_BG: Record<string, string> = {
  THAI_DO: 'bg-brand-50',
  TIEP_THU: 'bg-warning-subtle/40',
  VAN_DUNG: 'bg-brand-50',
};

/** Nút mức 1–5 trong hộp chấm (artifact S07): nền xám nhạt không viền; đang chọn tô màu của mức, viền cùng màu chữ. */
function LevelButton({
  level,
  selected,
  ...rest
}: {
  level: number;
  selected: boolean;
  title?: string | undefined;
  disabled?: boolean;
  onClick: () => void;
}) {
  return (
    <button
      {...rest}
      type="button"
      aria-label={`Mức ${level}`}
      aria-pressed={selected}
      className={cn(
        'focus-ring tap inline-flex h-10 w-12 items-center justify-center rounded-control border-2 text-body font-semibold tabular disabled:cursor-not-allowed',
        selected
          ? cn('border-current', LEVEL_FILL[level - 1])
          : 'border-transparent bg-[var(--gv-cool-100)] text-[var(--gv-cool-700)] enabled:hover:bg-hover',
      )}
    >
      {level}
    </button>
  );
}

function ScoreCell({
  student,
  criterion,
  group,
  draft,
  editable,
  onChange,
  onOpenChange,
}: {
  student: ReviewStudent;
  criterion: ReviewCriterion;
  group: { label: string; items: ReviewCriterion[] };
  draft: ReviewDraft;
  editable: boolean;
  onChange: Change;
  onOpenChange: (open: boolean) => void;
}) {
  if (!isEnabled(draft, criterion)) {
    return (
      <span className="text-fg-muted" title="Không áp dụng cả buổi">
        —
      </span>
    );
  }
  const cell = cellOf(draft, student, criterion.criterion_id);
  const score = isRated(cell) ? cell.score : null;
  return (
    <GroupPopover
      student={student}
      group={group}
      draft={draft}
      editable={editable}
      onChange={onChange}
      onOpenChange={onOpenChange}
      trigger={
        <button
          type="button"
          aria-label={`${score ?? '–'}, ${criterion.name} của ${student.full_name}`}
          className={cn(
            'focus-ring h-9 w-full max-w-11 rounded-control text-body-lg font-bold tabular',
            score
              ? LEVEL_FILL[score - 1]
              : 'border border-dashed border-border-strong text-fg-muted',
          )}
        >
          {score ?? '–'}
        </button>
      }
    />
  );
}

/** Hộp chấm ba tiêu chí một nhóm của một em; mở từ ô điểm hoặc nút «Nhận xét». */
function GroupPopover({
  student,
  group,
  draft,
  editable,
  onChange,
  trigger,
  onOpenChange,
}: {
  student: ReviewStudent;
  group: { label: string; items: ReviewCriterion[] };
  draft: ReviewDraft;
  editable: boolean;
  onChange: Change;
  trigger: ReactElement;
  onOpenChange?: (open: boolean) => void;
}) {
  const [last, setLast] = useState<number | null>(null);
  // «Điền mức» lấy mức vừa chọn, chưa chọn thì mức đầu tiên đã chấm trong nhóm.
  const rated = group.items.map((c) => cellOf(draft, student, c.criterion_id)).find(isRated);
  const fill = last ?? rated?.score ?? null;
  const saved = useContext(SavedContext);
  const [open, setOpen] = useState(false);
  const toggle = (next: boolean) => {
    setOpen(next);
    onOpenChange?.(next);
  };
  const canFill = editable && fill !== null;
  return (
    <Popover
      open={open}
      onOpenChange={toggle}
      label={`${group.label} · ${student.full_name}`}
      align="start"
      className="flex w-[26rem] flex-col"
      trigger={trigger}
    >
      <div className="flex items-center justify-between gap-2 pb-1">
        <p className="font-bold">
          {group.label} · {student.full_name}
        </p>
        <button
          type="button"
          aria-label="Đóng"
          onClick={() => toggle(false)}
          className="focus-ring tap inline-flex size-8 shrink-0 items-center justify-center rounded-control text-fg-muted hover:bg-hover"
        >
          <Icon name="close" size={16} />
        </button>
      </div>
      {group.items
        .filter((c) => isEnabled(draft, c))
        .map((c) => {
          const value = cellOf(draft, student, c.criterion_id);
          const on = isRated(value) ? value.score : null;
          return (
            <div key={c.criterion_id} className="flex flex-col gap-1 border-t border-border py-2">
              {/* Artifact S07: mô tả mức đang chọn nằm cùng dòng tên tiêu chí, bên phải. */}
              <div className="flex items-baseline justify-between gap-3">
                <p className="shrink-0 font-semibold">
                  {c.name}
                  {criterionTip(c) && (
                    <span
                      className="ml-1 cursor-help text-fg-muted"
                      title={criterionTip(c) ?? undefined}
                      aria-label={criterionTip(c) ?? undefined}
                    >
                      ⓘ
                    </span>
                  )}
                </p>
                <p className="text-right text-caption text-fg-muted">
                  {on
                    ? `Mức ${on}${c.levels?.[on - 1] ? `: ${c.levels[on - 1]}` : ''}`
                    : 'Chưa chọn'}
                </p>
              </div>
              <div
                role="group"
                aria-label={`${c.name} của ${student.full_name}`}
                className="flex items-center gap-1"
              >
                {[...LEVELS].reverse().map((level) => (
                  <LevelButton
                    key={level}
                    level={level}
                    selected={on === level}
                    title={c.levels?.[level - 1] ?? undefined}
                    disabled={!editable}
                    onClick={() => {
                      setLast(level);
                      onChange(
                        setCell(draft, student.student_id, c.criterion_id, pickLevel(value, level)),
                      );
                    }}
                  />
                ))}
                {/* Chấm nhầm: đưa về «Chưa chọn» như kiểu thẻ điện thoại (Chat 20/12, thẻ 9.11). */}
                {editable && on !== null && (
                  <Button
                    variant="text"
                    className="ml-auto"
                    aria-label={`Xoá điểm ${c.name} của ${student.full_name}`}
                    onClick={() => {
                      setLast(null);
                      onChange(setCell(draft, student.student_id, c.criterion_id, clearCell()));
                    }}
                  >
                    Xoá điểm
                  </Button>
                )}
              </div>
            </div>
          );
        })}
      {(canFill || saved) && (
        <div className="flex items-center justify-between gap-3 border-t border-border pt-2">
          {canFill ? (
            <Button
              variant="text"
              className="-ml-3"
              onClick={() => onChange(fillStudent(draft, student, group.items, fill))}
            >
              Điền mức {fill} cho cả {group.items.filter((c) => isEnabled(draft, c)).length}
            </Button>
          ) : (
            <span />
          )}
          {saved && (
            <p className="text-caption font-semibold text-on-success-subtle">✓ Đã lưu tự động</p>
          )}
        </div>
      )}
    </Popover>
  );
}

function FillClass({ label, onPick }: { label: string; onPick: (level: number) => void }) {
  return (
    <Popover
      label={`Điền cả lớp: ${label}`}
      className="flex w-72 flex-col gap-2"
      trigger={
        <button
          type="button"
          aria-label={`Điền cả lớp: ${label}`}
          className="focus-ring font-semibold text-brand-800 hover:underline"
        >
          Điền cả lớp
        </button>
      }
    >
      <p className="text-caption text-fg-muted">
        Chỉ điền ô còn trống của em có mặt, nhóm {label}.
      </p>
      <div className="flex gap-1">
        {LEVELS.map((level) => (
          <LevelButton key={level} level={level} selected={false} onClick={() => onPick(level)} />
        ))}
      </div>
    </Popover>
  );
}

function NoteCell({
  student,
  draft,
  editable,
  onChange,
  onBlur,
}: {
  student: ReviewStudent;
  draft: ReviewDraft;
  editable: boolean;
  onChange: Change;
  onBlur: () => void;
}) {
  const note = noteOf(draft, student);
  return (
    <Popover
      label={`Lời nhắn cho ${student.full_name}`}
      align="end"
      className="w-96"
      trigger={
        <button
          type="button"
          aria-label={`${note.comment || 'Thêm lời nhắn…'} · Lời nhắn cho ${student.full_name}`}
          className="focus-ring flex min-h-10 min-w-0 flex-1 items-center justify-between gap-2 rounded-control text-left text-caption hover:bg-hover"
        >
          <span className={cn('line-clamp-2', !note.comment && 'text-fg-muted italic')}>
            {note.comment || 'Thêm lời nhắn…'}
          </span>
          <Icon name="edit" size={16} className="shrink-0 text-fg-muted" />
        </button>
      }
    >
      <TextAreaField
        label="Nhận xét thêm gửi phụ huynh"
        value={note.comment}
        disabled={!editable}
        onBlur={onBlur}
        onChange={(event) =>
          onChange(
            {
              ...draft,
              notes: {
                ...draft.notes,
                [student.student_id]: { ...note, comment: event.target.value },
              },
            },
            true,
          )
        }
      />
    </Popover>
  );
}
