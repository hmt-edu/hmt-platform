// UX-K02 (Chat 15:06 22/12): Điểm danh trong ngày theo ô «Cơ sở đang xem» ở thanh trên, đổi ô thì bảng đổi theo.
// Lỗi cũ: ô trên chỉ được chép một lần vào bộ lọc lúc mở màn (rồi được nhớ lại), đổi ô sau đó bảng không theo.
import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';

const src = readFileSync('src/pages/diem-danh/AttendancePage.tsx', 'utf8');

describe('Điểm danh trong ngày theo ô «Cơ sở đang xem»', () => {
  it('bộ lọc gửi máy chủ đi qua withViewBranch, có chip cơ sở', () => {
    expect(src).toContain('withViewBranch(attendanceFilters(');
    expect(src).toContain('<ViewBranchChip branchId={viewBranch} />');
  });
  it('không còn chép ô trên vào bộ lọc lúc mở màn', () => {
    expect(src).not.toContain('access.selectedBranch');
  });
});
