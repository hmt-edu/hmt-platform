// Chữ tắt của tên người cho ô chữ tắt cổng Giáo viên (GvAvatar).

/** Chữ tắt của một tên người: chữ đầu của hai từ cuối («Phạm Ngọc Nam» → «NN»). Rỗng thì «?». */
export function initialsOf(name: string): string {
  const words = name
    .replace(/\(.*?\)/g, '')
    .trim()
    .split(/\s+/)
    .filter(Boolean);
  const text = words
    .slice(-2)
    .map((w) => w[0]?.toUpperCase() ?? '')
    .join('');
  return text || '?';
}
