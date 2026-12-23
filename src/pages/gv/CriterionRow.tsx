// Một tiêu chí nhận xét: Tiêu chí (tên + mô tả nhỏ) · Thang điểm (5 nút 1–5) · Biểu hiện (lời văn của mức đã chọn) (R-V2-19).
// Dùng chung màn Chấm nhận xét (dạng bảng, khớp hàng tiêu đề CRITERION_COLUMNS) (ngăn kéo ở màn Buổi dạy đã bỏ 08/12 23:45).
// Anh Trường 08/12 23:44: bắt buộc chọn mức cho mọi tiêu chí; bỏ «Chưa đủ căn cứ», bỏ chữ «Chưa chấm»; rê chuột vào một mức hiện lời văn
// của mức đó. Khi chỉ xem vẫn thấy mức đã chọn (ChoiceButton, RO-1).
import { Button } from '../../ui/Button';
import { cn } from '../../ui/cn';
import { ChoiceButton } from './ChoiceButton';
import { clearCell, isRated, LEVELS, pickLevel, type Cell, type ReviewCriterion } from './review';

/** Ba cột của bảng nhận xét trên laptop; hàng tiêu đề và từng hàng tiêu chí dùng chung để thẳng cột. */
export const CRITERION_COLUMNS = 'lg:grid lg:grid-cols-[minmax(10rem,14rem)_auto_minmax(0,1fr)]';

export function CriterionRow({
  criterion,
  enabled,
  cell,
  editable,
  onChange,
  studentName,
  table = false,
}: {
  criterion: ReviewCriterion;
  enabled: boolean;
  cell: Cell;
  editable: boolean;
  onChange: (cell: Cell) => void;
  studentName: string;
  /** Dạng bảng ba cột (màn Chấm nhận xét); mặc định một hàng gập dòng (ngăn kéo). */
  table?: boolean;
}) {
  if (!enabled) {
    return (
      <div className="flex flex-wrap items-baseline gap-x-3 gap-y-0.5 py-1.5 text-fg-muted">
        <p className="text-body sm:w-44 sm:shrink-0">{criterion.name}</p>
        <p className="text-caption">Không áp dụng cả buổi. Không tính điểm.</p>
      </div>
    );
  }
  const levelText = (level: number) => criterion.levels?.[level - 1] ?? null;
  const shown = isRated(cell) && cell.score ? levelText(cell.score) : null;
  return (
    <div
      className={cn(
        'flex flex-wrap items-center gap-x-3 gap-y-1 py-1.5',
        table && cn(CRITERION_COLUMNS, 'lg:gap-x-4'),
      )}
    >
      <div className={cn('w-full min-w-0', !table && 'sm:w-44 sm:shrink-0')}>
        <p className="text-body font-medium">{criterion.name}</p>
        {criterion.hint && <p className="text-caption text-fg-muted">{criterion.hint}</p>}
      </div>
      <div
        role="group"
        aria-label={`${criterion.name} của ${studentName}`}
        className="flex flex-wrap items-center gap-1"
      >
        {LEVELS.map((level) => (
          <ChoiceButton
            key={level}
            size="touch"
            tone="strong"
            selected={isRated(cell) && cell.score === level}
            aria-label={`Mức ${level}`}
            // Rê chuột vào một mức: hiện lời văn của mức đó (anh Trường 08/12 23:44).
            title={levelText(level) ?? undefined}
            disabled={!editable}
            onClick={() => onChange(pickLevel(cell, level))}
          >
            {level}
          </ChoiceButton>
        ))}
        {!table && editable && isRated(cell) && (
          <Button
            size="sm"
            variant="text"
            className="h-11 lg:h-9"
            onClick={() => onChange(clearCell())}
          >
            Bỏ chọn
          </Button>
        )}
      </div>
      {/* Biểu hiện: lời văn của mức đã chọn; chưa chọn thì để trống. */}
      <p className="min-w-0 text-caption text-fg">
        {isRated(cell) ? `Mức ${String(cell.score)}${shown ? `: ${shown}` : ''}` : ''}
      </p>
    </div>
  );
}
