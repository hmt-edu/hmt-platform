// GD-05 Điều chỉnh giờ ở bản ghi ghi danh: Trưởng cơ sở, Admin (Ghi danh · Duyệt) hoặc Kế toán (Kế toán · Duyệt), bắt buộc lý do; bớt quá quỹ giờ bị chặn (R-GD-18); sổ giờ chỉ thêm dòng (R-GD-04).
// Máy tính (màn Đào tạo chỉ có bản máy tính). Dữ liệu giả dựng bằng ghi-danh-seed.ts (ghi danh Đang học, quỹ 24 giờ).
import { expect, test } from '@playwright/test';
import { PASSWORD, enterAs, pickOption } from './helpers';
import { DB_URL } from './bao-gia-seed';
import { seedGhiDanh, type GhiDanhSeed } from './ghi-danh-seed';

test.skip(!PASSWORD || !DB_URL, 'Cần SEED_PASSWORD và DB_URL (dựng ghi danh giả).');
test.describe.configure({ mode: 'serial' });
// eslint-disable-next-line no-empty-pattern
test.beforeEach(({}, testInfo) => {
  test.skip(testInfo.project.name === 'dien-thoai', 'Màn Đào tạo chỉ có bản máy tính.');
});

let seed: GhiDanhSeed;
// eslint-disable-next-line no-empty-pattern
test.beforeAll(async ({}, testInfo) => {
  seed = await seedGhiDanh(testInfo.project.name);
});

test('GD-05: CSKH không có nút Điều chỉnh giờ (thiếu quyền duyệt)', async ({ page }) => {
  await enterAs(page, 'cskh.cs5');
  await page.goto(`/crm/ghi-danh/${seed.learning.id}`);
  await expect(
    page.getByRole('heading', { level: 1, name: new RegExp(`^${seed.learning.code} · `) }),
  ).toBeVisible();
  await expect(page.getByRole('button', { name: 'Điều chỉnh giờ' })).toHaveCount(0);
});

test('GD-05 (G2): Trưởng cơ sở bớt quá trần thì bị chặn ngay tại ô, bớt giờ kèm lý do thì sổ giờ có dòng Điều chỉnh', async ({
  page,
}) => {
  await enterAs(page, 'truongcs.cs5');
  await page.goto(`/crm/ghi-danh/${seed.learning.id}`);
  await page.getByRole('button', { name: 'Điều chỉnh giờ' }).click();
  const dialog = page.getByRole('dialog', { name: 'Điều chỉnh giờ' });
  await expect(dialog.getByRole('button', { name: 'Xác nhận' })).toBeDisabled();
  await dialog.getByRole('radio', { name: 'Trừ giờ' }).check();
  await pickOption(
    page,
    dialog.getByRole('combobox', { name: 'Lý do' }),
    'Sửa sai danh sách/điểm danh',
  );
  // Soi UX GD-02 dòng 31, 32: vượt trần mỗi lần (tham số, mặc định 20 giờ) thì báo ngay tại ô, chữ không lộ tên tham số, nút khoá.
  await dialog.getByLabel(/Số giờ/).fill('1000');
  await expect(dialog.getByText(/giờ mỗi lần\. Cần nhiều hơn thì chia nhiều lần/)).toBeVisible();
  await expect(dialog.getByRole('button', { name: /^Trừ 1\.000 giờ$/ })).toBeDisabled();
  // Bớt giờ trong trần và trong quỹ thì được; nút ghi rõ việc sẽ làm.
  await dialog.getByLabel(/Số giờ/).fill('2');
  await dialog.getByRole('button', { name: 'Trừ 2 giờ' }).click();
  // Thông báo hiện cả ở khung toast và vùng đọc màn hình của Radix (chữ khớp 2 phần tử, strict mode): lấy phần tử đầu.
  await expect(page.getByText(/Đã điều chỉnh giờ/).first()).toBeVisible();
  await page.getByRole('button', { name: 'Xem sổ đầy đủ' }).click();
  await expect(page).toHaveURL(new RegExp(`/ghi-danh/${seed.learning.id}/so-gio$`));
  await expect(page.getByRole('table', { name: 'Sổ giờ' })).toContainText('Điều chỉnh');
});
