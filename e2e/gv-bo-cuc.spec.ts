// RS-511 B2, B3 (KHO 5.13a): nội dung cổng Giáo viên căn giữa khi màn rộng; hai thẻ cùng hàng ở Trang chủ cao bằng nhau.
import { expect, test } from '@playwright/test';
import { isPhone, loginStaffUntil, PASSWORD } from './helpers';

test.skip(!PASSWORD, 'Cần SEED_PASSWORD.');

test('Trang chủ ở 1440, 1800, 2150: không dồn trái, thẻ cùng hàng cao bằng nhau', async ({
  page,
}) => {
  test.skip(isPhone(page), 'điện thoại một cột');
  await loginStaffUntil(page, 'gv.cs5', /\/gv$/);
  const heading = (name: string | RegExp) => page.getByRole('region', { name });
  for (const width of [1440, 1800, 2150]) {
    await page.setViewportSize({ width, height: 900 });
    await expect(heading(/Lịch dạy hôm nay/)).toBeVisible();
    // Hai khoảng trống quanh nội dung (thanh bên rộng bằng nhãn menu cộng hai lề của nó) phải bằng nhau.
    const nav = (await page
      .getByRole('navigation', { name: 'Menu Cổng Giáo viên' })
      .boundingBox())!;
    const first = (await heading(/Lịch dạy hôm nay/).boundingBox())!;
    const last = (await heading(/Công việc cần xử lý/).boundingBox())!;
    const left = first.x - (nav.x * 2 + nav.width);
    const right = width - (last.x + last.width);
    expect(Math.abs(left - right), `${width}: hai bên`).toBeLessThanOrEqual(24);
    for (const [a, b] of [
      [/Lịch dạy hôm nay/, /Công việc cần xử lý/],
      [/Thông báo/, /Truy cập nhanh/],
    ] as const) {
      const one = (await heading(a).boundingBox())!;
      const two = (await heading(b).boundingBox())!;
      expect(Math.abs(one.height - two.height), `${width}: ${b.source}`).toBeLessThanOrEqual(1);
    }
  }
});
