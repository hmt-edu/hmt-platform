// Thành phần riêng cổng Giáo viên (/gv): ô chữ tắt tròn cỡ lớn (PN, 8A…) ở tiêu đề lớp, hồ sơ học sinh, danh sách học sinh.
// Dựng theo artifact «Trải nghiệm luồng» (anh giao 09:23 14/12; Chat chốt 11:12 phương án thành phần GvXxx). Avatar chung giữ nguyên.
import { cn } from './cn';
import { initialsOf } from './gvInitials';

const SIZES = {
  sm: 'size-8 text-caption',
  // Dòng danh sách học sinh của buổi (artifact S03b: ô 38px).
  list: 'size-9.5 text-caption',
  md: 'size-10 text-body',
  lg: 'size-14 text-h4',
  xl: 'size-20 text-h2',
} as const;

/**
 * `name`: tên người, tự lấy chữ tắt. `text`: chữ tắt cho sẵn (lớp «8A»), ưu tiên hơn `name`.
 * Chữ vẽ bằng CSS (không nằm trong DOM) để trình đọc màn hình và axe không đọc trùng với tên bên cạnh.
 */
export function GvAvatar({
  name,
  text,
  size = 'md',
  tone = 'brand',
  square = false,
}: {
  name?: string;
  text?: string;
  size?: keyof typeof SIZES;
  tone?: 'brand' | 'info' | 'success' | 'dark' | 'solid';
  /** Ô vuông bo góc (đầu trang Lớp chi tiết, artifact «8A»); mặc định tròn. */
  square?: boolean;
}) {
  const initials = text ?? initialsOf(name ?? '');
  return (
    <span
      aria-hidden="true"
      data-initials={initials}
      className={cn(
        'flex shrink-0 items-center justify-center font-bold before:content-[attr(data-initials)]',
        square ? 'rounded-card' : 'rounded-full',
        tone === 'brand' && 'bg-brand-100 text-brand-800',
        tone === 'info' && 'bg-info-subtle text-on-info-subtle',
        tone === 'solid' && 'bg-brand-600 text-neutral-0',
        tone === 'dark' && 'bg-neutral-900 text-neutral-0',
        tone === 'success' && 'bg-success-subtle text-on-success-subtle',
        SIZES[size],
      )}
    />
  );
}
