import { useContext } from 'react';
import { useAccess } from '../nav/AccessContext';
import { OpenMenuContext } from './openMenuContext';

/**
 * Chip «Cơ sở: CSx» ở đầu danh sách trên điện thoại: ô «Cơ sở đang xem» nằm trong ngăn menu nên không có chip này thì
 * danh sách bị lọc mà không thấy dấu hiệu. Bấm chip mở ngăn menu để đổi. Laptop đã thấy ô chọn ở thanh trên.
 */
export function ViewBranchChip({ branchId }: { branchId: string | null }) {
  const access = useAccess();
  const openMenu = useContext(OpenMenuContext);
  const branch = branchId ? access.pickableBranches.find((b) => b.id === branchId) : undefined;
  if (!branch) return null;
  return (
    <button
      type="button"
      onClick={openMenu}
      className="focus-ring inline-flex h-control-sm items-center self-start rounded-full border border-brand-200 bg-brand-50 px-2.5 text-caption font-medium text-brand-800 lg:hidden"
    >
      Cơ sở: {branch.code}
    </button>
  );
}
