// Một tiêu chí nhận xét MỘT HÀNG như canvas GV2-01_ngan_keo: tên · 1–5 · «Chưa đủ căn cứ» · «Mức N: mô tả» (R-V2-19).
// Dùng chung trang Chấm nhận xét và ngăn kéo từng em (B-30-81, NX-1). Ô chưa chọn không in chữ: trang/ngăn kéo ghi một lần
// «Ô chưa chọn = Chưa đánh giá (khác điểm 0)». Khi chỉ xem vẫn thấy mức đã chọn (ChoiceButton, RO-1).
import { Button } from '../../ui/Button';
import { ChoiceButton } from './ChoiceButton';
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
      <div className="flex flex-wrap items-baseline gap-x-3 gap-y-0.5 py-1.5 text-fg-muted">
        <p className="text-body sm:w-44 sm:shrink-0">{criterion.name}</p>
        <p className="text-caption">
          Không áp dụng cả buổi (tắt ở Tiêu chí của buổi). Không tính điểm.
        </p>
      </div>
    );
  }
  const levelText =
    cell.state === 'DA_DANH_GIA' && cell.score ? criterion.levels?.[cell.score - 1] : null;
  return (
    <div className="flex flex-wrap items-center gap-x-3 gap-y-1 py-1.5">
      <div className="w-full min-w-0 sm:w-44 sm:shrink-0">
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
            selected={cell.state === 'DA_DANH_GIA' && cell.score === level}
            aria-label={`Mức ${level}`}
            disabled={!editable}
            onClick={() => onChange(pickLevel(cell, level))}
          >
            {level}
          </ChoiceButton>
        ))}
        <ChoiceButton
          className="ml-1 h-11 text-fg-muted lg:h-8"
          selected={cell.state === 'CHUA_DU_CAN_CU'}
          disabled={!editable}
          onClick={() => onChange(pickInsufficient(cell))}
        >
          Chưa đủ căn cứ
        </ChoiceButton>
        {editable && cell.state !== 'CHUA_DANH_GIA' && (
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
      {cell.state === 'CHUA_DANH_GIA' ? (
        <p className="flex items-center gap-1.5 text-caption text-fg-muted">
          <span aria-hidden className="size-2 rounded-full bg-border-strong" />
          Chưa chấm
        </p>
      ) : (
        <p className="min-w-0 text-caption text-fg">
          {cell.state === 'DA_DANH_GIA'
            ? `Mức ${cell.score}${levelText ? `: ${levelText}` : ''}`
            : 'Chưa đủ căn cứ (không tính điểm)'}
        </p>
      )}
    </div>
  );
}
