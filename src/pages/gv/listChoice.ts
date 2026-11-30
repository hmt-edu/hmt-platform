// Dùng chung cho các màn danh sách cổng Giáo viên trên khuôn K03 khi hàm máy chủ nhận ít lựa chọn hơn khuôn cho phép,
// và dựng nhóm từ số đếm của máy chủ.
import type { ListState } from '../../list/types';
import type { TableGroup } from '../../ui/Data';

export type ServerGroup = { key: string | null; name?: string | null; count: number };

/**
 * Mỗi bộ lọc một giá trị (trừ các nhóm trong `multi`) và một trường nhóm: lựa chọn mới thay lựa chọn cũ cùng loại,
 * để chip trên màn luôn đúng với dữ liệu đang xem.
 */
export function singleChoice(
  previous: ListState,
  next: ListState,
  multi: readonly string[] = [],
): ListState {
  const quick = Object.fromEntries(
    Object.entries(next.quick).map(([key, values]) => {
      if (values.length <= 1 || multi.includes(key)) return [key, values];
      const added = values.filter((v) => !(previous.quick[key] ?? []).includes(v));
      return [key, [added.at(-1) ?? values.at(-1)!]];
    }),
  );
  const group =
    next.group.length > 1
      ? [next.group.find((g) => !previous.group.includes(g)) ?? next.group.at(-1)!]
      : next.group;
  return { ...next, quick, group };
}

/** Nhóm của trang đang xem; số mỗi nhóm là số máy chủ đếm trên toàn tập đã lọc. */
export function serverGroupTree<Row extends { group_key?: string | null }>(
  rows: Row[],
  groups: ServerGroup[],
  label: (group: ServerGroup) => string,
): TableGroup<Row>[] {
  return groups.flatMap((g) => {
    const mine = rows.filter((r) => (r.group_key ?? null) === g.key);
    return mine.length === 0
      ? []
      : [{ key: g.key ?? '', label: label(g), count: g.count, children: [], rows: mine }];
  });
}
