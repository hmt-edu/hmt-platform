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
  // Artifact S01 không có ô cơ sở trên thanh trên.
  await expect(page.getByRole('banner').getByText(/^CS5 /).and(page.locator('p'))).toHaveCount(0);
  for (const width of [1440, 1800, 2150]) {
    await page.setViewportSize({ width, height: 900 });
    await expect(heading(/Lịch dạy hôm nay/)).toBeVisible();
    // Hai khoảng trống quanh nội dung (thanh bên rộng bằng nhãn menu cộng hai lề của nó) phải bằng nhau.
    const nav = (await page
      .getByRole('navigation', { name: 'Menu Cổng giáo viên' })
      .boundingBox())!;
    const first = (await heading(/Lịch dạy hôm nay/).boundingBox())!;
    const last = (await heading('Truy cập nhanh').boundingBox())!;
    const left = first.x - (nav.x * 2 + nav.width);
    const right = width - (last.x + last.width);
    expect(Math.abs(left - right), `${width}: hai bên`).toBeLessThanOrEqual(24);
    // Phương án A (Chat 20:07 16/12): ba cột cao bằng nhau; cột ba là Thông báo trên, Truy cập nhanh dưới.
    const one = (await heading(/Lịch dạy hôm nay/).boundingBox())!;
    const two = (await heading(/Công việc cần xử lý/).boundingBox())!;
    expect(Math.abs(one.height - two.height), `${width}: Công việc`).toBeLessThanOrEqual(1);
    const notices = (await heading('Thông báo').boundingBox())!;
    const quick = (await heading('Truy cập nhanh').boundingBox())!;
    expect(Math.abs(notices.y - one.y), `${width}: Thông báo cùng đỉnh`).toBeLessThanOrEqual(1);
    expect(
      Math.abs(quick.y + quick.height - (one.y + one.height)),
      `${width}: Truy cập nhanh cùng đáy`,
    ).toBeLessThanOrEqual(1);
  }
});

test('Lịch dạy theo canvas: hàng tên thứ ở Tháng, một ngày ở Ngày, ba nút lọc chỉ ở Danh sách', async ({
  page,
}) => {
  test.skip(isPhone(page), 'điện thoại dùng bố cục riêng');
  await loginStaffUntil(page, 'gv.cs5', /\/gv$/);
  await page.goto('/gv/lich');
  const span = page.getByRole('group', { name: 'Khoảng lịch' });
  // Q3: kiểu Lịch không có ba nút lọc; Danh sách giữ.
  for (const name of ['Filters', 'Group By', 'Favorites'])
    await expect(page.getByRole('button', { name, exact: true })).toHaveCount(0);
  await span.getByRole('button', { name: 'Tháng' }).click();
  await expect(page.getByRole('columnheader', { name: 'CN' })).toBeVisible();
  await span.getByRole('button', { name: 'Ngày' }).click();
  await expect(page.getByText(/^(Thứ \S+|Chủ Nhật) \d\d\/\d\d\/\d{4}$/)).toBeVisible();
  await page.getByRole('button', { name: 'Danh sách', exact: true }).click();
  // Cột của bảng kiểm ở gv-lich-day (bài đó tự dựng buổi); ở đây tuần này có thể không có buổi nào.
  // Artifact S02b: Filters, Group By, Favorites gộp MỘT bảng xổ ở ⌄ của ô tìm (không còn ba nút rời).
  await expect(page.getByRole('button', { name: 'Filters, Group By, Favorites' })).toBeVisible();
});

// Đổi từ «không cuộn trang» (L16): anh Trường chốt 15/12 (QUYET-DINH-ANH.md, mục 15/12 02:56) dùng thang chữ đầy đủ như artifact
// (thân 16px), nên Trang chủ ở laptop thấp được phép cuộn dọc. Điều còn phải đúng: cuộn tới đáy thấy đủ các khối, không bị cắt.
// Chat 23:18 15/12, 20:07 16/12 (phương án A): Trang chủ laptop vừa một màn, ba cột Lịch dạy | Công việc | Thông báo + Truy cập nhanh.
test('Trang chủ ở laptop thấp 1366x768: không cuộn trang, bốn khối nằm trọn trong màn', async ({
  page,
}) => {
  test.skip(isPhone(page), 'điện thoại một cột, cuộn trang');
  await page.setViewportSize({ width: 1366, height: 768 });
  await loginStaffUntil(page, 'gv.cs5', /\/gv$/);
  await expect(page.getByRole('region', { name: /Lịch dạy hôm nay/ })).toBeInViewport({ ratio: 1 });
  await expect(page.getByRole('region', { name: /Công việc cần xử lý/ })).toBeInViewport({
    ratio: 1,
  });
  await expect(page.getByRole('region', { name: 'Truy cập nhanh' })).toBeInViewport({ ratio: 1 });
  await expect(page.getByRole('region', { name: 'Thông báo' })).toBeInViewport({ ratio: 1 });
  expect(
    await page.evaluate<number>('document.documentElement.scrollHeight - window.innerHeight'),
  ).toBeLessThanOrEqual(0);
});

// Lỗi tái hiện (staging 15/12 sau #1393): ở màn thấp (cao ≤ 820, như laptop anh Trường 1470×767) số khối «Tổng quan» còn lớp thu gọn
// của L16 nên chỉ 20px, trong khi màn cao là 34px; nhãn «Điểm nhận xét trung bình» xuống hai dòng đẩy số cột đó lệch xuống.
test('Trang chủ ở laptop thấp: số Tổng quan cùng cỡ như màn cao, năm số thẳng hàng', async ({
  page,
}) => {
  test.skip(isPhone(page), 'điện thoại hai cột');
  await loginStaffUntil(page, 'gv.cs5', /\/gv$/);
  const overview = page.getByRole('region', { name: /Tổng quan lớp học/ });
  const numbers = overview.locator('dd > span.font-display');
  // Đo bằng chuỗi (thư mục e2e không có kiểu DOM), như khung-trang-cau-hinh.spec.ts.
  const measure = () =>
    page.evaluate<{ size: string; top: number }[]>(`[...document.querySelectorAll(
      'section[aria-labelledby=gv-overview] dd > span.font-display')].map((e) => ({
        size: getComputedStyle(e).fontSize,
        top: Math.round(e.getBoundingClientRect().top),
      }))`);
  await page.setViewportSize({ width: 1440, height: 900 });
  await expect(numbers).toHaveCount(5);
  const tall = await measure();
  await page.setViewportSize({ width: 1366, height: 768 });
  await expect(numbers).toHaveCount(5);
  const low = await measure();
  expect(low.map((n) => n.size)).toEqual(tall.map((n) => n.size));
  for (const n of low) expect(Math.abs(n.top - low[0]!.top)).toBeLessThanOrEqual(2);
});

test('Chuông: «Xem tất cả thông báo» mở trang Thông báo (GV19)', async ({ page }) => {
  test.skip(isPhone(page), 'điện thoại dùng thanh dưới');
  await loginStaffUntil(page, 'gv.cs5', /\/gv$/);
  await page.getByRole('button', { name: /^Thông báo/ }).click();
  await page.getByRole('link', { name: 'Xem tất cả thông báo' }).click();
  await expect(page).toHaveURL(/\/gv\/thong-bao$/);
  await expect(page.getByRole('heading', { level: 1, name: 'Thông báo' })).toBeVisible();
  await expect(page.getByRole('button', { name: 'Đánh dấu tất cả đã đọc' })).toBeVisible();
});
