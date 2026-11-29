// Trang chủ CRM bản rút gọn (CHUNG-14, canvas 1bcc): ba ô đếm, «Gấp nhất», «Xem tất cả» mở «Việc của tôi».
// Chỉ đọc, không ghi gì vào DB; dữ liệu cho bài «Gấp nhất» trả giả ở trình duyệt để không phụ thuộc bài khác.
import { expect, test } from '@playwright/test';
import { PASSWORD, enterAs, expectAccessible, isPhone } from './helpers';

test.skip(!PASSWORD, 'Cần SEED_PASSWORD (tài khoản giả).');

test('sale.cs5: Trang chủ gọi list_my_work thật, hiện ba ô đếm và mở được Việc của tôi', async ({
  page,
}) => {
  await enterAs(page, 'sale.cs5');
  await expect(page.getByRole('heading', { level: 1, name: 'Trang chủ' })).toBeVisible();
  for (const label of ['Làm ngay', 'Hôm nay', 'Sắp tới']) {
    await expect(page.getByRole('term').filter({ hasText: label })).toBeVisible();
  }
  await expect(page.getByRole('term').filter({ hasText: 'Làm ngay' }).locator('..')).toHaveText(
    /\d/,
  );
  await expectAccessible(page);
  await page.getByRole('link', { name: 'Xem tất cả' }).click();
  await expect(page).toHaveURL(/\/crm\/viec-cua-toi$/);
});

test('«Gấp nhất»: việc làm ngay đứng trước, máy tính bốn dòng, điện thoại ba dòng', async ({
  page,
}) => {
  const work = (n: number, urgency: 'NOW' | 'TODAY') => ({
    signal: 'TEST',
    entity_type: 'PLACEMENT_TEST',
    entity_id: `00000000-0000-0000-0000-00000000000${n}`,
    urgency,
    title: `Việc giả ${n}`,
    why: 'Phiếu test giả',
    due_at: null,
    owner_name: null,
    branch_code: 'CS5',
  });
  await page.route('**/rest/v1/rpc/list_my_work', (route) =>
    route.fulfill({
      headers: { 'access-control-allow-origin': '*' },
      json: {
        counts: { now: 1, today: 3, soon: 0 },
        total_cards: 1,
        cards: [
          {
            group_key: 'k',
            parent_id: null,
            parent_name: 'Phụ huynh Giả',
            phone: null,
            urgency: 'NOW',
            items: [work(1, 'TODAY'), work(2, 'NOW'), work(3, 'TODAY'), work(4, 'TODAY')],
          },
        ],
      },
    }),
  );
  await enterAs(page, 'sale.cs5');
  const urgent = page.getByRole('region', { name: 'Gấp nhất' });
  await expect(urgent.getByRole('listitem')).toHaveCount(isPhone(page) ? 3 : 4);
  await expect(urgent.getByRole('listitem').first()).toContainText('Việc giả 2');
  await expect(urgent.getByRole('link', { name: 'Mở: Việc giả 2, Phụ huynh Giả' })).toHaveAttribute(
    'href',
    '/crm/phieu-kiem-tra/00000000-0000-0000-0000-000000000002',
  );
});
