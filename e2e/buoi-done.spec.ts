// BUOI-02, BUOI-12 giao diện DD2: Done tay liệt kê điều còn thiếu, Nhập thay chỉ Điểm danh · Duyệt và bắt buộc lý do. Máy tính (cổng CRM ưu tiên máy tính).
import { expect, test } from '@playwright/test';
import { PASSWORD, enterAs, pickOption } from './helpers';
import { seedAttendance, type AttendanceSeed } from './gv-diem-danh-seed';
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

test('BUOI-02: CSKH có Hoàn thành tay, không có Nhập thay; chưa đủ thì liệt kê còn thiếu', async ({
  page,
}) => {
  await enterAs(page, 'cskh.cs5');
  await page.goto(`/crm/buoi-hoc/${seed.chot}`);
  await expect(page.getByRole('button', { name: 'Nhập thay' })).toHaveCount(0);
  await page.getByRole('button', { name: 'Hoàn thành tay' }).click();
  // Soi UX BUOI-02 dòng 51: điều còn thiếu hiện trong hộp thoại, không chèn khối vàng thứ hai.
  const missing = page.getByRole('alertdialog', { name: 'Chưa hoàn thành được buổi này' });
  await expect(missing.getByText('Còn thiếu:')).toBeVisible();
  await missing.getByRole('button', { name: 'Đóng', exact: true }).click();
  await expect(missing).toHaveCount(0);
});

test('BUOI-02: Trưởng cơ sở nhập thay điểm danh kèm lý do; bản ghi hiện lượt nhập thay', async ({
  page,
}) => {
  await enterAs(page, 'truongcs.cs5');
  await page.goto(`/crm/buoi-hoc/${seed.chot}`);
  await page.getByRole('button', { name: 'Nhập thay' }).click();
  const dialog = page.getByRole('dialog', { name: 'Nhập thay điểm danh' });
  const save = dialog.getByRole('button', { name: 'Lưu nhập thay' });
  await pickOption(
    page,
    dialog.getByRole('combobox', { name: new RegExp(seed.names[0]) }),
    'Vắng không phép',
  );
  await expect(save).toBeDisabled();
  await dialog.getByRole('textbox', { name: 'Lý do' }).fill('Giáo viên giả bị ốm');
  await save.click();
  await expect(page.getByText('Đã nhập thay điểm danh', { exact: true })).toBeVisible();
  await expect(page.getByText(/Lý do: Giáo viên giả bị ốm/)).toBeVisible();
});

test('BUOI-01: Trưởng cơ sở chọn dòng thì có Hoàn thành hàng loạt', async ({ page }) => {
  await enterAs(page, 'truongcs.cs5');
  await page.goto('/crm/buoi-hoc');
  await page.getByRole('row').nth(1).getByRole('checkbox').check();
  await expect(page.getByRole('button', { name: 'Hoàn thành hàng loạt' })).toBeEnabled();
  // Mig 965 (Soi UX BUOI-01): mở hộp thì xem trước số buổi sẽ hoàn thành; Đóng không ghi gì.
  await page.getByRole('button', { name: 'Hoàn thành hàng loạt' }).click();
  const dialog = page.getByRole('dialog');
  await expect(dialog.getByText(/^Sẽ hoàn thành \d+ buổi/)).toBeVisible();
  // Hộp có nút X «Đóng» và nút «Đóng» ở chân: bấm nút ở chân.
  await dialog.getByRole('button', { name: 'Đóng', exact: true }).last().click();
});

test('BUOI-01: CSKH không có ô chọn dòng', async ({ page }) => {
  await enterAs(page, 'cskh.cs5');
  await page.goto('/crm/buoi-hoc');
  await expect(page.getByRole('row').nth(1)).toBeVisible();
  await expect(page.getByRole('row').nth(1).getByRole('checkbox')).toHaveCount(0);
});

test('BUOI-02: nút «Nhận xét buổi» mở màn nhận xét chỉ đọc', async ({ page }) => {
  await enterAs(page, 'cskh.cs5');
  await page.goto(`/crm/buoi-hoc/${seed.chot}`);
  await page.getByRole('button', { name: /Nhận xét buổi \(\d+\/\d+\)/ }).click();
  await expect(page).toHaveURL(new RegExp(`/crm/buoi-hoc/${seed.chot}/nhan-xet`));
  await expect(page.getByRole('heading', { name: /Nhận xét buổi/ })).toBeVisible();
  await expect(page.getByText(/Chỉ xem/)).toBeVisible();
  await expect(page.getByRole('button', { name: 'Lưu', exact: true })).toHaveCount(0);
  await expect(page.getByRole('button', { name: 'Mở nhận xét của buổi' })).toHaveCount(0);
});
