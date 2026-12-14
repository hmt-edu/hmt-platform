// GV-03 Lịch dạy (cổng giáo viên). Dữ liệu giả dựng bằng gv-diem-danh-seed.ts (hai buổi hôm nay của giáo viên riêng của bài, một buổi hôm nay của người khác).
// Máy tính: lưới tuần theo giờ; điện thoại: Ngày (mặc định) hoặc Tuần, không có Tháng (GV2-03). Chỉ buổi của mình (R-GV-08).
import { expect, test, type Locator, type Page } from '@playwright/test';
import { PASSWORD, expectAccessible, isPhone, loginStaff, pickOption } from './helpers';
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
// Bấm buổi mở Buổi dạy hoặc Điểm danh tuỳ trạng thái và giờ (canvas 10/12) nên khớp theo đầu địa chỉ.
const link = (id: string) => `a[href^="/gv/buoi/${id}"]:not(:has-text("Xem nhanh buổi tiếp theo"))`;
const opened = (id: string) => new RegExp(`/gv/buoi/${id}(/diem-danh)?$`);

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
  if (isPhone(page)) {
    // GV2-03: buổi chính không ghi tên loại; tên buổi gồm số buổi.
    await expect(page.locator(link(seed.chot))).toContainText(/Buổi \d+/);
  } else {
    // Anh Trường 08/12: ô lưới bốn dòng «giờ · B<số buổi>», dòng cuối là trạng thái; nền vàng nhạt cho Chốt lịch; không còn nút «?».
    const cell = page.locator(link(seed.chot));
    await expect(cell).toContainText(/\d{2}:\d{2}–\d{2}:\d{2} · B\d+/);
    await expect(cell).toContainText('Chốt lịch');
    await expect(cell).toHaveClass(/bg-warning-subtle/);
    await expect(page.getByRole('button', { name: 'Chú giải viền trái' })).toHaveCount(0);
  }
  await expectAccessible(page);
});

test('GV-03: bấm buổi dẫn tới các bước của buổi (GV-04)', async ({ page }) => {
  await loginStaff(page, nguoiDayBai('gv'));
  await expect(page).toHaveURL(/\/gv$/);
  await page.goto('/gv/lich');
  await page.locator(link(seed.chot)).click();
  await expect(page).toHaveURL(opened(seed.chot));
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
  if (isPhone(page)) {
    for (const name of ['Filters', 'Group By', 'Favorites'])
      await expect(page.getByRole('button', { name, exact: true })).toBeVisible();
  } else {
    // Artifact S02b (máy tính): MỘT bảng xổ ba cột mở từ ⌄ trong ô tìm, không còn ba nút rời.
    for (const name of ['Filters', 'Group By', 'Favorites'])
      await expect(page.getByRole('button', { name, exact: true })).toHaveCount(0);
    await page.getByRole('button', { name: 'Filters, Group By, Favorites' }).click();
    for (const name of ['Filters', 'Group By', 'Favorites'])
      await expect(page.getByRole('region', { name })).toBeVisible();
    await page.keyboard.press('Escape');
  }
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
    // RS-511 L2: cột mặc định theo canvas S02b.
    for (const name of ['Thứ', 'Mã lớp', 'Phòng', 'Sĩ số'])
      await expect(table.getByRole('columnheader', { name })).toBeVisible();
    await expect(table.getByRole('columnheader', { name: 'Giáo viên' })).toHaveCount(0);
    await expect(table.locator(link(seed.chot))).toBeVisible();
    await expect(table.locator(link(seed.khac))).toHaveCount(0);
  }
  await expectAccessible(page);
  if (isPhone(page)) await page.getByRole('button', { name: 'Favorites', exact: true }).click();
  else await page.getByRole('button', { name: 'Filters, Group By, Favorites' }).click();
  await page.getByRole('button', { name: /^Sắp quá hạn/ }).click();
  // Artifact S02b: không còn dòng tiêu đề «N buổi»; chân bảng ghi «Hiển thị N buổi · …» (Favorite đã áp thì bảng vẫn hiện, chân bảng đếm theo bộ lọc).
  // Điện thoại vẽ thẻ chip, không có chân bảng.
  const footer = page.getByText(/^Hiển thị \d+ buổi · Buổi quá hạn và còn thiếu xếp đầu$/);
  if (isPhone(page)) await expect(footer).toHaveCount(0);
  // Chân bảng chỉ có khi còn buổi sau khi áp Favorite; không còn buổi thì khung báo «Không có buổi nào …» (tuỳ ngày chạy bộ mẫu).
  else await expect(footer.or(page.getByText(/^Không có buổi nào/))).toBeVisible();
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
  // Anh Trường 08/12: nhãn thành trường lọc ở Filters, Kanban không còn hàng chip nhãn riêng (đếm sai theo tuần, F1).
  await expect(page.getByRole('group', { name: 'Lọc theo nhãn' })).toHaveCount(0);
  // F4: chữ chân bảng của Danh sách không hiện ở Kanban.
  await expect(page.getByText(/^Hiển thị \d+ buổi · /)).toHaveCount(0);
  await expectAccessible(page);
  await page.locator(link(seed.chot)).click();
  await expect(page).toHaveURL(opened(seed.chot));
});

test('GV-03: đổi tuần: tuần sau không có buổi hôm nay, về tuần này thấy lại', async ({ page }) => {
  await loginStaff(page, nguoiDayBai('gv'));
  await expect(page).toHaveURL(/\/gv$/);
  await page.goto('/gv/lich');
  await expect(page.locator(link(seed.chot))).toBeVisible();
  // Anh Trường 08/12 15:35: điện thoại cũng bỏ ‹ › và «Hôm nay»; chọn tuần bằng ô «Ngày học».
  if (isPhone(page)) {
    await expect(page.getByRole('button', { name: 'Hôm nay', exact: true })).toHaveCount(0);
    const week = page.getByRole('combobox', { name: 'Khoảng thời gian' });
    await pickOption(page, week, /^Tuần sau$/);
    await expect(page.locator(link(seed.chot))).toHaveCount(0);
    await pickOption(page, week, /^Tuần này$/);
    await expect(page.locator(link(seed.chot))).toBeVisible();
    return;
  }
  // Máy tính (canvas 10/12): có ‹ › và «Hôm nay» cạnh lịch; ô «Ngày học» vẫn chọn được, không có «Tất cả thời gian» ở kiểu Lịch.
  await page.getByRole('button', { name: 'Khoảng sau', exact: true }).click();
  await expect(page.locator(link(seed.chot))).toHaveCount(0);
  await page.getByRole('button', { name: 'Hôm nay', exact: true }).click();
  await expect(page.locator(link(seed.chot))).toBeVisible();
  // RS-511 / canvas S02: chip khoảng ngày nằm trong ô tìm, nút ▾ mở danh sách «Ngày học».
  const chip = (label: string) =>
    page.getByRole('button', { name: `Bỏ điều kiện: Ngày học: ${label}` });
  const pick = async (label: string) => {
    await page.getByRole('button', { name: 'Chọn ngày học' }).click();
    await page.getByRole('button', { name: label, exact: true }).click();
  };
  await expect(chip('Tuần này')).toBeVisible();
  await pick('Tuần sau');
  await expect(page.locator(link(seed.chot))).toHaveCount(0);
  await pick('Tuần này');
  await expect(page.locator(link(seed.chot))).toBeVisible();
  // F1: Danh sách tải theo ô «Ngày học»: Tháng này vẫn có buổi hôm nay.
  await page
    .getByRole('group', { name: 'Kiểu xem' })
    .getByRole('button', { name: 'Danh sách' })
    .click();
  const range = page.getByRole('combobox', { name: 'Khoảng thời gian' });
  await pickOption(page, range, /^Tháng này$/);
  await expect(
    page.getByRole('table', { name: 'Danh sách buổi dạy' }).locator(link(seed.chot)),
  ).toBeVisible();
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
  // Anh Trường 08/12: bỏ «Tháng trước/này/sau»; đổi sang Tháng thì ô «Ngày học» thành «Tháng này».
  await expect(page.getByRole('button', { name: 'Tháng sau' })).toHaveCount(0);
  await expect(
    page.getByRole('button', { name: 'Bỏ điều kiện: Ngày học: Tháng này' }),
  ).toBeVisible();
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
    // Bài LMS tạm ẩn (canvas GV11): đường bài giao về Chi tiết lớp.
    [
      '/gv/lop/00000000-0000-0000-0000-000000000000/bai-giao',
      /\/gv\/lop\/0{8}-0{4}-0{4}-0{4}-0{12}$/,
    ],
    ['/gv/viec-can-lam', /\/gv\/lich\?kieu=ds&goc=no$/],
    ['/gv/lich?loc=viec-con-no', /\/gv\/lich\?kieu=ds&goc=no$/],
  ] as const) {
    await page.goto(old);
    await expect(page).toHaveURL(next);
  }
  await page.goto(`/gv/buoi/${seed.chot}/diem-danh`);
  const crumbs = page.getByRole('navigation', { name: 'Đường dẫn' });
  await crumbs.getByRole('link', { name: 'Quay lại' }).click();
  await expect(page).toHaveURL(new RegExp(`/gv/buoi/${seed.chot}$`));
  if (!isPhone(page)) {
    await page.getByRole('button', { name: 'Thu gọn menu' }).click();
    await page
      .getByRole('navigation', { name: 'Menu Cổng Giáo viên' })
      .getByRole('link', { name: /Lịch dạy/ })
      .click();
    await expect(page).toHaveURL(/\/gv\/lich$/);
    await page.getByRole('button', { name: 'Mở rộng menu' }).click();
  }
  await expectAccessible(page);
});
