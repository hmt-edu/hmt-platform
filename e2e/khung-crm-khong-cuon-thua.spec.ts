// Chat 09:37 29/12: mở nhiều nhóm menu trái thì cả trang CRM dài hơn màn (thừa khoảng trắng dưới, hai thanh cuộn, menu
// trái cụt, tiêu đề bảng đè thanh trên). Gốc: chữ ẩn sr-only «(lối tắt)» (absolute) trong vùng cuộn menu không có position
// nên nằm ngoài đáy menu và kéo trang dài ra. Bài này mở HẾT nhóm menu rồi đo: màn danh sách vừa khít khung nhìn.
import { expect, test, type Page } from '@playwright/test';
import { enterAsAdmin } from './helpers';

const VIEWPORTS = [
  { width: 1280, height: 720 }, // allow-number: khổ laptop Q-195
  { width: 1440, height: 900 }, // allow-number: khổ màn rộng Q-195
];
// Sắp hết giờ sau cờ SAP_HET_GIO (tắt mặc định, spec sap-het-gio bật rồi tắt): thay bằng Ghi danh, cùng khuôn danh sách.
// Chữ ẩn được gắn vào menu ở mọi màn, nên lỗi gốc (không riêng Sắp hết giờ) vẫn được thử.
const SCREENS = ['/crm/ghi-danh', '/crm/lead', '/crm/co-hoi', '/crm/lop'];

/** Bấm mọi nút nhóm menu đang đóng (cả nhóm con mới hiện ra sau khi mở nhóm cha) tới khi không còn nhóm nào đóng. */
async function openAllMenuGroups(page: Page) {
  const nav = page.getByRole('navigation', { name: /menu/i }).first();
  await expect(nav).toBeVisible();
  for (let round = 0; round < 10; round += 1) {
    const closed = nav.locator('button[aria-expanded="false"]');
    const count = await closed.count();
    if (count === 0) return;
    for (let i = 0; i < count; i += 1) await closed.first().click();
  }
}

async function pageOverflow(page: Page): Promise<{ scroll: number; inner: number }> {
  // Chuỗi JS chạy trong trình duyệt (cấu hình TypeScript của e2e không có kiểu DOM).
  return page.evaluate<{ scroll: number; inner: number }>(
    `({ scroll: document.documentElement.scrollHeight, inner: window.innerHeight })`,
  );
}

test('mở hết nhóm menu: trang danh sách CRM không dài hơn khung nhìn (không thanh cuộn thứ hai)', async ({
  page,
}) => {
  test.skip(test.info().project.name !== 'may-tinh', 'Menu trái chỉ có ở máy tính.');
  test.setTimeout(180_000);
  await enterAsAdmin(page, 'quantri.cs5');
  for (const vp of VIEWPORTS) {
    await page.setViewportSize(vp);
    for (const path of SCREENS) {
      await page.goto(path);
      await expect(page.locator('main h1').first()).toBeVisible();
      await openAllMenuGroups(page);
      // Lối tắt «(lối tắt)» chỉ có khi cờ Sắp hết giờ bật; để bài không phụ thuộc cờ, gắn thêm một chữ ẩn sr-only vào mục
      // cuối menu (đúng cảnh gây lỗi: chữ ẩn nằm dưới đáy vùng cuộn menu).
      await page.evaluate(`(() => {
        const links = document.querySelectorAll('aside nav a');
        const s = document.createElement('span');
        s.className = 'sr-only';
        s.textContent = '(chữ ẩn thử)';
        links[links.length - 1].appendChild(s);
      })()`);
      const m = await pageOverflow(page);
      expect(m.scroll, `${path} ở ${vp.width}x${vp.height}`).toBeLessThanOrEqual(m.inner);
      // Tiêu đề bảng dính (z-10) xếp lớp trong hộp bảng, không đè thanh trên.
      const isolation = await page.evaluate<string>(
        `getComputedStyle(document.querySelector('main [role=region]')).isolation`,
      );
      expect(isolation, path).toBe('isolate');
    }
  }
});
