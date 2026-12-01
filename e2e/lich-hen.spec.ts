// Lịch hẹn sau khi bỏ màn danh sách: nút số «Lịch hẹn» trên bản ghi mở hộp đủ mọi trạng thái (Mở lại được), thẻ việc mở
// hộp một lịch ở «Việc của tôi», đường cũ /crm/lich-hen chuyển về «Việc của tôi». Dữ liệu giả dựng bằng create_lead, create_appointment.
import { expect, test, type Page } from '@playwright/test';
import pg from 'pg';
import { PASSWORD, confirmCompleteAppointment, enterAs, isPhone, pickOption } from './helpers';
import { DB_URL, clearMark, seed, setupOf, type Seeded, type Setup } from './lich-hen-seed';

test.skip(!PASSWORD || !DB_URL, 'Cần SEED_PASSWORD và DB_URL (dựng lịch hẹn giả).');
test.describe.configure({ mode: 'serial' });

let seeded: Seeded;

// eslint-disable-next-line no-empty-pattern
test.beforeAll(async ({}, testInfo) => {
  seeded = await seed(setupOf(testInfo.project.name));
});
// eslint-disable-next-line no-empty-pattern
test.afterAll(async ({}, testInfo) => {
  await clearMark(setupOf(testInfo.project.name).mark);
});

const toastText = (page: Page, text: string | RegExp) => page.getByText(text).first();

async function openLead(page: Page, setup: Setup) {
  await enterAs(page, setup.account);
  await expect(page).toHaveURL(/\/crm$/);
  await page.goto(`/crm/lead/${seeded.leadId}`);
  await expect(page.getByRole('heading', { level: 1, name: 'Lead' })).toBeVisible();
}

async function openAppointmentList(page: Page) {
  await page.getByRole('button', { name: /^Lịch hẹn \d+$/ }).click();
  const dialog = page.getByRole('dialog', { name: /^Lịch hẹn của LD\d+$/ });
  await expect(dialog).toBeVisible();
  return dialog;
}

// Máy tính là bảng (dòng), điện thoại là danh sách thẻ.
const rowIn = (page: Page, title: string) => {
  const dialog = page.getByRole('dialog', { name: /^Lịch hẹn của LD\d+$/ });
  const rows = isPhone(page)
    ? dialog.getByRole('list', { name: 'Lịch hẹn' }).getByRole('listitem')
    : dialog.getByRole('table', { name: 'Lịch hẹn' }).getByRole('row');
  return rows.filter({ hasText: title });
};

test('Nút «Lịch hẹn» trên Lead: hộp có cả lịch đã xong; Mở lại đưa về Chưa làm', async ({
  page,
}, testInfo) => {
  const setup = setupOf(testInfo.project.name);
  await openLead(page, setup);
  await openAppointmentList(page);
  await expect(page).toHaveURL(new RegExp(`/crm/lead/${seeded.leadId}$`));
  await expect(rowIn(page, `Email quá hạn ${setup.mark}`)).toBeVisible();
  const done = `Gặp xong ${setup.mark}`;
  await expect(rowIn(page, done).getByRole('button', { name: 'Hoàn thành' })).toHaveCount(0);
  await rowIn(page, done).getByRole('button', { name: 'Mở lại' }).click();
  const confirm = page.getByRole('alertdialog', { name: 'Mở lại lịch hẹn?' });
  await confirm.getByRole('button', { name: 'Mở lại', exact: true }).click();
  await expect(toastText(page, 'Đã mở lại lịch hẹn.')).toBeVisible();
  await openAppointmentList(page);
  await expect(rowIn(page, done).getByRole('button', { name: 'Hoàn thành' })).toBeVisible();
});

test('Hoàn tác sau Huỷ ở trang Lead: lịch trở lại Hoạt động sắp tới', async ({
  page,
}, testInfo) => {
  const setup = setupOf(testInfo.project.name);
  await openLead(page, setup);
  const item = page
    .getByRole('region', { name: 'Hoạt động sắp tới' })
    .getByRole('listitem')
    .filter({ hasText: `Hẹn hoàn tác ở trang lead ${setup.mark}` });
  await item.getByRole('button', { name: 'Huỷ' }).click();
  const dialog = page.getByRole('alertdialog', { name: 'Huỷ lịch hẹn' });
  // Chưa chọn lý do thì không huỷ được.
  await expect(dialog.getByRole('button', { name: 'Huỷ lịch hẹn' })).toBeDisabled();
  await pickOption(page, dialog.getByRole('combobox', { name: 'Lý do' }), /^Khác$/);
  await dialog.getByLabel('Ghi chú').fill('Khách đổi ý');
  await dialog.getByRole('button', { name: 'Huỷ lịch hẹn' }).click();
  await expect(toastText(page, 'Đã huỷ lịch hẹn.')).toBeVisible();
  await expect(item).toHaveCount(0);
  await page.getByRole('button', { name: 'Hoàn tác', exact: true }).click();
  await expect(toastText(page, /Đã hoàn tác/)).toBeVisible();
  await expect(item).toBeVisible();
});

test('Mở lịch hẹn từ thẻ việc: hộp ở «Việc của tôi», hoàn thành được tại chỗ', async ({
  page,
}, testInfo) => {
  const setup = setupOf(testInfo.project.name);
  const title = `Gọi tư vấn ${setup.mark}`;
  const db = new pg.Client({ connectionString: DB_URL });
  await db.connect();
  const found = await db
    .query<{ id: string; at: string }>(
      `select id, to_jsonb(scheduled_at) #>> '{}' as at from app.appointment where lead_id = $1 and title = $2`,
      [seeded.leadId, title],
    )
    .finally(() => db.end());
  const appt = found.rows[0]!;
  await enterAs(page, setup.account);
  await expect(page).toHaveURL(/\/crm$/);
  await page.goto(`/crm/viec-cua-toi?lich=${appt.id}&gio=${encodeURIComponent(appt.at)}`);
  const dialog = page.getByRole('dialog', { name: 'Lịch hẹn', exact: true });
  await expect(dialog.getByText(title)).toBeVisible();
  await dialog.getByRole('button', { name: 'Hoàn thành' }).click();
  await confirmCompleteAppointment(page);
  await expect(toastText(page, 'Đã hoàn thành lịch hẹn.')).toBeVisible();
  await expect(page).toHaveURL(/\/crm\/viec-cua-toi$/);
});

test('Đường cũ /crm/lich-hen chuyển về «Việc của tôi»', async ({ page }, testInfo) => {
  await enterAs(page, setupOf(testInfo.project.name).account);
  await expect(page).toHaveURL(/\/crm$/);
  await page.goto('/crm/lich-hen');
  await expect(page).toHaveURL(/\/crm\/viec-cua-toi$/);
});
