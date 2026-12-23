// Menu Báo cáo một mục (14.6, anh chốt 20:23 21/12): mục «Báo cáo» mở khung Báo cáo Khối Kinh doanh ở tab mới, khung tự chuyển tới
// loại báo cáo người dùng được xem; Kế toán không thấy mục. Chỉ bản máy tính (báo cáo chưa có khung điện thoại).
// Tài khoản giả, chỉ bật công tắc Báo cáo ở CS5 rồi trả lại như cũ.
import { expect, test, type Page } from '@playwright/test';
import pg from 'pg';
import { PASSWORD, enterAs, isPhone, openCrmMenu } from './helpers';

const DB_URL = process.env.DB_URL ?? '';
test.skip(!PASSWORD || !DB_URL, 'Cần SEED_PASSWORD và DB_URL (bật phân hệ Báo cáo ở CS5).');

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

/** Mở nhóm Báo cáo trên thanh bên, trả về các dòng trong nhóm. */
async function reportRows(page: Page) {
  await page.goto('/crm');
  await expect(page.getByRole('heading', { level: 1, name: 'Trang chủ' })).toBeVisible();
  const menu = await openCrmMenu(page);
  await menu.getByRole('button', { name: 'Báo cáo', exact: true }).click();
  return menu.locator('#menu-bao-cao').getByRole('link');
}

test('Trưởng cơ sở: nhóm Báo cáo chỉ một mục, mở Tổng quan công ty ở tab mới', async ({ page }) => {
  await enterAs(page, 'truongcs.cs5');
  const rows = await reportRows(page);
  await expect(rows).toHaveCount(1);
  await expect(rows).toHaveText('Báo cáo');
  await expect(rows).toHaveAttribute('target', '_blank');
  const [tab] = await Promise.all([page.context().waitForEvent('page'), rows.click()]);
  await expect(tab).toHaveURL(/\/crm\/bao-cao-kd\/tong-quan/);
  await expect(tab.getByRole('heading', { level: 1, name: 'Tổng quan công ty' })).toBeVisible();
  // CRM vẫn ở tab cũ; nút «Về CRM» của khung báo cáo về CRM cùng tab.
  await expect(page).toHaveURL(/\/crm$/);
  // Hai lối «Về CRM»: thanh điều hướng trái (14.6) và thanh lọc đầu trang (Q-136, cạnh chuông thông báo).
  await expect(
    tab
      .getByRole('complementary', { name: 'Điều hướng báo cáo' })
      .getByRole('link', { name: 'Về CRM' }),
  ).toBeVisible();
  await tab.getByRole('main').getByRole('link', { name: 'Về CRM' }).click();
  await expect(tab).toHaveURL(/\/crm$/);
  await tab.close();
});

test('nhân viên: mục Báo cáo mở thẳng Chi tiết cơ sở của mình', async ({ page }) => {
  await enterAs(page, 'sale.cs5');
  const rows = await reportRows(page);
  const [tab] = await Promise.all([page.context().waitForEvent('page'), rows.click()]);
  await expect(tab).toHaveURL(/\/crm\/bao-cao-kd\/co-so/);
  await expect(tab.getByRole('button', { name: /^Cơ sở / })).toContainText('CS5');
  await tab.close();
});

test('chặn: Kế toán không thấy nhóm Báo cáo', async ({ page }) => {
  await enterAs(page, 'ketoan');
  await page.goto('/crm');
  await expect(page.getByRole('heading', { level: 1, name: 'Trang chủ' })).toBeVisible();
  const menu = await openCrmMenu(page);
  await expect(menu.getByRole('button', { name: 'Báo cáo', exact: true })).toHaveCount(0);
});
