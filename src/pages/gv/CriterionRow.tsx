// Một tiêu chí nhận xét: năm mức 1–5, «Chưa đủ căn cứ», mô tả mức đang chọn (R-V2-19). Dùng chung màn GV-07 và ngăn kéo từng em.
import { Button } from '../../ui/Button';
import { cn } from '../../ui/cn';
import {
  clearCell,
  LEVELS,
  pickInsufficient,
  pickLevel,
  type Cell,
  type ReviewCriterion,
} from './review';

export function CriterionRow({
  criterion,
  enabled,
  cell,
  editable,
  onChange,
  studentName,
}: {
  criterion: ReviewCriterion;
  enabled: boolean;
  cell: Cell;
  editable: boolean;
  onChange: (cell: Cell) => void;
  studentName: string;
}) {
  if (!enabled) {
    return (
      <div className="rounded-lg border border-dashed border-border p-2">
        <p className="text-body">{criterion.name}</p>
        <p className="text-caption text-fg-muted">
          Không áp dụng cả buổi (tắt ở Tiêu chí của buổi). Không tính điểm.
        </p>
      </div>
    );
  }
  const levelText =
    cell.state === 'DA_DANH_GIA' && cell.score ? criterion.levels?.[cell.score - 1] : null;
  return (
    <div className="flex flex-col gap-1.5 rounded-lg border border-border p-2">
      <p className="text-body font-medium">{criterion.name}</p>
      {criterion.hint && <p className="text-caption text-fg-muted">{criterion.hint}</p>}
      <div
        role="group"
        aria-label={`${criterion.name} của ${studentName}`}
        className="flex flex-wrap items-center gap-1.5"
      >
        {LEVELS.map((level) => (
          <Button
            key={level}
            size="sm"
            variant={cell.state === 'DA_DANH_GIA' && cell.score === level ? 'primary' : 'secondary'}
            className="h-11 min-w-11 justify-center"
            aria-pressed={cell.state === 'DA_DANH_GIA' && cell.score === level}
            aria-label={`Mức ${level}`}
            disabled={!editable}
            onClick={() => onChange(pickLevel(cell, level))}
          >
            {level}
          </Button>
        ))}
        <Button
          size="sm"
          variant={cell.state === 'CHUA_DU_CAN_CU' ? 'primary' : 'secondary'}
          className="h-11"
          aria-pressed={cell.state === 'CHUA_DU_CAN_CU'}
          disabled={!editable}
          onClick={() => onChange(pickInsufficient(cell))}
        >
          Chưa đủ căn cứ
        </Button>
        {cell.state !== 'CHUA_DANH_GIA' && (
          <Button
            size="sm"
            variant="text"
            className="h-11"
            disabled={!editable}
            onClick={() => onChange(clearCell())}
          >
            Chấm lại ô này
          </Button>
        )}
      </div>
      <p
        className={cn('text-caption', cell.state === 'CHUA_DANH_GIA' ? 'text-fg-muted' : 'text-fg')}
      >
        {cell.state === 'DA_DANH_GIA'
          ? `Đã đánh giá · Mức ${cell.score}${levelText ? ` · ${levelText}` : ''}`
          : cell.state === 'CHUA_DU_CAN_CU'
            ? 'Chưa đủ căn cứ (không tính điểm)'
            : 'Chưa đánh giá (khác điểm 0)'}
      </p>
    </div>
  );
}
