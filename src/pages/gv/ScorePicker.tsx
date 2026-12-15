// Ô chọn điểm BTVN (thang và bước lấy từ Cài đặt, mig 875): danh sách «0,5 … 10». Dùng ở mọi màn chấm BTVN của cổng Giáo viên.
import { cn } from '../../ui/cn';
import { formatScore, scoreOptions } from './homeworkScale';
import { useHomeworkScale } from './useHomeworkScale';

const SELECT_CLASS =
  'focus-ring tap min-w-24 rounded-control border border-border-strong bg-surface px-2 text-body disabled:cursor-not-allowed disabled:bg-surface-subtle disabled:text-fg-disabled';

/**
 * Ô nhỏ căn giữa trong bảng chấm S09 (artifact, Ra soát 03:48 15/12): 64×36, không mũi tên, số đậm tô màu theo tình trạng
 * (Đã chấm xanh lá, Làm chưa xong cam). Vẫn là danh sách chọn để chỉ chọn được mức đúng thang, bước trong Cài đặt.
 * Cỡ số 16px như artifact: điện thoại text-h3 (16px); laptop cổng GV thang chữ lớn hơn (#1393: h3 = 20px) nên lg:text-body (16px) (Ra soát 04:49).
 */
const BOX_CLASS =
  'focus-ring h-9 w-16 cursor-pointer appearance-none rounded-control border-[1.5px] border-border-strong bg-surface px-1 text-center text-h3 font-bold [text-align-last:center] lg:text-body disabled:cursor-not-allowed disabled:bg-surface-subtle disabled:text-fg-disabled max-md:h-target';

const TONE_CLASS = { success: 'text-success', warning: 'text-warning' } as const;

/** Chỗ điểm bị khoá (tình trạng không cần điểm): ô nét đứt «–» cùng cỡ, rê chuột hiện lý do (artifact S09). */
export function ScoreBoxLocked({ reason }: { reason: string }) {
  return (
    <span
      title={reason}
      className="inline-flex h-9 w-16 items-center justify-center rounded-control border border-dashed border-border bg-surface-subtle text-fg-disabled"
    >
      <span aria-hidden="true">–</span>
      <span className="sr-only">{reason}</span>
    </span>
  );
}

export function ScorePicker({
  value,
  onChange,
  disabled = false,
  label,
  empty = 'Chọn điểm',
  box = false,
  tone,
}: {
  value: number | null;
  onChange: (score: number | null) => void;
  disabled?: boolean;
  /** Tên cho trình đọc màn hình, ví dụ «Điểm của Nguyễn Văn A». */
  label: string;
  empty?: string;
  /** Ô nhỏ căn giữa trong bảng (artifact S09). */
  box?: boolean;
  /** Màu số theo tình trạng bài (chỉ dùng với `box`). */
  tone?: keyof typeof TONE_CLASS | undefined;
}) {
  const scale = useHomeworkScale();
  const options = scale ? scoreOptions(scale) : [];
  return (
    <select
      aria-label={label}
      className={
        box
          ? cn(BOX_CLASS, value === null ? 'text-fg-muted' : tone && TONE_CLASS[tone])
          : SELECT_CLASS
      }
      disabled={disabled || scale === null}
      value={value === null ? '' : String(value)}
      onChange={(event) => onChange(event.target.value === '' ? null : Number(event.target.value))}
    >
      <option value="">{scale === null ? 'Đang tải…' : box ? '—' : empty}</option>
      {options.map((n) => (
        <option key={n} value={String(n)}>
          {formatScore(n)}
        </option>
      ))}
    </select>
  );
}
