// Chữ tắt của tên người cho ô chữ tắt cổng Giáo viên (GvAvatar).

/**
 * Chữ tắt của một tên người: chữ đầu của HỌ và chữ đầu của TÊN (từ đầu và từ cuối; «Phan Bảo Ngọc» → «PN», artifact S03;
 * Chat 10:50 17/12). Một từ thì một chữ. Rỗng thì «?».
 */
export function initialsOf(name: string): string {
  const words = name
    .replace(/\(.*?\)/g, '')
    .trim()
    .split(/\s+/)
    .filter(Boolean);
  const picked = words.length > 1 ? [words[0], words[words.length - 1]] : words;
  const text = picked.map((w) => w?.[0]?.toUpperCase() ?? '').join('');
  return text || '?';
}
