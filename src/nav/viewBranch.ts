// Ô «Cơ sở đang xem» ở thanh trên lọc danh sách Lead, Cơ hội, Phiếu Test, Lớp, Ghi danh, Buổi học (danh sách, Kanban, đếm nhóm, Xuất).

/** Mã không trùng cơ sở nào: dùng khi ô trên và bộ lọc Cơ sở chọn hai cơ sở khác nhau. */
const NO_BRANCH = '00000000-0000-0000-0000-000000000000';

/**
 * Thêm cơ sở đang xem vào bộ lọc gửi máy chủ (khoá `branch_id`). Người dùng đã lọc Cơ sở khác trong Filters thì hai
 * điều kiện cùng đúng là không dòng nào: ô trên chỉ thu hẹp, không thay điều kiện của Filters.
 */
export function withViewBranch<T extends Record<string, unknown>>(
  filters: T,
  branchId: string | null | undefined,
): T {
  if (!branchId) return filters;
  const own = filters.branch_id;
  return { ...filters, branch_id: own === undefined || own === branchId ? branchId : NO_BRANCH };
}
