// GV-03 Lịch dạy (cổng giáo viên). Dữ liệu giả dựng bằng gv-diem-danh-seed.ts (hai buổi hôm nay của giáo viên riêng của bài, một buổi hôm nay của người khác).
// Máy tính: lưới tuần theo giờ; điện thoại: Ngày (mặc định) hoặc Tuần, không có Tháng (GV2-03). Chỉ buổi của mình (R-GV-08).
import { expect, test, type Locator, type Page } from '@playwright/test';
import { PASSWORD, expectAccessible, isPhone, loginStaff } from './helpers';
import { seedAttendance, type AttendanceSeed } from './gv-diem-danh-seed';
import { donBuoiCuCuaBai, nguoiDayBai } from './nguoi-day-bai';

test.skip(!PASSWORD, 'Cần SEED_PASSWORD.');
test.describe.configure({ mode: 'serial' });

let seed: AttendanceSeed;
// eslint-disable-next-line no-empty-pattern
test.beforeAll(async ({}, testInfo) => {
  await donBuoiCuCuaBai();
  seed = await seedAttendance(testInfo.project.name);
});

// Thẻ buổi trong lịch. Bỏ nút «Xem nhanh buổi tiếp theo» (dạng Tuần trên điện thoại): giáo viên riêng của bài chỉ có buổi của bài nên nút
// đó cũng trỏ cùng buổi.
const link = (id: string) => `a[href="/gv/buoi/${id}"]:not(:has-text("Xem nhanh buổi tiếp theo"))`;

/** Mỗi cột Kanban và danh sách ĐT chỉ hiện 5 thẻ đầu: bấm «Xem thêm N buổi» (nếu có) trước khi tìm thẻ cụ thể. */
async function openMore(scope: Locator | Page) {
  // Chờ dữ liệu hiện (count() không tự chờ) rồi mới đếm nút.
  await expect(scope.getByRole('listitem').first()).toBeVisible();
  const more = scope.getByRole('button', { name: /^Xem thêm \d+ buổi$/ });
  if (await more.count()) await more.first().click();
}

test('GV-03: thấy buổi của mình, không thấy buổi của giáo viên khác', async ({ page }) => {
  await loginStaff(page, nguoiDayBai('gv'));
  await expect(page).toHaveURL(/\/gv$/);
  await page.goto('/gv/lich');
  await expect(page.getByRole('heading', { level: 1, name: 'Lịch dạy' })).toBeVisible();
  await expect(page.locator(link(seed.chot))).toBeVisible();
  await expect(page.locator(link(seed.nhap))).toBeVisible();
  await expect(page.locator(link(seed.khac))).toHaveCount(0);
  // GV2-03: buổi chính không ghi tên loại; tên buổi gồm số buổi.
  await expect(page.locator(link(seed.chot))).toContainText(/Buổi \d+/);
  await expectAccessible(page);
});

test('GV-03: bấm buổi dẫn tới các bước của buổi (GV-04)', async ({ page }) => {
  await loginStaff(page, nguoiDayBai('gv'));
  await expect(page).toHaveURL(/\/gv$/);
  await page.goto('/gv/lich');
  await page.locator(link(seed.chot)).click();
  await expect(page).toHaveURL(new RegExp(`/gv/buoi/${seed.chot}$`));
});

test('GV2-03: điện thoại có Ngày và Tuần, không có Tháng; Tuần liệt kê đủ bảy ngày', async ({
  page,
}) => {
  test.skip(!isPhone(page), 'Chỉ điện thoại.');
  await loginStaff(page, nguoiDayBai('gv'));
  await expect(page).toHaveURL(/\/gv$/);
  await page.goto('/gv/lich');
  const views = page.getByRole('group', { name: 'Kiểu xem' });
  await expect(views.getByRole('button', { name: 'Kanban' })).toHaveCount(0);
  await expect(views.getByRole('button', { name: 'Danh sách' })).toBeVisible();
  await expect(page.getByRole('group', { name: 'Khoảng lịch' })).toHaveCount(0);
  await expect(views.getByRole('button', { name: 'Ngày' })).toHaveAttribute('aria-pressed', 'true');
  await expect(views.getByRole('button', { name: 'Tháng' })).toHaveCount(0);
  await expect(page.locator(link(seed.chot))).toContainText(/Chốt lịch/);
  await views.getByRole('button', { name: 'Tuần' }).click();
  await expect(page.getByRole('heading', { level: 2 })).toHaveCount(7);
  await expect(page.getByRole('heading', { level: 2, name: /· Hôm nay$/ })).toBeVisible();
  await expect(page.locator(link(seed.chot))).toBeVisible();
  await expect(page.locator(link(seed.khac))).toHaveCount(0);
  await expectAccessible(page);
});

test('GV2-03: Danh sách: máy tính là bảng, điện thoại là chip trạng thái; đổi góc nhìn', async ({
  page,
}) => {
  await loginStaff(page, nguoiDayBai('gv'));
  await expect(page).toHaveURL(/\/gv$/);
  await page.goto('/gv/lich');
  await page.getByRole('button', { name: 'Danh sách', exact: true }).click();
  // Khuôn danh sách chung K03 (GV2-03_loc_mo_rong).
  for (const name of ['Filters', 'Group By', 'Favorites'])
    await expect(page.getByRole('button', { name, exact: true })).toBeVisible();
  await expect(page.getByRole('heading', { level: 1, name: 'Lịch dạy' })).toHaveCount(1);
  // Không còn hàng nút «Góc nhìn»: góc nhìn nằm trong Filters và hai Favorite mặc định (anh Trường 04/12).
  await expect(page.getByRole('group', { name: 'Góc nhìn' })).toHaveCount(0);
  if (isPhone(page)) {
    // GV2-03_dt_loc: nút áp dụng của tấm trượt ghi số buổi sẽ khớp.
    await page.getByRole('button', { name: 'Filters', exact: true }).click();
    const sheet = page.getByRole('dialog', { name: 'Filters' });
    await sheet.getByRole('button', { name: /^Áp dụng \(\d+ buổi\)$/ }).click();
    await expect(sheet).toHaveCount(0);
    const states = page.getByRole('group', { name: 'Trạng thái buổi' });
    await expect(states.getByRole('button', { name: /^Huỷ \d+$/ })).toBeVisible();
    await states.getByRole('button', { name: /^Chốt lịch \d+$/ }).click();
    await openMore(page);
    await expect(page.locator(link(seed.chot))).toBeVisible();
    await states.getByRole('button', { name: /^Nháp \d+$/ }).click();
    await openMore(page);
    await expect(page.locator(link(seed.nhap))).toBeVisible();
    await expect(page.locator(link(seed.chot))).toHaveCount(0);
  } else {
    const table = page.getByRole('table', { name: 'Danh sách buổi dạy' });
    await expect(table.getByRole('columnheader', { name: 'Hạn hoàn tất' })).toBeVisible();
    await expect(table.locator(link(seed.chot))).toBeVisible();
    await expect(table.locator(link(seed.khac))).toHaveCount(0);
  }
  await expectAccessible(page);
  await page.getByRole('button', { name: 'Favorites', exact: true }).click();
  await page.getByRole('button', { name: /^Sắp quá hạn/ }).click();
  // Tiêu đề «khớp bộ lọc» chỉ hiện khi bộ lọc loại bớt ít nhất một buổi. Ngoài giờ ban ngày (hạn hoàn tất của cả hai buổi giả đều dưới 24 giờ) bộ lọc
  // không loại buổi nào nên tiêu đề là «N buổi còn nợ việc»; hai dạng đều chứng tỏ Favorite đã áp.
  await expect(
    page.getByRole('heading', { name: /^\d+ buổi (khớp bộ lọc|còn nợ việc)$/ }),
  ).toBeVisible();
});

test('GV2-03: máy tính chuyển Lịch, Danh sách, Kanban; Kanban chia cột theo trạng thái, chỉ xem', async ({
  page,
}) => {
  test.skip(isPhone(page), 'Điện thoại không có Kanban (GV2-03).');
  await loginStaff(page, nguoiDayBai('gv'));
  await expect(page).toHaveURL(/\/gv$/);
  await page.goto('/gv/lich');
  const modes = page.getByRole('group', { name: 'Kiểu xem' });
  await modes.getByRole('button', { name: 'Kanban' }).click();
  await openMore(page.getByRole('region', { name: 'Chốt lịch' }));
  await openMore(page.getByRole('region', { name: 'Nháp' }));
  await expect(
    page.getByRole('region', { name: 'Chốt lịch' }).locator(link(seed.chot)),
  ).toBeVisible();
  await expect(page.getByRole('region', { name: 'Nháp' }).locator(link(seed.nhap))).toBeVisible();
  await expect(page.locator(link(seed.khac))).toHaveCount(0);
  await expect(page.getByRole('region', { name: 'Huỷ' })).toBeVisible();
  // R-GV-18: không kéo thả.
  await expect(page.locator(link(seed.chot))).toHaveAttribute('draggable', 'false');
  // Gói 2: chip lọc theo nhãn máy chủ. «Trễ hạn» chỉ có ở buổi Done nên buổi Đã chốt ẩn; bỏ lọc thì hiện lại.
  const labelChips = page.getByRole('group', { name: 'Lọc theo nhãn' });
  await labelChips.getByRole('button', { name: /^Trễ hạn/ }).click();
  await expect(labelChips.getByRole('button', { name: /^Trễ hạn/ })).toHaveAttribute(
    'aria-pressed',
    'true',
  );
  await expect(page.locator(link(seed.chot))).toHaveCount(0);
  await labelChips.getByRole('button', { name: 'Bỏ lọc nhãn' }).click();
  await expect(page.locator(link(seed.chot))).toBeVisible();
  await expectAccessible(page);
  await page.locator(link(seed.chot)).click();
  await expect(page).toHaveURL(new RegExp(`/gv/buoi/${seed.chot}$`));
});

test('GV-03: đổi tuần: tuần sau không có buổi hôm nay, bấm Hôm nay thấy lại', async ({ page }) => {
  await loginStaff(page, nguoiDayBai('gv'));
  await expect(page).toHaveURL(/\/gv$/);
  await page.goto('/gv/lich');
  await expect(page.locator(link(seed.chot))).toBeVisible();
  await page.getByRole('button', { name: 'Tuần sau' }).click();
  await expect(page.locator(link(seed.chot))).toHaveCount(0);
  await page.getByRole('button', { name: 'Hôm nay', exact: true }).click();
  await expect(page.locator(link(seed.chot))).toBeVisible();
});

test('GV-03: lịch tháng: bấm Tháng thấy ô hôm nay có buổi; đổi tháng; bấm số ngày sang tuần của ngày đó', async ({
  page,
}) => {
  test.skip(isPhone(page), 'Điện thoại không có Lịch tháng (GV2-03).');
  await loginStaff(page, nguoiDayBai('gv'));
  await expect(page).toHaveURL(/\/gv$/);
  await page.goto('/gv/lich');
  await page.getByRole('button', { name: 'Tháng', exact: true }).click();
  await expect(page.getByRole('button', { name: 'Tháng', exact: true })).toHaveAttribute(
    'aria-pressed',
    'true',
  );
  const todayDay = new Date()
    .toLocaleDateString('en-CA', { timeZone: 'Asia/Ho_Chi_Minh' })
    .slice(8, 10);
  // Lưới tháng có thể hiện cả ngày cùng số của tháng trước/sau (vd. 26/10 và 26/11): chỉ lấy ô của tháng hiện tại.
  const todayMonth = new Date()
    .toLocaleDateString('en-CA', { timeZone: 'Asia/Ho_Chi_Minh' })
    .slice(5, 7);
  const dayButton = page
    .getByRole('gridcell', { name: new RegExp(` ${todayDay}/${todayMonth}, `) })
    .getByRole('button', { name: `Xem tuần của ngày ${todayDay}` });
  // Ô hôm nay có ít nhất một buổi (mỗi ô chỉ hiện vài buổi đầu, phần còn lại ghi "+n buổi").
  await expect(page.getByRole('gridcell', { name: /, [1-9]\d* buổi$/ }).first()).toBeVisible();
  // Đổi tháng: nhãn tháng đổi, Tháng này quay lại đúng tháng cũ (lớp dựng sẵn còn sinh buổi các tuần sau nên tháng sau không nhất thiết trống).
  const label = page.getByText(/^Tháng \d{2}\/\d{4}$/);
  const before = await label.textContent();
  await page.getByRole('button', { name: 'Tháng sau' }).click();
  await expect(label).not.toHaveText(before ?? '');
  await page.getByRole('button', { name: 'Tháng trước' }).click();
  await expect(label).toHaveText(before ?? '');
  await page.getByRole('button', { name: 'Tháng sau' }).click();
  await page.getByRole('button', { name: 'Tháng này' }).click();
  await expect(label).toHaveText(before ?? '');
  // Bấm số ngày hôm nay sang tuần của ngày đó: thấy buổi của mình, không thấy buổi của người khác (R-GV-08).
  await dayButton.click();
  await expect(page.getByRole('button', { name: 'Tuần', exact: true })).toHaveAttribute(
    'aria-pressed',
    'true',
  );
  await expect(page.locator(link(seed.chot))).toBeVisible();
  await expect(page.locator(link(seed.khac))).toHaveCount(0);
  await expectAccessible(page);
});

test('GV-01: khung mới: đường dẫn bấm được, đường dẫn cũ chuyển sang đường dẫn mới, laptop thu gọn được menu', async ({
  page,
}) => {
  await loginStaff(page, nguoiDayBai('gv'));
  await expect(page).toHaveURL(/\/gv$/);
  for (const [old, next] of [
    ['/gv/lich-day', /\/gv\/lich$/],
    ['/gv/gio-day', /\/gv\/bao-cao$/],
    ['/gv/ticket', /\/gv\/ho-tro$/],
  ] as const) {
    await page.goto(old);
    await expect(page).toHaveURL(next);
  }
  await page.goto(`/gv/buoi/${seed.chot}/diem-danh`);
  const crumbs = page.getByRole('navigation', { name: 'Đường dẫn' });
  await crumbs.getByRole('link', { name: 'Buổi dạy' }).click();
  await expect(page).toHaveURL(new RegExp(`/gv/buoi/${seed.chot}$`));
  if (!isPhone(page)) {
    await page.getByRole('button', { name: 'Thu gọn menu' }).click();
    await page
      .getByRole('navigation', { name: 'Menu Cổng Giáo viên' })
      .getByRole('link', { name: 'Lớp học' })
      .click();
    await expect(page).toHaveURL(/\/gv\/lop$/);
    await page.getByRole('button', { name: 'Mở rộng menu' }).click();
  }
  await expectAccessible(page);
});
