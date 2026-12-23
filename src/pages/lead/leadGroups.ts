// Dựng cây nhóm (Group By ở máy chủ) từ số đếm của lead_group_counts và dòng đã tải của từng nhóm lá.
// Hàm thuần, có kiểm thử. Nhóm lá tải dòng khi người dùng mở; "Xem thêm" tải trang kế tiếp.
import type { TableGroup } from '../../ui/Data';
import { GROUP_FIELD_OF, groupFilter, type LeadFilters } from './leadFilters';
import type { GroupCounts, GroupTreeNode } from './leadTypes';
import type { Leaf } from './useLeadData';

/** Nhãn nhóm: giai đoạn kèm mã như ở cột và Kanban ("C1 Data mới"); khác thì tên máy chủ trả. */
function labelOf(field: string | undefined, key: string | null, label: string | null): string {
  if (!label) return 'Chưa có';
  return field === 'stage' && key ? `${key} ${label}` : label;
}

/** Câu hiện ở nhóm lá chưa mở được dòng. TẠM (#1472, mig 891): khi #1472 gộp thì BỎ hẳn câu này, nhánh `hint` và `filters === null` ở `leaf`. */
const UNSUPPORTED_HINT = 'Chưa mở được danh sách dòng của nhóm này.';

/** Ghép bộ lọc của hai tầng nhóm: giá trị trống của các tầng cộng dồn (`empty_fields`), còn lại tầng sau ghi đè. */
function joinFilters(upper: LeadFilters, lower: LeadFilters): LeadFilters {
  const merged = { ...upper, ...lower };
  const empty = [
    ...((upper.empty_fields as string[] | undefined) ?? []),
    ...((lower.empty_fields as string[] | undefined) ?? []),
  ];
  if (empty.length > 0) merged.empty_fields = empty;
  return merged;
}

export type LeafSpec = { filters: LeadFilters };

export type GroupTreeResult<Row> = {
  tree: TableGroup<Row>[];
  /** Khoá nhóm lá → bộ lọc của nhóm đó (để tải dòng khi mở). */
  specs: Map<string, LeafSpec>;
};

export function buildLeadGroupTree<Row>(
  counts: GroupCounts,
  fields: string[],
  leaves: Record<string, Leaf<Row>>,
  onMore: (key: string, spec: LeafSpec) => void,
  /** Bộ lọc của một nhóm theo trường và khoá; mỗi màn có trường nhóm riêng (mặc định: trường của lead, cơ hội). */
  filterOf: (field: string, key: string) => LeadFilters | null = groupFilter,
): GroupTreeResult<Row> {
  const specs = new Map<string, LeafSpec>();
  const names = fields.map((f) => GROUP_FIELD_OF[f] ?? f);
  const [f1, f2] = names;

  const leaf = (
    key: string,
    label: string,
    count: number,
    filters: LeadFilters | null,
  ): TableGroup<Row> => {
    // Máy chủ chưa có bộ lọc cho trường này (hoặc cho nhóm «Chưa có» của nó): chỉ hiện số đếm, không mở dòng.
    if (filters === null)
      return { key, label, count, children: [], rows: [], hint: UNSUPPORTED_HINT };
    const spec = { filters };
    specs.set(key, spec);
    const data = leaves[key];
    const remaining = data ? data.total - data.rows.length : 0;
    return {
      key,
      label,
      count,
      children: [],
      rows: data?.rows ?? [],
      loading: data?.loading ?? false,
      more:
        data && data.rows.length > 0 && remaining > 0
          ? { remaining, loading: data.loading, onMore: () => onMore(key, spec) }
          : undefined,
    };
  };

  // Cây lồng từ máy chủ (ba hàm Lead, Cơ hội, Phiếu Test từ mig 890): số đếm từng tầng lấy từ máy chủ, không cộng ở giao diện.
  if (counts.tree && names.length > 0) {
    const walk = (nodes: GroupTreeNode[], depth: number, path: string, acc: LeadFilters | null) =>
      nodes.map((n): TableGroup<Row> => {
        const field = names[depth] ?? '';
        const key = `${path}${depth === 0 ? '' : '/'}${depth === 0 ? 'g:' : ''}${field}=${n.key}`;
        const mine = filterOf(field, n.key);
        const filters = acc === null || mine === null ? null : joinFilters(acc, mine);
        const label = labelOf(field, n.key, n.label);
        if (n.children.length === 0) return leaf(key, label, n.count, filters);
        return {
          key,
          label,
          count: n.count,
          children: walk(n.children, depth + 1, key, filters),
          rows: [],
        };
      });
    return { tree: walk(counts.tree, 0, '', {}), specs };
  }

  if (!f2) {
    const tree = counts.groups.map((g) =>
      leaf(`g:${f1}=${g.k1}`, labelOf(f1, g.k1, g.l1), g.count, filterOf(f1 ?? '', g.k1)),
    );
    return { tree, specs };
  }

  const parents = new Map<string, TableGroup<Row>>();
  for (const g of counts.groups) {
    const parentKey = `g:${f1}=${g.k1}`;
    let parent = parents.get(g.k1);
    if (!parent) {
      parent = { key: parentKey, label: labelOf(f1, g.k1, g.l1), count: 0, children: [], rows: [] };
      parents.set(g.k1, parent);
    }
    parent.count += g.count;
    parent.children.push(
      leaf(`${parentKey}/${f2}=${g.k2 ?? ''}`, labelOf(f2, g.k2, g.l2), g.count, {
        ...filterOf(f1 ?? '', g.k1),
        ...filterOf(f2, g.k2 ?? ''),
      }),
    );
  }
  return { tree: [...parents.values()], specs };
}

/** Mọi dòng đã tải của cây nhóm, theo thứ tự hiển thị, ở bất kỳ tầng nào (chọn tất cả, chọn một dòng). */
export function collectGroupRows<Row>(tree: TableGroup<Row>[]): Row[] {
  return tree.flatMap((g) => [...g.rows, ...collectGroupRows(g.children)]);
}
