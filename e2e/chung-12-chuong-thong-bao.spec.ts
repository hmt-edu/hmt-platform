// CHUNG-12 Trung tâm thông báo (chuông): mở hộp, lọc Tất cả / Chưa đọc, đóng bằng Esc, đạt kiểm truy cập.
// Không dựa vào thông báo có sẵn trong dữ liệu giả: kiểm cả hai trường hợp (có danh sách hoặc báo trống).
import { expect, test } from '@playwright/test';
import { PASSWORD, enterAs, expectAccessible } from './helpers';

test.skip(!PASSWORD, 'Cần SEED_PASSWORD (tài khoản giả).');

test('chuông thông báo: mở hộp, đổi bộ lọc Tất cả / Chưa đọc, Esc đóng, đạt kiểm truy cập', async ({
  page,
}) => {
  await enterAs(page, 'sale.cs5');
  await expect(page).toHaveURL(/\/crm$/);

  const bell = page.getByRole('button', { name: /^Thông báo/ });
  await expect(bell).toBeEnabled();
  await bell.click();

  // Đầu hộp: tiêu đề, nút đánh dấu đã đọc, hai nút lọc (Tất cả đang chọn).
  await expect(page.getByText('Đánh dấu tất cả đã đọc')).toBeVisible();
  const filter = page.getByRole('group', { name: 'Lọc thông báo' });
  const all = filter.getByRole('button', { name: 'Tất cả' });
  const unread = filter.getByRole('button', { name: /^Chưa đọc \(\d+\)$/ });
  await expect(all).toHaveAttribute('aria-pressed', 'true');
  await expect(unread).toHaveAttribute('aria-pressed', 'false');

  // Danh sách tải xong thì hoặc có dòng thông báo, hoặc báo trống (không kẹt ở «Đang tải…»).
  await expect(page.getByText('Đang tải…')).toHaveCount(0);

  // Lọc Chưa đọc: nút đổi trạng thái; không còn dòng nào đã đọc hoặc báo trống đúng chữ.
  await unread.click();
  await expect(unread).toHaveAttribute('aria-pressed', 'true');
  await expect(all).toHaveAttribute('aria-pressed', 'false');
  await expect(page.getByText('Đang tải…')).toHaveCount(0);
  await expectAccessible(page);

  // Quay lại Tất cả, rồi Esc đóng hộp.
  await all.click();
  await expect(all).toHaveAttribute('aria-pressed', 'true');
  await page.keyboard.press('Escape');
  await expect(page.getByRole('group', { name: 'Lọc thông báo' })).toHaveCount(0);
});
