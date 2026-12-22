// UX-K02 nhóm B (Chat 13:17 22/12): các danh sách CRM có lọc Cơ sở ở máy chủ phải lấy ô «Cơ sở đang xem» ở thanh trên làm phạm vi
// (withViewBranch) và hiện chip cơ sở trên điện thoại (ViewBranchChip). Bài này chặn màn bị bỏ sót khi sửa sau.
// Không áp (Chat chốt): Việc chờ duyệt, Người dùng (lọc theo cơ sở có thể làm sót việc cần duyệt); Lên khối có luật riêng (#1602).
import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';

/** Mỗi tệp: số danh sách (ListScreen) trong tệp, mỗi danh sách một lần dùng chip. */
const SCREENS: [string, number][] = [
  ['src/pages/bao-gia/QuotationListPage.tsx', 1],
  ['src/pages/don-hang/OrderListPage.tsx', 1],
  ['src/pages/phieu-thu/ReceiptListPage.tsx', 1],
  ['src/pages/phieu-chi/VoucherListPage.tsx', 1],
  ['src/pages/thu-tien/TreasuryListPages.tsx', 2],
  ['src/pages/so-du/BalanceListPage.tsx', 1],
  ['src/pages/khach-hang/CustomerListPages.tsx', 2],
  ['src/pages/doi-soat/ReceiptReconcilePage.tsx', 1],
  ['src/pages/tai-tuc/UpsaleListPage.tsx', 1],
  ['src/pages/tai-tuc/ReconcilePage.tsx', 1],
  ['src/pages/ticket/TicketListPage.tsx', 1],
  ['src/pages/phieu/TaskListPage.tsx', 1],
  ['src/pages/ho-so-day/TeachingProfilePage.tsx', 1],
  ['src/pages/tai-khoan-hoc-sinh/StudentAccountPage.tsx', 1],
  ['src/pages/tai-khoan-phu-huynh/ParentAccountPage.tsx', 1],
];

const count = (text: string, word: string) => text.split(word).length - 1;

describe('UX-K02 nhóm B: danh sách theo ô «Cơ sở đang xem»', () => {
  it.each(SCREENS)('%s: bộ lọc gửi máy chủ qua withViewBranch, có chip cơ sở', (path, lists) => {
    const src = readFileSync(path, 'utf8');
    expect(count(src, '<ListScreen')).toBe(lists);
    expect(count(src, 'withViewBranch(')).toBe(lists);
    expect(count(src, '<ViewBranchChip ')).toBe(lists);
  });
});
