// Ô chọn điểm BTVN (thang và bước lấy từ Cài đặt, mig 875): danh sách «0,5 … 10». Dùng ở mọi màn chấm BTVN của cổng Giáo viên.
import { formatScore, scoreOptions } from './homeworkScale';
import { useHomeworkScale } from './useHomeworkScale';

const SELECT_CLASS =
  'focus-ring tap min-w-24 rounded-control border border-border-strong bg-surface px-2 text-body disabled:cursor-not-allowed disabled:bg-surface-subtle disabled:text-fg-disabled';

export function ScorePicker({
  value,
  onChange,
  disabled = false,
  label,
  empty = 'Chọn điểm',
}: {
  value: number | null;
  onChange: (score: number | null) => void;
  disabled?: boolean;
  /** Tên cho trình đọc màn hình, ví dụ «Điểm của Nguyễn Văn A». */
  label: string;
  empty?: string;
}) {
  const scale = useHomeworkScale();
  const options = scale ? scoreOptions(scale) : [];
  return (
    <select
      aria-label={label}
      className={SELECT_CLASS}
      disabled={disabled || scale === null}
      value={value === null ? '' : String(value)}
      onChange={(event) => onChange(event.target.value === '' ? null : Number(event.target.value))}
    >
      <option value="">{scale === null ? 'Đang tải…' : empty}</option>
      {options.map((n) => (
        <option key={n} value={String(n)}>
          {formatScore(n)}
        </option>
      ))}
    </select>
  );
}
