// Bảng trống khi đang lọc một cơ sở ở ô «Cơ sở đang xem» (rà dữ liệu thật 23/12): câu chung «Chưa có lead» làm người dùng
// tưởng hệ thống mất dữ liệu. Ghi rõ đang xem cơ sở nào và cho nút về «Tất cả cơ sở».
import { ALL_BRANCHES } from './access';
import type { BranchRow } from './accessData';

export type EmptyMessage = {
  title: string;
  hint: string;
  action?: { label: string; onClick: () => void } | undefined;
};

export function branchAwareEmpty(
  base: EmptyMessage,
  /** Tên dòng dùng trong câu, ví dụ «lead», «cơ hội», «phiếu test». */
  noun: string,
  branchFilter: string | null,
  branches: BranchRow[],
  setSelectedBranch: (value: string) => void,
): EmptyMessage {
  if (branchFilter === null) return base;
  const b = branches.find((x) => x.id === branchFilter);
  const name = b ? `${b.code} ${b.name}` : 'cơ sở đang chọn';
  return {
    title: `Không có ${noun} ở ${name}`,
    hint: 'Đang xem một cơ sở (ô «Cơ sở đang xem» ở thanh trên). Chọn «Tất cả cơ sở» để xem mọi cơ sở.',
    action: { label: 'Xem tất cả cơ sở', onClick: () => setSelectedBranch(ALL_BRANCHES) },
  };
}
