// P3d-2: màn Cơ hội (TS-07 danh sách, Kanban; TS-08 bản ghi; TS-09 chuyển giai đoạn; TS-06 tạo từ lead) và ô "Gắn với" cơ hội ở Lịch hẹn.
// Dữ liệu giả dựng bằng hàm nghiệp vụ (xem co-hoi-seed.ts), tìm bằng dấu riêng của từng dự án.
import { expect, test, type Page } from '@playwright/test';
import pg from 'pg';
import { PASSWORD, enterAs, expectAccessible, isPhone, pickChip, pickOption } from './helpers';
import { DB_URL, clearMark, seed, setupOf, type Seeded } from './co-hoi-seed';

test.skip(!PASSWORD || !DB_URL, 'Cần SEED_PASSWORD và DB_URL (dựng cơ hội giả).');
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

async function login(page: Page, account: string) {
  await enterAs(page, account);
  await expect(page).toHaveURL(/\/crm$/);
}

async function openRecord(page: Page, account: string, id: string) {
  await login(page, account);
  await page.goto(`/crm/co-hoi/${id}`);
  await expect(page.getByRole('heading', { level: 1, name: 'Cơ hội' })).toBeVisible();
}

/**
 * Gõ dấu của dự án vào ô tìm và CHỜ máy chủ nhận điều kiện tìm (ô tìm chờ người dùng gõ xong mới gửi).
 * Lỗi 15.2 trên CI (22/12): bật Group By ngay sau khi gõ thì lần đếm nhóm đầu chưa có điều kiện tìm, đếm cả cơ hội «Của tôi» do bài khác
 * tạo (ví dụ một cơ hội L8); bài bấm mở nhóm đó, rồi nhóm biến mất khi điều kiện tìm có hiệu lực, Playwright chờ nút đã mất tới hết giờ.
 */
async function searchMark(page: Page, mark: string) {
  const applied = page.waitForResponse(
    (r) =>
      r.url().includes('/rpc/') &&
      r.request().method() === 'POST' &&
      (r.request().postData() ?? '').includes(`"q":"${mark}"`),
  );
  await page.getByPlaceholder(/Tìm tên, SĐT, mã/).fill(mark);
  await applied;
}

const stageBar = (page: Page) => page.getByRole('navigation', { name: 'Giai đoạn' });
const toastText = (page: Page, text: string | RegExp) => page.getByText(text).first();
const dialogOf = (page: Page, name: string | RegExp) => page.getByRole('dialog', { name });

test('Danh sách: có Tạo, không Nhập; có Group By, Kanban; bấm dòng mở cơ hội', async ({
  page,
}, testInfo) => {
  const setup = setupOf(testInfo.project.name);
  await login(page, setup.account);
  await page.goto('/crm/co-hoi');
  await expect(page.getByRole('heading', { level: 1, name: 'Cơ hội' })).toBeVisible();
  await searchMark(page, setup.mark);
  const list = isPhone(page)
    ? page.getByRole('list', { name: 'Cơ hội' })
    : page.getByRole('table', { name: 'Cơ hội' });
  await expect(list.getByText(seeded.opportunity.fresh.code).first()).toBeVisible();
  await expect(list.getByText(seeded.opportunity.skip.code).first()).toBeVisible();
  // Tạo trực tiếp (R-CRM-01); nhập file chưa làm.
  await expect(page.getByRole('button', { name: 'Tạo', exact: true })).toBeVisible();
  await expect(page.getByRole('button', { name: 'Nhập', exact: true })).toHaveCount(0);
  await expect(page.getByRole('button', { name: 'Group By' })).toBeVisible();
  await expectAccessible(page);
  await list.getByRole('link', { name: 'Em Mới' }).first().click();
  await expect(page).toHaveURL(new RegExp(`/crm/co-hoi/${seeded.opportunity.fresh.id}$`));
});

test('Group By: chọn tới số cấp của tham số, nhãn Cấp 1/2/3, trường ngày có ô mức gom (Tháng mặc định)', async ({
  page,
}, testInfo) => {
  const setup = setupOf(testInfo.project.name);
  await login(page, setup.account);
  await page.goto('/crm/co-hoi');
  await expect(page.getByRole('heading', { level: 1, name: 'Cơ hội' })).toBeVisible();
  await page.getByRole('button', { name: 'Group By' }).click();
  const pick = (name: RegExp) => page.getByRole('button', { name }).last();
  await pick(/^Stage/).click();
  await pick(/^Sale phụ trách/).click();
  await pick(/^Ngày tạo/).click();
  await expect(page.getByText('Cấp 1')).toBeVisible();
  await expect(page.getByText('Cấp 2')).toBeVisible();
  await expect(page.getByText('Cấp 3')).toBeVisible();
  await expect(page.getByText(/Đã đủ \d+ cấp\. Bỏ một trường để chọn trường khác/)).toBeVisible();
  await expect(page.getByText('Thứ tự nhóm: Stage › Sale phụ trách › Ngày tạo')).toBeVisible();
  // Trường ngày đã chọn: ô mức gom, mặc định Tháng. Bỏ ba trường định danh: không có trong danh sách.
  await expect(page.getByRole('combobox', { name: /Mức gom của Ngày tạo/ })).toContainText('Tháng');
  await expect(page.getByRole('button', { name: /Tên phụ huynh|SĐT|Tên học sinh/ })).toHaveCount(0);
  await expectAccessible(page);
  // Bấm lại để bỏ: cấp sau dồn lên.
  await pick(/^Stage/).click();
  await expect(page.getByText('Cấp 3')).toHaveCount(0);
});

test('Group By 3 tầng: mở từng tầng, số mỗi tầng bằng tổng các nhóm con; Kanban rồi quay lại vẫn đủ cấp', async ({
  page,
}, testInfo) => {
  const setup = setupOf(testInfo.project.name);
  await login(page, setup.account);
  await page.goto('/crm/co-hoi');
  await expect(page.getByRole('heading', { level: 1, name: 'Cơ hội' })).toBeVisible();
  await searchMark(page, setup.mark);
  await page.getByRole('button', { name: 'Group By', exact: true }).click();
  const pick = (name: RegExp) => page.getByRole('button', { name }).last();
  await pick(/^Stage/).click();
  await pick(/^Sale phụ trách/).click();
  await pick(/^Cơ sở/).click();
  // Điện thoại: lựa chọn nằm trong bản nháp tới khi bấm «Áp dụng» (Escape bỏ bản nháp); máy tính áp ngay.
  if (isPhone(page)) await page.getByRole('button', { name: 'Áp dụng', exact: true }).click();
  else await page.keyboard.press('Escape');
  const groups = page.locator('button[aria-expanded]').filter({ hasText: /\(\d+\)/ });
  await expect(groups.first()).toBeVisible();
  // Mở nhóm cấp 1 (nếu đang đóng) rồi chụp một lần: [toạ độ ngang, số đếm] của mọi nút nhóm đang hiện.
  if ((await groups.first().getAttribute('aria-expanded')) === 'false')
    await groups.first().click();
  await expect.poll(() => groups.count()).toBeGreaterThan(1);
  const snapshot = async () =>
    Promise.all(
      (await groups.all()).map(async (g) => ({
        x: (await g.boundingBox())?.x ?? 0,
        n: Number(/\((\d+)\)/.exec((await g.textContent()) ?? '')?.[1]),
      })),
    );
  const nodes = await snapshot();
  // Con trực tiếp của một nút thụt vào hơn nút đó: số đếm (do máy chủ đếm) của các con cộng lại bằng số của nút cha.
  let checked = 0;
  nodes.forEach((parent, index) => {
    const childX = nodes[index + 1]?.x;
    if (childX === undefined || childX <= parent.x) return;
    let sum = 0;
    for (let j = index + 1; j < nodes.length && (nodes[j]?.x ?? 0) > parent.x; j += 1) {
      if (nodes[j]?.x === childX) sum += nodes[j]?.n ?? 0;
    }
    expect(sum).toBe(parent.n);
    checked += 1;
  });
  expect(checked).toBeGreaterThan(0);
  await expectAccessible(page);
  // Kanban: ẩn chip Group By, có dòng nhắc, vẫn giữ lựa chọn; quay lại Danh sách thì chip hiện lại, đủ cấp.
  const groupChip = page.getByRole('button', { name: /Bỏ điều kiện: Group By/ });
  await expect(groupChip).toBeVisible();
  await page.getByRole('button', { name: 'Kanban' }).click();
  await expect(page.getByText('Group By chỉ áp cho danh sách')).toBeVisible();
  await expect(groupChip).toHaveCount(0);
  await page.getByRole('button', { name: 'Danh sách' }).click();
  await expect(groupChip).toBeVisible();
  await page.getByRole('button', { name: 'Group By', exact: true }).click();
  await expect(page.getByText('Cấp 3')).toBeVisible();
});

test('15.2: lọc + Group By, mở cơ hội, quay về bằng đường dẫn «Cơ hội» (điện thoại: nút Back) thì còn bộ lọc; bấm menu thì về mặc định', async ({
  page,
}, testInfo) => {
  const setup = setupOf(testInfo.project.name);
  await login(page, setup.account);
  await page.goto('/crm/co-hoi');
  await expect(page.getByRole('heading', { level: 1, name: 'Cơ hội' })).toBeVisible();
  const searchBox = page.getByPlaceholder(/Tìm tên, SĐT, mã/);
  await searchMark(page, setup.mark);
  await page.getByRole('button', { name: 'Group By', exact: true }).click();
  await page
    .getByRole('button', { name: /^Stage/ })
    .last()
    .click();
  if (isPhone(page)) await page.getByRole('button', { name: 'Áp dụng', exact: true }).click();
  else await page.keyboard.press('Escape');
  const groupChip = page.getByRole('button', { name: /Bỏ điều kiện: Group By/ });
  await expect(groupChip).toBeVisible();
  // Mở mọi nhóm đang đóng để thấy dòng cơ hội.
  const closed = page.locator('button[aria-expanded="false"]').filter({ hasText: /\(\d+\)/ });
  await expect(
    page
      .locator('button[aria-expanded]')
      .filter({ hasText: /\(\d+\)/ })
      .first(),
  ).toBeVisible();
  while ((await closed.count()) > 0) await closed.first().click();
  await page.getByRole('link', { name: 'Em Mới' }).first().click();
  await expect(page).toHaveURL(new RegExp(`/crm/co-hoi/${seeded.opportunity.fresh.id}$`));

  if (isPhone(page)) await page.goBack();
  else
    await page
      .getByRole('navigation', { name: 'Đường dẫn' })
      .getByRole('link', { name: 'Cơ hội', exact: true })
      .click();
  await expect(page).toHaveURL(/\/crm\/co-hoi$/);
  await expect(searchBox).toHaveValue(setup.mark);
  await expect(groupChip).toBeVisible();

  // Từ trang cơ hội bấm mục «Cơ hội» trên thanh bên (máy tính): về mặc định, như Odoo.
  if (isPhone(page)) return;
  // Nhóm đang mở không được nhớ: mở lại để thấy dòng.
  while ((await closed.count()) > 0) await closed.first().click();
  await page.getByRole('link', { name: 'Em Mới' }).first().click();
  await expect(page).toHaveURL(new RegExp(`/crm/co-hoi/${seeded.opportunity.fresh.id}$`));
  await page
    .getByRole('navigation', { name: 'Menu CRM' })
    .getByRole('link', { name: 'Cơ hội', exact: true })
    .click();
  await expect(searchBox).toHaveValue('');
  await expect(groupChip).toHaveCount(0);
});

test('Tạo cơ hội trực tiếp: chặn ô trống; lưu xong mở cơ hội L1 không có lead gốc', async ({
  page,
}, testInfo) => {
  const setup = setupOf(testInfo.project.name);
  await login(page, setup.account);
  await page.goto('/crm/co-hoi');
  await page.getByRole('button', { name: 'Tạo', exact: true }).click();
  await expect(page).toHaveURL(/\/crm\/co-hoi\/moi$/);
  await page.getByRole('button', { name: 'Lưu', exact: true }).click();
  await expect(page.getByText('Nhập họ tên phụ huynh.')).toBeVisible();
  await expect(page.getByText('Chọn Source.', { exact: true })).toBeVisible();

  const name = `Chị ${setup.mark} tructiep`;
  const phone = `09${String(Date.now()).slice(-7)}${isPhone(page) ? '1' : '0'}`;
  await page.getByLabel('Họ tên', { exact: true }).fill(name);
  await page.getByLabel('Số điện thoại', { exact: true }).fill(phone);
  const combo = (label: string) => page.getByRole('combobox', { name: label, exact: true });
  // Khớp cả chữ: «Marketing» còn nằm trong «Telemarketing».
  // Source → Channel → Medium: chưa chọn ô trên thì ô dưới khoá; đổi Source thì Channel đã chọn bị xoá.
  await expect(combo('Channel')).toBeDisabled();
  await pickOption(page, combo('Source'), /^Marketing$/);
  await pickOption(page, combo('Channel'), 'Facebook Ads');
  await expect(combo('Medium')).toBeEnabled();
  await pickOption(page, combo('Source'), /^Event$/);
  await expect(combo('Channel')).not.toContainText('Facebook Ads');
  await expect(combo('Medium')).toBeDisabled();
  await pickOption(page, combo('Source'), /^Marketing$/);
  await pickOption(page, combo('Channel'), 'Website');
  await expectAccessible(page);
  await page.getByRole('button', { name: 'Lưu', exact: true }).click();
  await expect(page).toHaveURL(/\/crm\/co-hoi\/[0-9a-f-]{36}$/);
  await expect(toastText(page, /^Đã tạo cơ hội CO\d+\./)).toBeVisible();
  await expect(stageBar(page).getByRole('button', { name: /^L1/ })).toHaveAttribute(
    'aria-current',
    'step',
  );
  await expect(page.getByRole('button', { name: /Lead gốc/ })).toHaveCount(0);

  const code = (await toastText(page, /^Đã tạo cơ hội CO\d+\./).innerText()).match(/CO\d+/)![0];

  // Lọc nhanh «Tạo trực tiếp» (E-27-14): số đếm là tổng của danh sách; tick vào thì chỉ còn cơ hội không qua lead.
  await page.goto('/crm/co-hoi');
  await searchMark(page, setup.mark);
  const list = isPhone(page)
    ? page.getByRole('list', { name: 'Cơ hội' })
    : page.getByRole('table', { name: 'Cơ hội' });
  await expect(list.getByText(seeded.opportunity.fresh.code).first()).toBeVisible();
  await page.getByRole('button', { name: 'Filters', exact: true }).click();
  const direct = page.getByRole('checkbox', { name: /^Tạo trực tiếp \(\d+\)$/ });
  await expect(direct).toBeVisible();
  await direct.check();
  if (isPhone(page)) await page.getByRole('button', { name: 'Áp dụng' }).click();
  else await page.keyboard.press('Escape');
  await expect(list.getByText(seeded.opportunity.fresh.code)).toHaveCount(0);
  await expect(list.getByText(code).first()).toBeVisible();
});

test('Kanban: đủ tám cột L1 đến L8, cơ hội đúng cột', async ({ page }, testInfo) => {
  const setup = setupOf(testInfo.project.name);
  await login(page, setup.account);
  await page.goto('/crm/co-hoi');
  await searchMark(page, setup.mark);
  await page.getByRole('button', { name: 'Kanban', exact: true }).click();
  for (const stage of ['L1', 'L5', 'L6', 'L8']) {
    await expect(page.getByRole('heading', { name: new RegExp(`^${stage} `) })).toBeVisible();
  }
  await expect(page.getByText(seeded.opportunity.fresh.code).first()).toBeVisible();
  await expect(page.getByText(/^Cơ hội chỉ đi tới/)).toBeVisible();
});

test('Trang Cơ hội: thanh giai đoạn, sáu nút liên kết, nút chưa dùng được mờ, không còn tab Kiểm tra đầu vào', async ({
  page,
}, testInfo) => {
  const setup = setupOf(testInfo.project.name);
  await openRecord(page, setup.account, seeded.opportunity.gated.id);
  const crumbs = page.getByRole('navigation', { name: 'Đường dẫn' });
  await expect(crumbs.getByRole('link', { name: 'Cơ hội' })).toHaveAttribute('href', '/crm/co-hoi');
  await expect(stageBar(page).getByRole('button', { name: /^L5/ })).toHaveAttribute(
    'aria-current',
    'step',
  );
  await expect(page.getByRole('button', { name: 'Lịch hẹn 0' })).toBeVisible();
  await expect(page.getByRole('button', { name: 'Kiểm tra 1' })).toBeVisible();
  // Luật K3 16/10 (Chat 14:21 23/11): nút số đếm bấm được cả khi 0, mở danh sách lọc theo cơ hội (rỗng).
  await expect(page.getByRole('button', { name: 'Báo giá 0' })).toBeEnabled();
  await expect(page.getByRole('button', { name: 'Đơn hàng 0' })).toBeEnabled();
  await expect(page.getByRole('button', { name: 'Phụ huynh 1' })).toBeEnabled();
  await expect(page.getByRole('button', { name: 'Lead gốc 1' })).toBeEnabled();
  // Tạo báo giá (R-CRM-19): có ở bản ghi cơ hội cho người có quyền lập báo giá khi Bán hàng bật; có cả trên điện thoại (B-27-09).
  await expect(page.getByRole('button', { name: 'Tạo báo giá' })).toHaveCount(1);
  // Tạo đơn hàng (UI-O4, R-CRM-16): cơ hội L5 chưa tạo được nên nút mờ; có cả trên điện thoại (B-27-09).
  await expect(page.getByRole('button', { name: 'Tạo đơn hàng' })).toBeDisabled();
  // Cơ hội ở L5 và người dùng có quyền tạo phiếu: nút dùng được (P3e-2).
  await expect(page.getByRole('button', { name: 'Tạo phiếu Test' })).toBeEnabled();
  await expect(page.getByRole('button', { name: /^Đính kèm \(\d+\)$/ })).toHaveCount(0);
  // Nhóm con L5 do hệ thống gắn: ô khoá.
  await expect(page.getByLabel('Sub-stage')).toHaveAttribute('readonly', '');
  // Phiếu kiểm tra chỉ đi từ nút liên kết «Kiểm tra», không còn tab ở khối dưới (A-26-04).
  await expect(page.getByRole('tab', { name: /Kiểm tra đầu vào/ })).toHaveCount(0);
  await expectAccessible(page);
});

test('Chuyển giai đoạn bình thường: L1 sang L2, chọn nhóm con, ghi chú; giai đoạn đã qua bị khoá', async ({
  page,
}, testInfo) => {
  const setup = setupOf(testInfo.project.name);
  await openRecord(page, setup.account, seeded.opportunity.fresh.id);
  await stageBar(page).getByRole('button', { name: /^L2/ }).click();
  const dialog = dialogOf(page, /Chuyển sang L2/);
  await expect(dialog).toBeVisible();
  await expect(dialog.getByText(/Giai đoạn đã qua bị khoá/)).toBeVisible();
  await pickOption(page, dialog.getByRole('combobox', { name: 'Sub-stage' }), /L2A/);
  await dialog.getByLabel('Ghi chú').fill(`Gọi lần 1 ${setup.mark}`);
  await dialog.getByRole('button', { name: 'Chuyển giai đoạn' }).click();
  await expect(toastText(page, /Đã chuyển sang L2/)).toBeVisible();
  await expect(stageBar(page).getByRole('button', { name: /^L2/ })).toHaveAttribute(
    'aria-current',
    'step',
  );
  // Đi tới, không lùi: L1 đã qua, bấm không mở hộp.
  await stageBar(page).getByRole('button', { name: /^L1/ }).click({ force: true });
  await expect(dialogOf(page, /Chuyển sang/)).toHaveCount(0);
  // L6 do hệ thống chuyển.
  // aria-disabled nhưng vẫn bấm được để báo lý do (như bước đã qua).
  await stageBar(page).getByRole('button', { name: /^L6/ }).click({ force: true });
  await expect(toastText(page, /L6 do hệ thống chuyển/)).toBeVisible();
  // Ghi chú của hộp nằm trong cột ghi chú và hoạt động.
  await expect(page.getByText(`Gọi lần 1 ${setup.mark}`).first()).toBeVisible();
});

test('R-CRM-03: thiếu tên học sinh thì chặn L5, nêu ô thiếu, "Đi tới ô cần điền" mở chế độ Sửa', async ({
  page,
}, testInfo) => {
  const setup = setupOf(testInfo.project.name);
  await openRecord(page, setup.account, seeded.opportunity.nostudent.id);
  await stageBar(page).getByRole('button', { name: /^L5/ }).click();
  const dialog = dialogOf(page, /Chuyển sang L5/);
  await expect(dialog.getByText(/Từ L5 bắt buộc có/)).toBeVisible();
  await expect(dialog.getByText('Tên học sinh (đang trống)')).toBeVisible();
  await expect(dialog.getByText('Năm sinh học sinh (đang trống)')).toBeVisible();
  await expect(dialog.getByRole('button', { name: 'Chuyển giai đoạn' })).toBeDisabled();
  await dialog.getByRole('button', { name: 'Đi tới ô cần điền' }).click();
  await expect(page.getByRole('button', { name: 'Lưu' })).toBeVisible();
  await expect(page.getByText(/bắt buộc có tên học sinh/)).toBeVisible();
});

test('R-CRM-12: còn phiếu dang dở thì chặn L7, nêu mã phiếu, nút mở phiếu dùng được', async ({
  page,
}, testInfo) => {
  const setup = setupOf(testInfo.project.name);
  await openRecord(page, setup.account, seeded.opportunity.gated.id);
  await stageBar(page).getByRole('button', { name: /^L7/ }).click();
  const dialog = dialogOf(page, /Chuyển sang L7/);
  await expect(dialog.getByText(/Cơ hội còn phiếu Test đang dở/)).toBeVisible();
  await expect(dialog.getByRole('button', { name: /^Mở phiếu PKT/ })).toBeEnabled();
  await expect(dialog.getByRole('button', { name: 'Chuyển giai đoạn' })).toBeDisabled();
});

test('R-CRM-14, 16: bỏ qua test bắt lý do; L8 bắt nhóm con và xác nhận không hoàn tác', async ({
  page,
}, testInfo) => {
  const setup = setupOf(testInfo.project.name);
  await openRecord(page, setup.account, seeded.opportunity.skip.id);
  await stageBar(page).getByRole('button', { name: /^L7/ }).click();
  const skip = dialogOf(page, /Chuyển sang L7/);
  await expect(skip.getByText(/chưa có phiếu Test/)).toBeVisible();
  await expect(skip.getByRole('button', { name: 'Chuyển giai đoạn' })).toBeDisabled();
  // Lý do "Lý do khác" (BQ5) bắt ghi chú.
  await pickOption(page, skip.getByRole('combobox', { name: 'Lý do bỏ qua test' }), /^Lý do khác$/);
  await expect(skip.getByRole('button', { name: 'Chuyển giai đoạn' })).toBeDisabled();
  await skip.getByLabel('Ghi chú').fill('Đã test ở trung tâm khác');
  await skip.getByRole('button', { name: 'Chuyển giai đoạn' }).click();
  await expect(toastText(page, /Đã chuyển sang L7/)).toBeVisible();
  await expect(stageBar(page).getByRole('button', { name: /^L7/ })).toHaveAttribute(
    'aria-current',
    'step',
  );
  // L8: lý do bỏ qua (chưa có phiếu), xác nhận (nhóm con do hệ thống đặt).
  await stageBar(page).getByRole('button', { name: /^L8/ }).click();
  const l8 = dialogOf(page, /Chuyển sang L8/);
  await expect(l8.getByText(/^Chuyển L8 không hoàn tác được\./)).toBeVisible();
  await expect(l8.getByRole('button', { name: 'Chuyển L8' })).toBeDisabled();
  await pickOption(page, l8.getByRole('combobox', { name: 'Lý do bỏ qua test' }), /^Lý do khác$/);
  await l8.getByLabel(/^Ghi chú/).fill('Đã test ở trung tâm khác');
  // Không còn ô chọn nhóm con: hệ thống đặt L8A (anh chốt 05/12); vẫn phải tích xác nhận mới chuyển được.
  await expect(l8.getByRole('combobox', { name: 'Sub-stage' })).toHaveCount(0);
  await expect(l8.getByRole('button', { name: 'Chuyển L8' })).toBeDisabled();
  await l8.getByRole('checkbox').check();
  await l8.getByRole('button', { name: 'Chuyển L8' }).click();
  await expect(toastText(page, /Đã chuyển sang L8/)).toBeVisible();
  await expect(stageBar(page).getByRole('button', { name: /^L8/ })).toHaveAttribute(
    'aria-current',
    'step',
  );
});

test('Sửa thông tin học sinh rồi Lưu; Huỷ không lưu', async ({ page }, testInfo) => {
  const setup = setupOf(testInfo.project.name);
  await openRecord(page, setup.account, seeded.opportunity.fresh.id);
  await page.getByRole('button', { name: 'Sửa', exact: true }).click();
  await page.getByLabel('Trường học').fill('THCS Thử nghiệm');
  await page.getByRole('button', { name: 'Huỷ', exact: true }).click();
  await expect(page.getByText('THCS Thử nghiệm')).toHaveCount(0);
  await page.getByRole('button', { name: 'Sửa', exact: true }).click();
  await page.getByLabel('Trường học').fill('THCS Thử nghiệm');
  await page.getByRole('button', { name: 'Lưu' }).click();
  await expect(toastText(page, 'Đã lưu.')).toBeVisible();
  await expect(page.getByText('THCS Thử nghiệm').first()).toBeVisible();
});

test('Lịch hẹn của cơ hội: tạo từ trang Cơ hội, nút "Lịch hẹn" mở hộp lịch của cơ hội; Lịch hẹn tạo được gắn cơ hội', async ({
  page,
}, testInfo) => {
  const setup = setupOf(testInfo.project.name);
  await openRecord(page, setup.account, seeded.opportunity.fresh.id);
  await page.getByRole('button', { name: 'Lên lịch hẹn' }).click();
  const dialog = dialogOf(page, 'Tạo lịch hẹn');
  await expect(dialog.getByLabel('Gắn với')).toHaveValue(new RegExp(seeded.opportunity.fresh.code));
  await pickChip(dialog, 'Ngày mai');
  await pickChip(dialog, '09:00');
  await dialog.getByLabel(/Ghi chú/).fill(`Hẹn cơ hội ${setup.mark}`);
  await dialog.getByRole('button', { name: 'Tạo lịch hẹn' }).click();
  await expect(toastText(page, 'Đã tạo lịch hẹn.')).toBeVisible();
  await expect(page.getByText(`Hẹn cơ hội ${setup.mark}`).first()).toBeVisible();
  await page.getByRole('button', { name: 'Lịch hẹn 1' }).click();
  const list = dialogOf(page, `Lịch hẹn của ${seeded.opportunity.fresh.code}`);
  await expect(list.getByText(`Hẹn cơ hội ${setup.mark}`).first()).toBeVisible();
  await list.getByRole('button', { name: 'Đóng' }).last().click();
  await expect(list).toHaveCount(0);
  // Tạo ở «Việc của tôi»: ô "Gắn với" chọn được cơ hội.
  await page.goto('/crm/viec-cua-toi');
  await page.getByRole('button', { name: 'Tạo lịch hẹn', exact: true }).click();
  const create = dialogOf(page, 'Tạo lịch hẹn');
  await create.getByRole('combobox', { name: /Gắn với/ }).click();
  await page.getByPlaceholder('Gõ để tìm (không cần dấu)').fill(seeded.opportunity.skip.code);
  await page
    .getByRole('option', { name: new RegExp(`Cơ hội ${seeded.opportunity.skip.code}`) })
    .click();
  await expect(create.getByRole('combobox', { name: /Gắn với/ })).toContainText(
    seeded.opportunity.skip.code,
  );
  await pickChip(create, 'Ngày mai');
  await pickChip(create, '10:00');
  await create.getByLabel(/Ghi chú/).fill(`Hẹn gắn cơ hội ${setup.mark}`);
  await create.getByRole('button', { name: 'Tạo lịch hẹn' }).click();
  await expect(toastText(page, 'Đã tạo lịch hẹn.')).toBeVisible();
});

test('Luật 26/10: nút "Tạo cơ hội" ở trang Lead mờ (kèm lý do) khi lead chưa ở C4C, sáng khi ở C4C', async ({
  page,
}, testInfo) => {
  const setup = setupOf(testInfo.project.name);
  const setStage = async (stage: string, substage: string) => {
    const db = new pg.Client({ connectionString: DB_URL });
    await db.connect();
    try {
      await db.query('update app.lead set stage_code = $2, substage_code = $3 where id = $1', [
        seeded.lonelyLeadId,
        stage,
        substage,
      ]);
    } finally {
      await db.end();
    }
  };
  await setStage('C2', 'C2A');
  await login(page, setup.account);
  await page.goto(`/crm/lead/${seeded.lonelyLeadId}`);
  await expect(page.getByRole('heading', { level: 1, name: 'Lead' })).toBeVisible();
  // HMT-13 (lô C4 Soi UX 22/12): nút bị chặn vẫn bấm được, bấm thì hộp nêu lý do và nút đi tới C4C.
  const create = page.getByRole('button', { name: 'Tạo cơ hội' });
  await expect(create).toHaveAttribute('data-blocked', 'true');
  await create.click();
  const blocked = page.getByRole('alertdialog', { name: 'Chưa tạo được cơ hội' });
  await expect(blocked.getByText(/C4C.*Đủ điều kiện tạo cơ hội/)).toBeVisible();
  await expect(blocked.getByRole('button', { name: 'Chuyển sang C4C' })).toBeVisible();
  await blocked.getByRole('button', { name: 'Đã hiểu' }).click();
  await setStage('C4', 'C4B');
  await page.reload();
  await expect(page.getByRole('button', { name: 'Tạo cơ hội' })).toHaveAttribute(
    'data-blocked',
    'true',
  );
  await setStage('C4', 'C4C');
  await page.reload();
  await expect(page.getByRole('button', { name: 'Tạo cơ hội' })).not.toHaveAttribute(
    'data-blocked',
  );
});

test('Tạo cơ hội từ lead: hộp xác nhận; tạo xong mở cơ hội L1; tạo lần hai có cảnh báo và mở cơ hội cũ', async ({
  page,
}, testInfo) => {
  const setup = setupOf(testInfo.project.name);
  await login(page, setup.account);
  await page.goto(`/crm/lead/${seeded.lonelyLeadId}`);
  await expect(page.getByRole('heading', { level: 1, name: 'Lead' })).toBeVisible();
  await page.getByRole('button', { name: 'Tạo cơ hội' }).click();
  const dialog = dialogOf(page, 'Tạo cơ hội từ lead');
  // Soi UX Tuyển sinh dòng 24: hộp không còn câu giải thích cơ chế (L1, C4D, khớp số điện thoại).
  await expect(dialog.getByText(/bắt đầu ở giai đoạn L1/)).toHaveCount(0);
  await expect(dialog.getByText(/đã có .* cơ hội/)).toHaveCount(0);
  await expect(dialog.getByText('Học sinh đưa sang cơ hội')).toBeVisible();
  await dialog.getByRole('button', { name: 'Tạo cơ hội' }).click();
  await expect(toastText(page, /Đã tạo cơ hội CO\d+/)).toBeVisible();
  await expect(page).toHaveURL(/\/crm\/co-hoi\/[0-9a-f-]+$/);
  await expect(stageBar(page).getByRole('button', { name: /^L1/ })).toHaveAttribute(
    'aria-current',
    'step',
  );
  // Về Lead: nút "Cơ hội: 1" mở thẳng cơ hội; Tạo cơ hội lần hai phải xác nhận.
  await page.getByRole('button', { name: 'Lead gốc 1' }).click();
  await expect(page.getByRole('heading', { level: 1, name: 'Lead' })).toBeVisible();
  await page.getByRole('button', { name: 'Cơ hội 1' }).click();
  await expect(page).toHaveURL(/\/crm\/co-hoi\/[0-9a-f-]+$/);
  await page.getByRole('button', { name: 'Lead gốc 1' }).click();
  await page.getByRole('button', { name: 'Tạo cơ hội' }).click();
  const again = dialogOf(page, 'Tạo cơ hội từ lead');
  await expect(again.getByText(/Lead này đã có 1 cơ hội đang dùng/)).toBeVisible();
  await expect(again.getByRole('button', { name: 'Vẫn tạo thêm' })).toBeDisabled();
  await expect(again.getByRole('button', { name: 'Thêm học sinh vào cơ hội cũ' })).toBeVisible();
  await again.getByRole('button', { name: 'Mở cơ hội cũ' }).click();
  await expect(page).toHaveURL(/\/crm\/co-hoi\/[0-9a-f-]+$/);
});

test('R-CRM-34: cơ hội L6 do hệ thống gắn L6A, ô Sub-stage hiện L6A (không trống) và chọn tiếp được L6C', async ({
  page,
}, testInfo) => {
  const setup = setupOf(testInfo.project.name);
  // Mô phỏng phiếu Hoàn thành: hệ thống đưa cơ hội lên L6, nhóm con L6A (R-CRM-13).
  const db = new pg.Client({ connectionString: DB_URL });
  await db.connect();
  try {
    await db.query(
      "update app.opportunity set stage_code = 'L6', substage_code = 'L6A' where id = $1",
      [seeded.opportunity.gated.id],
    );
  } finally {
    await db.end();
  }
  await openRecord(page, setup.account, seeded.opportunity.gated.id);
  const substage = page.getByRole('combobox', { name: 'Sub-stage' });
  await expect(substage).toContainText(/L6A/);
  await pickOption(page, substage, /L6C/);
  await expect(toastText(page, 'Đã đổi nhóm con.')).toBeVisible();
  await expect(page.getByRole('combobox', { name: 'Sub-stage' })).toContainText(/L6C/);
});

test('Đường dẫn theo trang gốc: từ cơ hội bấm "Kiểm tra" thì nối tiếp "Cơ hội / <tên cơ hội> / mã phiếu", sống qua tải lại, bấm tên cơ hội quay về', async ({
  page,
}, testInfo) => {
  const setup = setupOf(testInfo.project.name);
  await openRecord(page, setup.account, seeded.opportunity.gated.id);
  const crumbs = page.getByRole('navigation', { name: 'Đường dẫn' });
  const oppTitle = (await crumbs.getByRole('listitem').last().innerText()).trim();
  await page.getByRole('button', { name: 'Kiểm tra 1' }).click();
  await expect(page).toHaveURL(/\/crm\/phieu-kiem-tra\/[0-9a-f-]+$/);
  const items = crumbs.getByRole('listitem');
  if (isPhone(page)) {
    // Điện thoại: chỉ hiện hai mục cuối (tên cơ hội và mã phiếu), mục đầu ẩn.
    await expect(items).toHaveCount(2);
    await expect(items.first()).toContainText(oppTitle);
    await expect(crumbs.locator('li')).toHaveCount(4);
    return;
  }
  await expect(items).toHaveCount(4);
  await expect(items.nth(1)).toContainText('Cơ hội');
  await expect(crumbs.getByRole('link', { name: 'Cơ hội' })).toHaveAttribute('href', '/crm/co-hoi');
  await expect(crumbs.getByRole('link', { name: oppTitle })).toHaveAttribute(
    'href',
    `/crm/co-hoi/${seeded.opportunity.gated.id}`,
  );
  // H1: không còn tầng danh sách «Phiếu Test» giữa cơ hội và phiếu.
  await expect(crumbs.getByRole('link', { name: 'Phiếu Test' })).toHaveCount(0);
  await expect(items.last()).toContainText(/^PKT\d+/);
  // Tải lại trang: đường dẫn vẫn nối tiếp (nằm trong lịch sử trình duyệt).
  await page.reload();
  await expect(items).toHaveCount(4);
  // Bấm tên cơ hội trong đường dẫn: về đúng cơ hội, đường dẫn không nối dài.
  const testUrl = page.url();
  await crumbs.getByRole('link', { name: oppTitle }).click();
  await expect(page).toHaveURL(new RegExp(`/crm/co-hoi/${seeded.opportunity.gated.id}$`));
  await expect(items).toHaveCount(3);
  // Vào thẳng địa chỉ phiếu (không có trang gốc): đường dẫn theo menu như cũ.
  await page.goto(testUrl);
  await expect(items).toHaveCount(3);
  await expect(items.nth(1)).toContainText('Phiếu Test');

  // Từ danh sách lọc theo cơ hội: bấm mã cha trong trang thì về đúng chuỗi của cơ hội, không nối dài.
  await openRecord(page, setup.account, seeded.opportunity.gated.id);
  await page.getByRole('button', { name: 'Báo giá 0' }).click();
  await expect(page).toHaveURL(/\/crm\/bao-gia\?co-hoi=/);
  await expect(items).toHaveCount(4);
  await page.getByRole('button', { name: seeded.opportunity.gated.code, exact: true }).click();
  await expect(page).toHaveURL(new RegExp(`/crm/co-hoi/${seeded.opportunity.gated.id}$`));
  await expect(items).toHaveCount(3);
});

test('Cơ hội hiện ghi chú của lead gốc kèm nhãn "Từ Lead LD…"; ghi chú của cơ hội không có nhãn', async ({
  page,
}, testInfo) => {
  const setup = setupOf(testInfo.project.name);
  const db = new pg.Client({ connectionString: DB_URL });
  await db.connect();
  try {
    await db.query(
      `insert into app.note (entity_type, entity_id, body)
       select 'LEAD', o.lead_id, $2::text from app.opportunity o where o.id = $1`,
      [seeded.opportunity.nostudent.id, `Gọi lần một ${setup.mark}`],
    );
  } finally {
    await db.end();
  }
  await openRecord(page, setup.account, seeded.opportunity.nostudent.id);
  const chatter = page.getByRole('region', { name: 'Ghi chú & hoạt động' });
  await expect(chatter.getByText(`Gọi lần một ${setup.mark}`)).toBeVisible();
  await expect(chatter.getByText(/Từ Lead LD\d+/)).toBeVisible();
  // Viết ghi chú ở cơ hội: hiện ở cơ hội, không có nhãn "Từ Lead".
  await chatter.getByPlaceholder(/Viết ghi chú/).fill(`Tư vấn ${setup.mark}`);
  await chatter.getByRole('button', { name: 'Gửi ghi chú' }).click();
  await expect(chatter.getByText(`Tư vấn ${setup.mark}`)).toBeVisible();
  await expect(chatter.getByText(/Từ Lead LD\d+/)).toHaveCount(1);
});

// Anh Trường 09:27 29/12 (Chat 09:29): bỏ co vừa khung. Mỗi bước đủ «mã + tên», bước hiện tại không rộng gấp đôi; thiếu chỗ
// thì trượt ngang TRONG thanh, trang không cuộn ngang; mở ra thấy trọn bước hiện tại.
test('Thanh giai đoạn L1–L8: đủ mã + tên, trượt ngang trong thanh, trang không tràn ngang', async ({
  page,
}, testInfo) => {
  test.skip(isPhone(page), 'Điện thoại: thanh giai đoạn theo khuôn điện thoại.');
  const setup = setupOf(testInfo.project.name);
  await openRecord(page, setup.account, seeded.opportunity.fresh.id);
  const bar = stageBar(page);
  const box = await bar.boundingBox();
  const steps = bar.getByRole('button');
  await expect(steps).toHaveCount(8);
  // Không bước nào cắt chữ (không «…»): bề rộng chữ không vượt bề rộng nút.
  const cut = await page.evaluate<string[]>(
    `[...document.querySelectorAll('nav[aria-label="Giai đoạn"] button')]
      .filter((el) => el.scrollWidth > el.clientWidth + 1).map((el) => el.textContent)`,
  );
  expect(cut).toEqual([]);
  // Bước hiện tại không rộng gấp đôi bước bên cạnh.
  const current = bar.locator('[aria-current="step"]');
  const cw = (await current.boundingBox())?.width ?? 0;
  const widths: number[] = [];
  for (const b of await steps.all()) widths.push((await b.boundingBox())?.width ?? 0);
  expect(cw).toBeLessThan(Math.max(...widths.filter((w) => w !== cw), 1) * 1.8);
  // Bước hiện tại nằm trọn trong khung thanh.
  const cb = await current.boundingBox();
  expect((cb?.x ?? 0) >= (box?.x ?? 0) - 1).toBe(true);
  expect((cb?.x ?? 0) + (cb?.width ?? 0) <= (box?.x ?? 0) + (box?.width ?? 0) + 1).toBe(true);
  // Trang không cuộn ngang.
  const pageOverflow = await page.evaluate<number>(
    'document.documentElement.scrollWidth - document.documentElement.clientWidth',
  );
  expect(pageOverflow).toBeLessThanOrEqual(0);
});

// Soi UX 22/12 (TS-L6 dòng 38): «Chăm sóc lại» hiện đúng chỗ nút «Dừng chăm sóc» vừa bấm và chạy luôn không hỏi.
test('Chăm sóc lại hỏi lại trước khi mở: Quay lại thì vẫn dừng, xác nhận thì mở lại', async ({
  page,
}, testInfo) => {
  const setup = setupOf(testInfo.project.name);
  await openRecord(page, setup.account, seeded.opportunity.skip.id);
  await page.getByRole('button', { name: 'Dừng chăm sóc', exact: true }).click();
  const stop = dialogOf(page, 'Dừng chăm sóc');
  for (const label of ['Nhóm lý do', 'Lý do dừng chăm sóc']) {
    await stop.getByRole('combobox', { name: label }).first().click();
    await page.getByRole('option').first().click();
  }
  await stop.getByRole('button', { name: 'Dừng chăm sóc', exact: true }).click();
  const resume = page.getByRole('button', { name: 'Chăm sóc lại', exact: true });
  await expect(resume).toBeVisible();

  await resume.click();
  const ask = page.getByRole('alertdialog', { name: 'Chăm sóc lại cơ hội?' });
  await expect(ask.getByText(/Khác Tái khai thác/)).toBeVisible();
  await ask
    .getByRole('button', { name: /Quay lại|Huỷ/ })
    .first()
    .click();
  await expect(ask).toHaveCount(0);
  await expect(resume).toBeVisible();

  await resume.click();
  await ask.getByRole('button', { name: 'Chăm sóc lại', exact: true }).click();
  await expect(toastText(page, /^Đã chăm sóc lại /)).toBeVisible();
  await expect(page.getByRole('button', { name: 'Dừng chăm sóc', exact: true })).toBeVisible();
});
