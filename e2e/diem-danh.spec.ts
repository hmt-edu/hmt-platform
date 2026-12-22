// Màn «Điểm danh», một bảng: bấm trạng thái là tự lưu, chọn nhiều gán cùng lúc, đường cũ chuyển hướng. Máy tính (cổng CRM).
import { expect, test } from '@playwright/test';
import { PASSWORD, enterAs, pickOption } from './helpers';
import { seedAttendance, setTeacherNote, type AttendanceSeed } from './gv-diem-danh-seed';
import { donBuoiCuCuaBai } from './nguoi-day-bai';

test.skip(!PASSWORD, 'Cần SEED_PASSWORD.');
test.skip(({ isMobile }) => isMobile, 'Cổng CRM ưu tiên máy tính.');
test.describe.configure({ mode: 'serial' });

let seed: AttendanceSeed;
// eslint-disable-next-line no-empty-pattern
test.beforeAll(async ({}, testInfo) => {
  await donBuoiCuCuaBai();
  seed = await seedAttendance(testInfo.project.name);
});

test('Điểm danh: bấm một nút là lưu; chọn hai em gán cùng lúc', async ({ page }) => {
  await enterAs(page, 'cskh.cs5');
  await page.goto('/crm/diem-danh-trong-ngay');
  await expect(page).toHaveURL(/\/crm\/diem-danh$/);
  await expect(page.getByRole('heading', { level: 1, name: 'Điểm danh' })).toBeVisible();

  // Nhiều bài khác cũng tạo buổi hôm nay: tìm đúng dòng của bài này qua đường dẫn buổi, lật trang nếu cần.
  const table = page.getByRole('table', { name: 'Điểm danh' });
  const rows = table
    .getByRole('row')
    .filter({ has: page.locator(`a[href="/crm/buoi-hoc/${seed.chot}"]`) });
  const next = page.getByRole('button', { name: 'Trang sau' }).first();
  await expect(table).toBeVisible();
  while ((await rows.count()) === 0 && (await next.isEnabled())) await next.click();
  const row = (name: string) => rows.filter({ hasText: name });
  const first = row(seed.names[1]).getByRole('group', { name: `Điểm danh ${seed.names[1]}` });
  await first.getByRole('button', { name: 'Đi muộn', exact: true }).click();
  await expect(first.getByRole('button', { name: 'Đi muộn', exact: true })).toHaveAttribute(
    'aria-pressed',
    'true',
  );
  // Soi UX Đào tạo dòng 64: lưu xong có toast ghi tên em và trạng thái, kèm Hoàn tác.
  await expect(
    page.getByText(`Đã lưu điểm danh ${seed.names[1]}: Đi muộn`, { exact: true }),
  ).toBeVisible();
  await expect(page.getByRole('button', { name: 'Hoàn tác' }).first()).toBeVisible();

  for (const name of [seed.names[0], seed.names[2]]) {
    await row(name).getByRole('checkbox').check();
  }
  await page
    .getByText('Gán cùng lúc:')
    .locator('..')
    .getByRole('button', { name: 'Vắng có phép', exact: true })
    .click();
  for (const name of [seed.names[0], seed.names[2]]) {
    await expect(
      row(name)
        .getByRole('group', { name: `Điểm danh ${name}` })
        .getByRole('button', { name: 'Vắng có phép', exact: true }),
    ).toHaveAttribute('aria-pressed', 'true');
  }
});

test('Điểm danh: lý do «Khác» lưu cùng ghi chú vừa gõ ở ô bên cạnh (Ra soát RS-30-06)', async ({
  page,
}) => {
  await enterAs(page, 'cskh.cs5');
  await page.goto('/crm/diem-danh');
  const table = page.getByRole('table', { name: 'Điểm danh' });
  const rows = table
    .getByRole('row')
    .filter({ has: page.locator(`a[href="/crm/buoi-hoc/${seed.chot}"]`) });
  const next = page.getByRole('button', { name: 'Trang sau' }).first();
  await expect(table).toBeVisible();
  while ((await rows.count()) === 0 && (await next.isEnabled())) await next.click();
  const name = seed.names[1];
  const row = rows.filter({ hasText: name });

  // Gõ ghi chú trước (chưa lưu), rồi chọn «Khác» ở ô Lý do: một lần Lưu gửi cả hai.
  await row.getByLabel(`Ghi chú ${name}`).fill('Gọi lại sau 17 giờ');
  await pickOption(page, row.getByRole('combobox', { name: `Lý do liên hệ ${name}` }), 'Khác');
  await row.getByRole('button', { name: 'Lưu cả ghi chú' }).click();
  await expect(page.getByText('Đã ghi liên hệ phụ huynh').first()).toBeVisible();
  await expect(row.getByRole('button', { name: /^Lưu/ })).toHaveCount(0);
  await page.reload();
  while ((await rows.count()) === 0 && (await next.isEnabled())) await next.click();
  await expect(row.getByLabel(`Ghi chú ${name}`)).toHaveValue('Gọi lại sau 17 giờ');
  await expect(row.getByRole('combobox', { name: `Lý do liên hệ ${name}` })).toContainText('Khác');
});

test('Điểm danh: cột «Lý do (GV)» hiện ghi chú giáo viên gõ, vận hành chỉ xem (R-DD-05)', async ({
  page,
}) => {
  const name = seed.names[0];
  await setTeacherNote(seed.chot, name, 'Đến muộn 10 phút');
  await enterAs(page, 'cskh.cs5');
  await page.goto('/crm/diem-danh');
  const table = page.getByRole('table', { name: 'Điểm danh' });
  const rows = table
    .getByRole('row')
    .filter({ has: page.locator(`a[href="/crm/buoi-hoc/${seed.chot}"]`) });
  const next = page.getByRole('button', { name: 'Trang sau' }).first();
  await expect(table).toBeVisible();
  while ((await rows.count()) === 0 && (await next.isEnabled())) await next.click();
  await expect(table.getByRole('columnheader', { name: 'Lý do (GV)' })).toBeVisible();
  const note = rows.filter({ hasText: name }).getByTitle('Đến muộn 10 phút');
  await expect(note).toHaveText('Đến muộn 10 phút');
  await expect(note.getByRole('textbox')).toHaveCount(0);
});
