// Ảnh cỡ iPhone 390 × 844 cho Soi UX chấm (Chat 13:45 22/12): Lớp, Buổi học, Điểm danh, chạy trong CI bằng dữ liệu giả (không staging).
// Mỗi màn: chờ tải xong, đo chiều ngang trang (trang có tràn ngang không), chụp cả trang; ảnh và số đo gắn vào báo cáo Playwright
// và lưu vào thư mục anh-soi-ux/ (CI tải lên thành artifact «anh-soi-ux-…» cả khi xanh). Bài chỉ kiểm màn mở được, không chấm
// bố cục: việc chấm là của Soi UX. Dữ liệu giả dựng bằng gv-diem-danh-seed.ts (lớp CS5, buổi hôm nay, người dạy riêng của bài).
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { expect, test, type Page, type TestInfo } from '@playwright/test';
import pg from 'pg';
import { PASSWORD, enterAs } from './helpers';
import { DB_URL } from './bao-gia-seed';
import { seedAttendance, type AttendanceSeed } from './gv-diem-danh-seed';
import { donBuoiCuCuaBai } from './nguoi-day-bai';

const THU_MUC_ANH = process.env.ANH_SOI_UX ?? 'anh-soi-ux';

test.skip(!PASSWORD, 'Cần SEED_PASSWORD.');
// CI trên PR chỉ chạy dự án máy tính: bài chạy ở dự án máy tính với khung 390 × 844, bỏ ở dự án điện thoại để ảnh không chụp hai lần.
test.skip(({ isMobile }) => isMobile, 'Ảnh 390 chụp ở dự án máy tính với khung điện thoại.');
test.use({ viewport: { width: 390, height: 844 }, hasTouch: true });
test.describe.configure({ mode: 'serial' });

let seed: AttendanceSeed;
let classId = '';
// eslint-disable-next-line no-empty-pattern
test.beforeAll(async ({}, testInfo) => {
  await donBuoiCuCuaBai();
  seed = await seedAttendance(testInfo.project.name);
  const db = new pg.Client({ connectionString: DB_URL });
  await db.connect();
  try {
    classId =
      (
        await db.query<{ id: string }>(
          'select class_id as id from app.class_session where id = $1',
          [seed.chot],
        )
      ).rows[0]?.id ?? '';
  } finally {
    await db.end();
  }
});

/** Chụp cả trang, gắn ảnh và số đo chiều ngang vào báo cáo, lưu bản sao vào thư mục ảnh của CI. */
async function chup(page: Page, testInfo: TestInfo, ten: string) {
  await page.waitForLoadState('networkidle');
  // Chuỗi biểu thức (không hàm mũi tên): tsconfig của e2e không có kiểu DOM.
  const ngang = await page.evaluate<{ rong_man: number; rong_trang: number }>(
    '({ rong_man: window.innerWidth, rong_trang: document.documentElement.scrollWidth })',
  );
  const anh = await page.screenshot({ fullPage: true });
  mkdirSync(THU_MUC_ANH, { recursive: true });
  writeFileSync(join(THU_MUC_ANH, `${ten}.png`), anh);
  const soDo = {
    man: ten,
    duong_dan: new URL(page.url()).pathname,
    ...ngang,
    tran_ngang: ngang.rong_trang > ngang.rong_man,
  };
  writeFileSync(join(THU_MUC_ANH, `${ten}.json`), JSON.stringify(soDo, null, 2));
  await testInfo.attach(`${ten}.png`, { body: anh, contentType: 'image/png' });
  await testInfo.attach(`${ten}.json`, {
    body: JSON.stringify(soDo),
    contentType: 'application/json',
  });
}

test('Lớp: danh sách và chi tiết lớp ở cỡ 390', async ({ page }, testInfo) => {
  await enterAs(page, 'truongcs.cs5');
  await page.goto('/crm/lop');
  await expect(page.getByRole('main')).toBeVisible();
  await chup(page, testInfo, '390-lop-01-danh-sach');
  await page.goto(`/crm/lop/${classId}`);
  await expect(page.getByRole('main')).toBeVisible();
  await chup(page, testInfo, '390-lop-02-chi-tiet');
});

test('Buổi học: danh sách và chi tiết buổi ở cỡ 390', async ({ page }, testInfo) => {
  await enterAs(page, 'cskh.cs5');
  await page.goto('/crm/buoi-hoc');
  await expect(page.getByRole('main')).toBeVisible();
  await chup(page, testInfo, '390-buoi-01-danh-sach');
  await page.goto(`/crm/buoi-hoc/${seed.chot}`);
  await expect(page.getByRole('main')).toBeVisible();
  await chup(page, testInfo, '390-buoi-02-chi-tiet');
});

test('Điểm danh: danh sách và điểm danh một buổi ở cỡ 390', async ({ page }, testInfo) => {
  await enterAs(page, 'cskh.cs5');
  await page.goto('/crm/diem-danh');
  await expect(page.getByRole('main')).toBeVisible();
  await chup(page, testInfo, '390-diem-danh-01-danh-sach');
  await page.goto(`/crm/diem-danh/buoi/${seed.chot}`);
  await expect(page.getByRole('main')).toBeVisible();
  await chup(page, testInfo, '390-diem-danh-02-buoi');
});
