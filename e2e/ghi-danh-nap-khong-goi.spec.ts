// Mig 931 (Chat 08:13 22/12): ghi danh NẠP đầu kỳ không có gói vẫn xếp lớp được. Trước đây hộp «Xếp lớp» báo «Ghi danh chưa có gói…» và khoá nút.
// Dữ liệu: học sinh khối 8 có hai ghi danh Chờ xếp lớp không gói (Đại, Hình); nhóm lớp Đại + Hình khối 8 ở CS5. Máy tính (màn Đào tạo ưu tiên máy tính).
import { expect, test } from '@playwright/test';
import { PASSWORD, enterAs } from './helpers';
import { DB_URL } from './bao-gia-seed';
import { seedGroup, type GroupSeed } from './ghi-danh-nhom-seed';

test.skip(!PASSWORD || !DB_URL, 'Cần SEED_PASSWORD và DB_URL (dựng ghi danh giả).');
// eslint-disable-next-line no-empty-pattern
test.beforeEach(({}, testInfo) => {
  test.skip(testInfo.project.name === 'dien-thoai', 'Màn Đào tạo chỉ có bản máy tính.');
});

let seed: GroupSeed;
// eslint-disable-next-line no-empty-pattern
test.beforeAll(async ({}, testInfo) => {
  seed = await seedGroup(testInfo.project.name, true);
});

test('GD-03: ghi danh nạp không gói có danh sách lớp theo môn, Khối điền sẵn khối học sinh, xếp được theo nhóm', async ({
  page,
}) => {
  await enterAs(page, 'cskh.cs5');
  await page.goto('/crm/cho-xep-lop');
  await page.getByRole('searchbox').fill(seed.tag);
  const queue = page.getByRole('table', { name: 'Ghi danh' });
  await queue
    .getByRole('row', { name: new RegExp(seed.daiEnrollment) })
    .getByRole('button', { name: 'Xếp lớp' })
    .click();
  const dialog = page.getByRole('dialog', { name: 'Xếp lớp cho ghi danh' });
  await expect(dialog.getByRole('radio', { name: 'Theo nhóm lớp' })).toBeChecked();
  // DB CI dùng chung: bài khác dựng thêm nhóm lớp Đại + Hình khối 8 ở CS5, nhóm mặc định (nhóm đầu) chưa chắc là nhóm của bài này.
  await dialog.getByRole('radio', { name: new RegExp(seed.groupName) }).check();
  const pairs = dialog.getByRole('table', { name: 'Xếp vào' });
  await expect(pairs.getByRole('row', { name: new RegExp(seed.daiEnrollment) })).toContainText(
    seed.daiClass,
  );
  await expect(pairs.getByRole('row', { name: new RegExp(seed.hinhEnrollment) })).toContainText(
    seed.hinhClass,
  );
  // Một lớp lẻ: có lớp Đại khối 8 của cơ sở; ô Khối điền sẵn khối của học sinh; không còn câu «chưa có gói».
  await dialog.getByRole('radio', { name: 'Một lớp lẻ' }).click();
  await expect(dialog.getByRole('combobox', { name: 'Lọc theo Khối' })).toContainText('Khối 8');
  await expect(dialog.getByRole('radio', { name: new RegExp(seed.daiClass) })).toBeVisible();
  await expect(dialog.getByRole('radio', { name: new RegExp(seed.hinhClass) })).toHaveCount(0);
  await expect(dialog.getByText(/chưa có gói/)).toHaveCount(0);
  // Theo nhóm: xếp cả hai ghi danh một lần (luật xếp lớp ở máy chủ không đổi).
  await dialog.getByRole('radio', { name: 'Theo nhóm lớp' }).click();
  await dialog.getByRole('button', { name: 'Xếp lớp', exact: true }).click();
  await expect(page.getByText('Đã xếp lớp cho 2 ghi danh.', { exact: true })).toBeVisible();
  await expect(queue.getByRole('link', { name: seed.daiEnrollment })).toHaveCount(0);
  await expect(queue.getByRole('link', { name: seed.hinhEnrollment })).toHaveCount(0);
});
