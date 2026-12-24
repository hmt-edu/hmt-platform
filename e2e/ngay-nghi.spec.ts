// QT-14 Ngày nghỉ lễ: bảng theo năm, thêm khoảng ngày (Soi UX 2, mig 1054; chặn trùng), ngừng và dùng lại cả lần thêm, hộp Xem buổi bị ảnh hưởng. Chỉ bản máy tính (Cấu hình không có bản điện thoại).
// Admin giả quantri.cs5 (hai bước thiết lập ngay trong bài). Ngày thử cố định cuối năm (30/12–31/12) rồi dọn sau bài.
import { expect, test, type Page } from '@playwright/test';
import pg from 'pg';
import { PASSWORD, enterAsAdmin, expectAccessible } from './helpers';

const DB_URL = process.env.DB_URL ?? '';
test.skip(!PASSWORD || !DB_URL, 'Cần SEED_PASSWORD và DB_URL (thiết bị hai bước giả).');
test.describe.configure({ mode: 'serial' });

// eslint-disable-next-line no-empty-pattern
test.beforeEach(({}, testInfo) => {
  test.skip(testInfo.project.name === 'dien-thoai', 'Màn Cấu hình chỉ có bản máy tính.');
});

const NAME = 'Nghỉ thử e2e QT-14';
const YEAR = new Date().getFullYear();

// Ngày nghỉ không cho xoá cứng; bài dọn bằng phiên "replica" (bỏ trigger) trong một giao dịch.
async function clean() {
  const db = new pg.Client({ connectionString: DB_URL });
  await db.connect();
  try {
    await db.query('begin');
    await db.query("set local session_replication_role = 'replica'");
    await db.query('delete from app.holiday where name = $1', [NAME]);
    await db.query('commit');
  } finally {
    await db.end();
  }
}
test.beforeAll(clean);
test.afterAll(clean);

async function open(page: Page) {
  await enterAsAdmin(page, 'quantri.cs5');
  await page.goto('/crm/cau-hinh/ngay-nghi');
  await expect(page.getByRole('heading', { level: 1, name: 'Ngày nghỉ lễ' })).toBeVisible();
}

test('Danh sách ngày nghỉ khuôn K03 (tìm, Filters), có nút Thêm', async ({ page }) => {
  await open(page);
  await expect(page.getByRole('button', { name: 'Thêm', exact: true })).toBeVisible();
  await expect(page.getByRole('searchbox')).toBeVisible();
  await expect(page.getByRole('button', { name: 'Filters', exact: true })).toBeVisible();
  await expectAccessible(page);
});

test('Thêm ngày nghỉ chung, chặn trùng, ngừng rồi dùng lại', async ({ page }) => {
  test.setTimeout(90_000);
  await open(page);
  await page.getByRole('button', { name: 'Thêm', exact: true }).click();
  const dialog = page.getByRole('dialog');
  await dialog.getByRole('textbox', { name: /Từ ngày/ }).fill(`30/12/${YEAR}`);
  await dialog.getByRole('textbox', { name: /Đến ngày/ }).fill(`31/12/${YEAR}`);
  await dialog.getByRole('textbox', { name: /^Tên/ }).fill(NAME);
  // «Mọi cơ sở» tích sẵn.
  await expect(dialog.getByRole('checkbox', { name: 'Mọi cơ sở' })).toBeChecked();
  await dialog.getByRole('button', { name: 'Lưu', exact: true }).click();
  await expect(page.getByText(/Đã lưu/).first()).toBeVisible();
  // Danh sách phân trang ở máy chủ: tìm theo tên để thấy dòng thử. Hai ngày thêm cùng lần hiện một dòng «từ–đến».
  await page.getByRole('searchbox').fill(NAME);
  const row = page.getByRole('row', { name: new RegExp(NAME) });
  await expect(row).toHaveCount(1);
  // Soi UX dòng 92: ngày kèm thứ («T4 30/12/…–T5 31/12/…»).
  await expect(row).toContainText(new RegExp(`30/12/${YEAR}–(T\\d|CN) 31/12/${YEAR}`));
  await expect(row).toContainText('Mọi cơ sở');
  await expect(row).toContainText('Đang dùng');
  // Thêm lại đúng ngày đó: DB chặn trùng, hộp hiện câu lỗi.
  await page.getByRole('button', { name: 'Thêm', exact: true }).click();
  const again = page.getByRole('dialog');
  await again.getByRole('textbox', { name: /Từ ngày/ }).fill(`31/12/${YEAR}`);
  await again.getByRole('textbox', { name: /^Tên/ }).fill(NAME);
  await again.getByRole('button', { name: 'Lưu', exact: true }).click();
  await expect(again.getByText(`Ngày 31/12/${YEAR} đã là ngày nghỉ chung.`)).toBeVisible();
  await again.getByRole('button', { name: 'Huỷ' }).click();
  // Thao tác nằm trong menu «…» của dòng (Soi UX dòng 92).
  await row.getByRole('button', { name: /^Thao tác:/ }).click();
  await page.getByRole('menuitem', { name: 'Ngừng' }).click();
  await expect(page.getByText('Đã ngừng ngày nghỉ.').first()).toBeVisible();
  await expect(row).toContainText('Ngừng');
  await row.getByRole('button', { name: /^Thao tác:/ }).click();
  await page.getByRole('menuitem', { name: 'Dùng lại' }).click();
  await expect(row).toContainText('Đang dùng');
});

test('Xem buổi bị ảnh hưởng: hộp hiện kết quả', async ({ page }) => {
  await open(page);
  await page.getByRole('searchbox').fill(NAME);
  await page
    .getByRole('row', { name: new RegExp(NAME) })
    .getByRole('button', { name: /^Thao tác:/ })
    .click();
  await page.getByRole('menuitem', { name: 'Xem buổi bị ảnh hưởng' }).click();
  const dialog = page.getByRole('dialog');
  await expect(dialog.getByText('Buổi bị ảnh hưởng')).toBeVisible();
  await expect(
    dialog.getByText('Không có buổi nào chưa diễn ra trùng các ngày này.'),
  ).toBeVisible();
});
