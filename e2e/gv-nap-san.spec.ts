// D-30-16: vào cổng Giáo viên rồi để yên thì mã các màn khác được tải sẵn (bản build thật mới chia tệp theo màn).
import { expect, test } from '@playwright/test';
import { loginStaffUntil, PASSWORD } from './helpers';

test.skip(!PASSWORD, 'Cần SEED_PASSWORD.');
// KHO 5.12: màn tạm gỡ khỏi cổng Giáo viên (đường cũ về Trang chủ), mã giữ để làm lại; bỏ dòng này khi dựng lại.
test.skip(true, 'Màn tạm gỡ (KHO 5.12)');

test('cổng Giáo viên nạp sẵn mã màn Báo cáo khi chưa mở màn đó', async ({ page }) => {
  const scripts: string[] = [];
  page.on('request', (r) => {
    if (r.resourceType() === 'script') scripts.push(r.url());
  });
  await loginStaffUntil(page, 'gv.cs5', /\/gv$/);
  await expect
    .poll(() => scripts.some((u) => u.includes('/TeacherReportPage-')), { timeout: 20_000 })
    .toBe(true);
});
