import { useQuery } from '@tanstack/react-query';
import { useDb } from '../../lib/db';

/** Tham số Cài đặt: mã cơ sở không đưa vào báo cáo Khối Kinh doanh (mig 926, mặc định Hội sở CS3). */
export const EXCLUDED_BRANCHES_KEY = 'bc_excluded_branches';

/** Tách chuỗi tham số «CS3, cs5» thành tập mã viết hoa; bỏ khoảng trắng và ô rỗng. */
export function parseBranchCodes(value: string | null | undefined): Set<string> {
  return new Set(
    (value ?? '')
      .split(',')
      .map((x) => x.trim().toUpperCase())
      .filter((x) => x !== ''),
  );
}

/** Bỏ các cơ sở có mã trong tập (giữ thứ tự). */
export function withoutExcluded<T extends { code: string }>(list: T[], excluded: Set<string>): T[] {
  return list.filter((b) => !excluded.has(b.code.toUpperCase()));
}

/**
 * Tập mã cơ sở bị bỏ khỏi báo cáo KD. Chưa tải xong thì trả null (khung chưa cho chọn cơ sở, tránh gọi số của cơ sở bị bỏ).
 * Đọc lỗi thì coi như không bỏ cơ sở nào: máy chủ vẫn chặn (app.bckd_scope).
 */
export function useExcludedBranches(): Set<string> | null {
  const supabase = useDb();
  const query = useQuery({
    queryKey: ['setting-text', EXCLUDED_BRANCHES_KEY],
    queryFn: async () => {
      const { data, error } = (await supabase
        .schema('app')
        .rpc('get_setting', { p_key: EXCLUDED_BRANCHES_KEY })) as { data: unknown; error: unknown };
      return error ? '' : typeof data === 'string' ? data : '';
    },
    staleTime: Infinity,
  });
  return query.data == null ? null : parseBranchCodes(query.data);
}

/**
 * Soi UX Báo cáo dòng 14: ghi dưới ô chọn Cơ sở vì sao thiếu cơ sở (ví dụ Hội sở CS3).
 * Chỉ nêu cơ sở người dùng được xem mà tham số bỏ khỏi báo cáo; không có thì null (không hiện dòng ghi).
 */
export function excludedNote<T extends { code: string }>(
  visible: T[],
  excluded: Set<string> | null,
  label: (b: T) => string,
): string | null {
  if (!excluded) return null;
  const names = visible.filter((b) => excluded.has(b.code.toUpperCase())).map(label);
  return names.length === 0
    ? null
    : `Không gồm ${names.join(', ')}: không đưa vào báo cáo Kinh doanh theo Tham số.`;
}
