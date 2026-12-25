// Cụm Buổi A: BUOI-01 danh sách buổi, BUOI-02 bản ghi, BUOI-03 điểm danh vận hành, BUOI-11 vắng / chưa đến, và cột "Ghi chú vận hành (chỉ xem)" của GV-05.
// Dữ liệu giả dựng bằng gv-diem-danh-seed.ts (lớp CS5, buổi hôm nay do giáo viên riêng của bài dạy, xem nguoi-day-rieng.ts). Máy tính: cổng CRM ưu tiên máy tính nên chỉ chạy dự án may-tinh.
import { expect, test } from '@playwright/test';
import pg from 'pg';
import { PASSWORD, enterAs, loginStaff, pickOption } from './helpers';
import { DB_URL } from './bao-gia-seed';
import { markAsAssistant, seedAttendance, type AttendanceSeed } from './gv-diem-danh-seed';
import { donBuoiCuCuaBai, nguoiDayBai } from './nguoi-day-bai';

test.skip(!PASSWORD, 'Cần SEED_PASSWORD.');
test.skip(({ isMobile }) => isMobile, 'Cổng CRM ưu tiên máy tính.');
test.describe.configure({ mode: 'serial' });

let seed: AttendanceSeed;
let classCode = '';
// eslint-disable-next-line no-empty-pattern
test.beforeAll(async ({}, testInfo) => {
  await donBuoiCuCuaBai();
  seed = await seedAttendance(testInfo.project.name);
  const db = new pg.Client({ connectionString: DB_URL });
  await db.connect();
  try {
    classCode =
      (
        await db.query<{ code: string }>(
          'select c.code from app.class_session s join app.class c on c.id = s.class_id where s.id = $1',
          [seed.chot],
        )
      ).rows[0]?.code ?? '';
  } finally {
    await db.end();
  }
});

test('BUOI-01: danh sách mặc định hôm nay, tìm theo mã lớp thấy buổi, bấm Mở sang BUOI-02', async ({
  page,
}) => {
  await enterAs(page, 'cskh.cs5');
  await page.goto('/crm/buoi-hoc');
  await expect(page.getByRole('heading', { level: 1, name: 'Buổi học' })).toBeVisible();
  await page.getByRole('searchbox').fill(classCode);
  const link = page.locator(`a[href="/crm/buoi-hoc/${seed.chot}"]`).first();
  await expect(link).toBeVisible();
  // Chat 11:52 25/12 (khổ 1280/1440): mặc định 9 cột; Có mặt, Tình trạng, Hạn hoàn tất có sẵn; cột tiến độ khác bật ở «Cột».
  for (const name of ['Có mặt', 'Tình trạng', 'Hạn hoàn tất']) {
    await expect(page.getByRole('columnheader', { name, exact: true })).toBeVisible();
  }
  for (const name of ['Nhận xét', 'BTVN', 'Đã xuất phiếu', 'Báo cáo lớp', 'Phòng']) {
    await expect(page.getByRole('columnheader', { name, exact: true })).toHaveCount(0);
  }
  await expect(page.getByText('Chưa xuất', { exact: true })).toHaveCount(0);
  await expect(page.getByRole('columnheader', { name: 'Môn', exact: true })).toHaveCount(0);
  await expect(page.getByRole('columnheader', { name: 'Cơ sở', exact: true })).toHaveCount(0);
  await link.click();
  await expect(page).toHaveURL(new RegExp(`/crm/buoi-hoc/${seed.chot}$`));
});

test('BUOI-02: bản ghi buổi Chốt lịch có nút Điểm danh mở tab Điểm danh (khung BUOI02); Tổng quan có hạn hoàn tất', async ({
  page,
}) => {
  await enterAs(page, 'cskh.cs5');
  await page.goto(`/crm/buoi-hoc/${seed.chot}`);
  await expect(page.getByRole('button', { name: 'Chốt danh sách' })).toHaveCount(0);
  // B-30-15 (GV2-08, migration 751): hạn hoàn tất, hạn xuất và khối Báo cáo lớp và phiếu từng em (chỉ đọc).
  await expect(page.getByText('Hạn hoàn tất', { exact: true })).toBeVisible();
  await expect(page.getByText('Hạn xuất báo cáo lớp', { exact: true })).toBeVisible();
  await expect(page.getByRole('heading', { name: 'Báo cáo lớp và phiếu từng em' })).toBeVisible();
  await expect(page.getByText('Chưa xuất', { exact: true })).toBeVisible();
  await expect(page.getByText('Người xuất gần nhất', { exact: true })).toBeVisible();
  await page.getByRole('button', { name: 'Điểm danh', exact: true }).click();
  await expect(page.getByRole('tab', { name: 'Điểm danh', exact: true })).toHaveAttribute(
    'aria-selected',
    'true',
  );
  for (const name of seed.names)
    await expect(page.getByRole('group', { name: `Điểm danh ${name}` })).toBeVisible();
});

test('BUOI-02: buổi Nháp có nút Chốt lịch; chốt xong thì thành Chốt lịch', async ({ page }) => {
  await enterAs(page, 'cskh.cs5');
  await page.goto(`/crm/buoi-hoc/${seed.nhap}`);
  await expect(page.getByText('Buổi ở Nháp: danh sách chưa chốt', { exact: false })).toBeVisible();
  await page.getByRole('button', { name: 'Chốt danh sách' }).click();
  await page.getByRole('alertdialog').getByRole('button', { name: 'Chốt danh sách' }).click();
  await expect(page.getByText('Đã chốt danh sách', { exact: true })).toBeVisible();
  await expect(page.getByRole('button', { name: 'Điểm danh', exact: true })).toBeVisible();
});

test('BUOI-03: bấm là lưu, Hoàn tác một bước, «Còn lại: Có mặt» (khung BUOI15)', async ({
  page,
}) => {
  await enterAs(page, 'cskh.cs5');
  await page.goto(`/crm/diem-danh/buoi/${seed.chot}`);
  await expect(page.getByText('Còn 3 chưa điểm danh', { exact: true })).toBeVisible();
  const first = page.getByRole('group', { name: `Điểm danh ${seed.names[0]}` });
  await first.getByRole('button', { name: 'Muộn' }).click();
  await expect(first.getByRole('button', { name: 'Muộn' })).toHaveAttribute('aria-pressed', 'true');
  await page.getByRole('button', { name: 'Hoàn tác' }).click();
  await expect(page.getByText('Còn 3 chưa điểm danh', { exact: true })).toBeVisible();
  await page.getByRole('button', { name: 'Còn lại: Có mặt' }).click();
  await expect(page.getByText('3 có mặt', { exact: true })).toBeVisible();
  await expect(page.getByRole('button', { name: 'Còn lại: Có mặt' })).toHaveCount(0);
  await page.reload();
  await expect(page.getByText('3 có mặt', { exact: true })).toBeVisible();
});

test('Điểm danh: một bảng, lọc Vắng hiện em giáo viên ghi Vắng, không hiện em Có mặt; ghi liên hệ rồi đọc lại', async ({
  page,
}) => {
  await markAsAssistant(seed.chot, seed.names[1], 'VANG_KHONG_PHEP');
  await markAsAssistant(seed.chot, seed.names[2], 'CO_MAT');
  await enterAs(page, 'cskh.cs5');
  await page.goto('/crm/diem-danh');
  await expect(page.getByRole('heading', { level: 1, name: 'Điểm danh' })).toBeVisible();
  await page.getByRole('button', { name: 'Filters' }).click();
  // Không lọc «Chưa vào lớp» ở đây: bộ lọc đó chỉ tính buổi đã bắt đầu nên phụ thuộc giờ chạy (luật được kiểm ở pgTAP 701).
  await page.getByRole('checkbox', { name: /^Vắng/ }).check();
  await page.keyboard.press('Escape');
  const table = page.getByRole('table', { name: 'Điểm danh' });
  // Buổi "khác" của seed cũng có em này nhưng chưa ai ghi: chỉ xét dòng giáo viên đã tích Vắng.
  const row = table
    .getByRole('row')
    .filter({ hasText: seed.names[1] })
    .filter({ hasText: 'tích lúc' });
  await expect(row).toContainText('Vắng');
  await expect(
    table.getByRole('row').filter({ hasText: seed.names[2] }).filter({ hasText: 'tích lúc' }),
  ).toHaveCount(0);
  await pickOption(
    page,
    row.getByRole('combobox', { name: `Lý do liên hệ ${seed.names[1]}` }),
    'Không nghe máy',
  );
  await row.getByRole('button', { name: 'Lưu' }).click();
  await expect(page.getByText('Đã ghi liên hệ phụ huynh', { exact: true })).toBeVisible();
  await expect(row).toContainText('Không nghe máy');
});

test('GV-05: giáo viên không thấy lý do liên hệ phụ huynh do vận hành ghi (R-DD-05)', async ({
  page,
}) => {
  await loginStaff(page, nguoiDayBai('gv'));
  await expect(page).toHaveURL(/\/gv$/);
  await page.goto(`/gv/buoi/${seed.chot}/diem-danh`);
  const li = page.getByRole('listitem').filter({ hasText: seed.names[1] });
  await expect(li).toBeVisible();
  await expect(li).not.toContainText('Không nghe máy');
  // S05 (mig 872): cột «Ghi chú vận hành» nay có, nhưng chỉ chứa «Ghi chú gửi giáo viên» (ops_visible_note), không phải ops_note ở trên.
  await expect(li).toContainText('Ghi chú vận hành: —');
});

test('Điểm danh: cskh gõ «Ghi chú gửi GV», tải lại còn chữ; giáo viên thấy ở «Ghi chú vận hành»', async ({
  page,
  browser,
}) => {
  const name = seed.names[0];
  await enterAs(page, 'cskh.cs5');
  await page.goto('/crm/diem-danh');
  await page.getByRole('searchbox').fill(name);
  // Em này có cả ở buổi «khác»: chỉ ghi ở dòng của buổi Chốt lịch do giáo viên của bài dạy.
  const row = page
    .getByRole('table', { name: 'Điểm danh' })
    .getByRole('row')
    .filter({ has: page.locator(`a[href="/crm/buoi-hoc/${seed.chot}"]`) })
    .filter({ hasText: name });
  await row.getByRole('button', { name: `Sửa ghi chú gửi giáo viên ${name}` }).click();
  await row.getByRole('textbox', { name: `Ghi chú gửi giáo viên ${name}` }).fill('Em xin về sớm');
  await row.getByRole('button', { name: 'Lưu' }).click();
  await expect(page.getByText('Đã lưu ghi chú gửi giáo viên', { exact: true })).toBeVisible();
  await page.reload();
  await page.getByRole('searchbox').fill(name);
  await expect(row).toContainText('Em xin về sớm');

  // Giáo viên đăng nhập ở trình duyệt riêng để không dính phiên CSKH.
  const gv = await (await browser.newContext()).newPage();
  await loginStaff(gv, nguoiDayBai('gv'));
  await expect(gv).toHaveURL(/\/gv$/);
  await gv.goto(`/gv/buoi/${seed.chot}/diem-danh`);
  await expect(gv.getByRole('listitem').filter({ hasText: name })).toContainText(
    'Ghi chú vận hành: Em xin về sớm',
  );
  await gv.context().close();
});

test('BUOI-02: buổi Kiểm tra có khối «Bài kiểm tra», sửa Phạm vi và Điểm tối đa, tải lại còn', async ({
  page,
}) => {
  const db = new pg.Client({ connectionString: DB_URL });
  await db.connect();
  try {
    await db.query("update app.class_session set type_code = 'KIEM_TRA' where id = $1", [
      seed.khac,
    ]);
  } finally {
    await db.end();
  }
  await enterAs(page, 'cskh.cs5');
  await page.goto(`/crm/buoi-hoc/${seed.khac}`);
  await page.getByRole('button', { name: 'Sửa bài kiểm tra' }).click();
  const form = page.getByRole('form', { name: 'Bài kiểm tra' });
  await form.getByLabel('Phạm vi kiến thức').fill('Phân thức đại số');
  await form.getByLabel('Điểm tối đa').fill('20');
  await form.getByRole('button', { name: 'Lưu' }).click();
  await expect(page.getByText('Đã lưu bài kiểm tra', { exact: true })).toBeVisible();
  await page.reload();
  await expect(page.getByText('Phân thức đại số', { exact: true })).toBeVisible();
});
