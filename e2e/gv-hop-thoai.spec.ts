// Hai hộp thoại màn Buổi dạy (khung GV2-01_hop_thoai_ticket, _bao_van_hanh; migration 757). Máy tính và iPhone.
// Dữ liệu giả: gv-diem-danh-seed.ts, buổi Nháp lùi về hôm qua (đã tới giờ học), buổi Đã chốt chuyển Done.
import { expect, test } from '@playwright/test';
import pg from 'pg';
import { DB_URL } from './bao-gia-seed';
import { seedAttendance, type AttendanceSeed } from './gv-diem-danh-seed';
import { PASSWORD, expectAccessible, isPhone, loginStaffUntil } from './helpers';
import { donBuoiCuCuaBai, nguoiDayBai } from './nguoi-day-bai';

test.skip(!PASSWORD || !DB_URL, 'Cần SEED_PASSWORD và DB_URL (dựng buổi học giả).');
test.describe.configure({ mode: 'serial' });

let seed: AttendanceSeed;

// eslint-disable-next-line no-empty-pattern
test.beforeAll(async ({}, testInfo) => {
  await donBuoiCuCuaBai();
  seed = await seedAttendance(testInfo.project.name);
  const db = new pg.Client({ connectionString: DB_URL });
  await db.connect();
  try {
    await db.query(
      `insert into app.feature_flag (module_code, branch_id, enabled)
       select 'AFTERSALE', id, true from app.branch where code = 'CS5'
       on conflict (module_code, branch_id) do update set enabled = true`,
    );
    await db.query('begin');
    await db.query("set local session_replication_role = 'replica'");
    await db.query(
      `update app.class_session set session_date = (now() at time zone 'Asia/Ho_Chi_Minh')::date - 1 where id = $1`,
      [seed.nhap],
    );
    await db.query(
      `update app.session_attendance set teacher_status_code = 'CO_MAT' where session_id = $1`,
      [seed.chot],
    );
    await db.query(`update app.class_session set status_code = 'DONE' where id = $1`, [seed.chot]);
    // Máy chủ chỉ nhận ticket cho em đang ghi danh ở lớp: ghi danh em thứ hai (dữ liệu giả).
    const code = `GDE2EHT${Date.now()}${testInfo.project.name === 'dien-thoai' ? 'D' : 'M'}`;
    await db.query(
      `insert into app.enrollment (code, student_id, parent_id, branch_id, subject_code)
       select $1, id, parent_id, branch_id, 'TOAN' from app.student where full_name = $2`,
      [code, seed.names[1]],
    );
    await db.query(
      `insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date)
       select e.id, s.class_id, s.branch_id, s.session_date
         from app.enrollment e, app.class_session s where e.code = $1 and s.id = $2`,
      [code, seed.chot],
    );
    await db.query('commit');
  } finally {
    await db.end();
  }
});

test('Báo vận hành: buổi Nháp đã tới giờ học; gửi lần hai trả báo đang mở', async ({ page }) => {
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.goto(`/gv/buoi/${seed.nhap}`);
  const open = page.getByRole('button', { name: 'Báo vận hành' });
  await open.click();
  const dialog = page.getByRole('dialog', { name: 'Báo vận hành' });
  await expect(dialog.getByLabel('Nội dung báo')).toHaveValue(
    'Đã tới giờ học, danh sách học sinh chưa chốt',
  );
  await expectAccessible(page);
  await dialog.getByLabel('Ghi chú thêm').fill('Lớp giả đã vào phòng');
  await dialog.getByRole('button', { name: 'Báo vận hành' }).click();
  await expect(page.getByText(/^Đã báo vận hành: /)).toBeVisible();
  await expect(dialog).toHaveCount(0);
  await open.click();
  await dialog.getByRole('button', { name: 'Báo vận hành' }).click();
  await expect(page.getByText(/^Buổi này đã có báo đang mở: /)).toBeVisible();
});

test('Buổi Hoàn thành: gửi ticket sửa điểm danh; thiếu Lý do thì chưa gửi được', async ({
  page,
}) => {
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.goto(`/gv/buoi/${seed.chot}`);
  await page
    .getByRole('button', {
      name: isPhone(page) ? 'Gửi ticket sửa điểm danh' : 'Gửi ticket sửa nhận xét',
    })
    .click();
  const dialog = page.getByRole('dialog', { name: 'Gửi ticket sửa nhận xét hoặc điểm danh' });
  await dialog.getByRole('radio', { name: 'Sửa điểm danh' }).click();
  await dialog.getByRole('combobox', { name: 'Chọn em' }).click();
  await page.getByRole('option', { name: seed.names[1] }).click();
  await dialog.getByLabel('Nội dung cần sửa').fill('Dữ liệu giả: xin sửa thành Đi muộn');
  const send = dialog.getByRole('button', { name: 'Gửi ticket' });
  await expect(send).toBeDisabled();
  await dialog.getByRole('combobox', { name: 'Lý do' }).click();
  await page.getByRole('option', { name: 'Khác' }).click();
  await expectAccessible(page);
  await send.click();
  await expect(page.getByText(/^Đã gửi ticket /)).toBeVisible();
});
