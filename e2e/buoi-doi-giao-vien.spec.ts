// BUOI-13 Đổi giáo viên, trợ giảng cho một buổi (dạy thay): CSKH có quyền Sửa buổi; chỉ buổi Nháp, Đã chốt. Máy tính (cổng CRM ưu tiên máy tính).
import { expect, test } from '@playwright/test';
import pg from 'pg';
import { DB_URL } from './bao-gia-seed';
import { PASSWORD, enterAs, pickOption, sessionAction, openSessionAttendance } from './helpers';
import { seedAttendance, type AttendanceSeed } from './gv-diem-danh-seed';
import { donBuoiCuCuaBai, nguoiDayBai } from './nguoi-day-bai';

test.skip(!PASSWORD, 'Cần SEED_PASSWORD.');
test.skip(({ isMobile }) => isMobile, 'Cổng CRM ưu tiên máy tính.');
test.describe.configure({ mode: 'serial' });

let seed: AttendanceSeed;
// eslint-disable-next-line no-empty-pattern
test.beforeAll(async ({}, testInfo) => {
  await donBuoiCuCuaBai();
  seed = await seedAttendance(testInfo.project.name);
  // Buổi «khác» sang 20:00–21:30: trợ giảng riêng của bài đã trợ giảng buổi Chốt lịch 18:00–19:30 hôm nay, gán vào buổi cùng giờ sẽ
  // bị chặn vì chồng giờ (R-LOP-08, 08/12/2026). Dữ liệu giả.
  const db = new pg.Client({ connectionString: DB_URL });
  await db.connect();
  try {
    await db.query(
      `update app.class_session set start_time = '20:00', end_time = '21:30' where id = $1`,
      [seed.khac],
    );
  } finally {
    await db.end();
  }
});

/** Tên hiển thị trợ giảng riêng của bài: «Trợ giảng e2e buoi-doi-giao-vien mt (giả)» (xem taiKhoanNguoiDayRieng). */
function tenTroGiangRieng(): string {
  const [, bai, p] = nguoiDayBai('tg').split('.');
  return `Trợ giảng e2e ${bai} ${p} (giả)`;
}

test('BUOI-13: chưa đổi gì thì chưa cho lưu; đổi trợ giảng, lưu, bản ghi hiện trợ giảng mới', async ({
  page,
}) => {
  await enterAs(page, 'cskh.cs5');
  await page.goto(`/crm/buoi-hoc/${seed.khac}`);
  await sessionAction(page, 'Đổi giáo viên');
  const dialog = page.getByRole('dialog', { name: 'Đổi giáo viên' });
  const save = dialog.getByRole('button', { name: 'Lưu người dạy' });
  await expect(save).toBeDisabled();
  const tenTg = tenTroGiangRieng();
  await pickOption(page, dialog.getByRole('combobox', { name: 'Trợ giảng' }), tenTg);
  await expect(save).toBeEnabled();
  await save.click();
  await expect(page.getByText('Đã đổi người dạy', { exact: true })).toBeVisible();
  await expect(page.getByText(tenTg).first()).toBeVisible();
});

test('BUOI-13: Sale chỉ xem được buổi, không có nút Đổi giáo viên (thiếu quyền Buổi học · Sửa)', async ({
  page,
}) => {
  await enterAs(page, 'sale.cs5');
  await page.goto(`/crm/buoi-hoc/${seed.khac}`);
  await openSessionAttendance(page);
  await expect(page.getByRole('heading', { name: 'Danh sách và điểm danh' })).toBeVisible();
  await expect(page.getByRole('button', { name: 'Hành động' })).toHaveCount(0);
});
