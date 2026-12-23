// Báo cáo Khối Kinh doanh theo vai trò (14.5) trên dữ liệu giả CS5: Marketing thấy mọi cơ sở (R-V2-09), Trưởng cơ sở thấy Tổng quan công ty
// và cơ sở mình, nhân viên chỉ thấy Chi tiết cơ sở mình (Q-88), Kế toán không vào được. Link chia sẻ giữ Cơ sở, So với.
// Chỉ bản máy tính: báo cáo chưa có khung điện thoại. Tài khoản giả, chỉ bật công tắc Báo cáo ở CS5 rồi trả lại như cũ.
import { expect, test, type Page } from '@playwright/test';
import pg from 'pg';
import { PASSWORD, enterAs, isPhone } from './helpers';

const DB_URL = process.env.DB_URL ?? '';
test.skip(!PASSWORD || !DB_URL, 'Cần SEED_PASSWORD và DB_URL (bật phân hệ Báo cáo ở CS5).');

const T1 = '/crm/bao-cao-kd/tong-quan';
const T2 = '/crm/bao-cao-kd/co-so';

let before: boolean | null = null;
async function withDb<T>(fn: (db: pg.Client) => Promise<T>): Promise<T> {
  const db = new pg.Client({ connectionString: DB_URL });
  await db.connect();
  try {
    return await fn(db);
  } finally {
    await db.end();
  }
}
test.beforeAll(async () => {
  await withDb(async (db) => {
    const r = await db.query<{ enabled: boolean }>(
      "select enabled from app.feature_flag where module_code = 'BAO_CAO' and branch_id = (select id from app.branch where code = 'CS5')",
    );
    before = r.rows[0]?.enabled ?? null;
    await db.query(
      `insert into app.feature_flag (module_code, branch_id, enabled)
       select 'BAO_CAO', id, true from app.branch where code = 'CS5'
       on conflict (module_code, branch_id) do update set enabled = true`,
    );
  });
});
test.afterAll(async () => {
  await withDb(async (db) => {
    await db.query(
      "update app.feature_flag set enabled = $1 where module_code = 'BAO_CAO' and branch_id = (select id from app.branch where code = 'CS5')",
      [before ?? false],
    );
  });
});

test.beforeEach(({ page }) => {
  test.skip(isPhone(page), 'Báo cáo Kinh doanh chưa có khung điện thoại.');
});

const forbidden = (page: Page) =>
  page.getByRole('heading', { level: 1, name: 'Bạn không có quyền xem trang này' });
const branchChip = (page: Page) => page.getByRole('button', { name: /^Cơ sở / });

test('Marketing: thấy Tổng quan công ty và chọn được mọi cơ sở ở Chi tiết cơ sở', async ({
  page,
}) => {
  await enterAs(page, 'mkt.cs3');
  await page.goto(T1);
  await expect(page.getByRole('heading', { level: 1, name: 'Tổng quan công ty' })).toBeVisible();
  await page.goto(T2);
  await branchChip(page).click();
  const options = page.getByRole('option');
  await expect(options.filter({ hasText: 'CS5' })).toHaveCount(1);
  await expect(options.filter({ hasText: 'CS4' })).toHaveCount(1);
  expect(await options.count()).toBeGreaterThan(1);
});

test('Marketing: link chia sẻ mở đúng Cơ sở và So với ghi trên link', async ({ page }) => {
  await enterAs(page, 'mkt.cs3');
  await page.goto(`${T2}?cs=CS4&so=cung-ky`);
  await expect(branchChip(page)).toContainText('CS4');
  await expect(page.getByRole('button', { name: /So với Cùng kỳ năm trước/ })).toBeVisible();
});

test('Trưởng cơ sở: thấy Tổng quan công ty, Chi tiết cơ sở chỉ có cơ sở mình', async ({ page }) => {
  await enterAs(page, 'truongcs.cs5');
  await page.goto(T1);
  await expect(page.getByRole('heading', { level: 1, name: 'Tổng quan công ty' })).toBeVisible();
  // Link chia sẻ ghi cơ sở khác: vẫn về cơ sở mình.
  await page.goto(`${T2}?cs=CS4`);
  await expect(branchChip(page)).toContainText('CS5');
  await branchChip(page).click();
  await expect(page.getByRole('option')).toHaveCount(1);
});

test('chặn: nhân viên không có Tổng quan công ty, chỉ thấy Chi tiết cơ sở mình', async ({
  page,
}) => {
  await enterAs(page, 'sale.cs5');
  await page.goto('/crm/bao-cao-kd');
  await expect(page).toHaveURL(/\/crm\/bao-cao-kd\/co-so/);
  await expect(branchChip(page)).toContainText('CS5');
  await branchChip(page).click();
  await expect(page.getByRole('option')).toHaveCount(1);
  await page.goto(T1);
  await expect(forbidden(page)).toBeVisible();
});

test('chặn: Kế toán không vào được Báo cáo Kinh doanh', async ({ page }) => {
  await enterAs(page, 'ketoan');
  await page.goto('/crm/bao-cao-kd');
  await expect(page).toHaveURL(/\/crm$/);
  await page.goto(T2);
  await expect(forbidden(page)).toBeVisible();
});

// L-11 mục 7.1 (Code B soi 80%, 22/12): khung báo cáo không giới hạn bề ngang, màn rộng không thừa lề hai bên.
test('Màn rộng 2200: vùng nội dung báo cáo trải hết bề ngang, không thừa lề', async ({ page }) => {
  await enterAs(page, 'mkt.cs3');
  await page.setViewportSize({ width: 2200, height: 900 });
  await page.goto(T1);
  await expect(page.getByRole('heading', { level: 1, name: 'Tổng quan công ty' })).toBeVisible();
  const main = (await page.locator('.bc main.main').boundingBox())!;
  const wrap = (await page.locator('.bc .wrap').boundingBox())!;
  expect(Math.abs(wrap.width - main.width)).toBeLessThanOrEqual(1);
});

// Soi UX chat-soi (23/12): nút «Về CRM» vỡ (icon không cỡ) đẩy cả trang cuộn ngang. Ở 1280 và 1440, trang không cuộn ngang và icon nằm gọn trong nút.
for (const width of [1280, 1440]) {
  test(`Báo cáo KD ${width}px: không cuộn ngang trang, nút «Về CRM» gọn`, async ({ page }) => {
    await page.setViewportSize({ width, height: 900 });
    await enterAs(page, 'mkt.cs3');
    for (const path of [T1, T2]) {
      await page.goto(path);
      // Nút ở thanh trên (khung chính); thanh bên cũng có link «Về CRM».
      const back = page.getByRole('main').getByRole('link', { name: 'Về CRM' });
      await expect(back).toBeVisible();
      const box = await back.boundingBox();
      expect(box?.height ?? 0).toBeLessThanOrEqual(40);
      const overflow = await page.evaluate<number>(
        'document.documentElement.scrollWidth - document.documentElement.clientWidth',
      );
      expect(overflow).toBeLessThanOrEqual(0);
    }
  });
}
