// GV-10 Lớp của tôi (cổng giáo viên). Dữ liệu giả: lớp của giáo viên riêng của bài do gv-diem-danh-seed.ts dựng; lớp của người khác dựng ngay trong bài (chỉ trợ giảng riêng của bài được phân công).
import { expect, test } from '@playwright/test';
import pg from 'pg';
import { DB_URL } from './bao-gia-seed';
import { DOMAIN, PASSWORD, expectAccessible, isPhone, loginStaff } from './helpers';
import { seedAttendance, type AttendanceSeed } from './gv-diem-danh-seed';
import { donBuoiCuCuaBai, nguoiDayBai } from './nguoi-day-bai';

test.skip(!PASSWORD, 'Cần SEED_PASSWORD.');
test.describe.configure({ mode: 'serial' });

let seed: AttendanceSeed;
let myClass = '';
let otherClass = '';

// Lớp chỉ giao cho trợ giảng riêng của bài (giáo viên riêng không được phân công): tạo bằng hàm nghiệp vụ, đăng nhập giả là Admin hai bước.
async function seedOtherClass(): Promise<string> {
  const db = new pg.Client({ connectionString: DB_URL });
  await db.connect();
  try {
    await db.query('begin');
    const id = async (key: string) =>
      (
        await db.query<{ id: string }>('select id from auth.users where email = $1', [
          `${key}@${DOMAIN}`,
        ])
      ).rows[0]?.id ?? '';
    const [ta, admin] = [await id(nguoiDayBai('tg')), await id('quantri.cs5')];
    await db.query(
      `select set_config('request.jwt.claims', (app.custom_access_token_hook(jsonb_build_object('user_id', $1::uuid,
         'claims', jsonb_build_object('sub', $1::uuid, 'role', 'authenticated', 'aal', 'aal2'))) -> 'claims')::text, true)`,
      [admin],
    );
    await db.query('set local role authenticated');
    const created = await db.query<{ cls: string }>(
      `select app.create_class(jsonb_build_object('branch_id', (select id from app.branch where code = 'CS5'), 'year_code', '2627',
         'subject_code', 'TOAN', 'grade_code', 'K08', 'class_type_code', 'CB', 'level_code', 'A', 'max_students', 0,
         'start_date', (date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh')::date) + interval '14 days')::date, 'total_sessions', 5,
         'slots', jsonb_build_array(jsonb_build_object('weekday', 2, 'start_time', '18:00', 'end_time', '19:30', 'repeat_weeks', 1,
           'first_date', (date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh')::date) + interval '15 days')::date, 'teacher_id', $1::uuid)))) ->> 'id' as cls`,
      [ta],
    );
    await db.query('reset role');
    await db.query('commit');
    return created.rows[0]?.cls ?? '';
  } catch (e) {
    await db.query('rollback').catch(() => undefined);
    throw e;
  } finally {
    await db.end();
  }
}

// eslint-disable-next-line no-empty-pattern
test.beforeAll(async ({}, testInfo) => {
  await donBuoiCuCuaBai();
  seed = await seedAttendance(testInfo.project.name);
  const db = new pg.Client({ connectionString: DB_URL });
  await db.connect();
  try {
    myClass =
      (
        await db.query<{ c: string }>('select class_id as c from app.class_session where id = $1', [
          seed.chot,
        ])
      ).rows[0]?.c ?? '';
  } finally {
    await db.end();
  }
  otherClass = await seedOtherClass();
});

// Hàng có hai liên kết tới lớp (tên lớp và nút «Vào lớp»): lấy liên kết đầu.
const link = (id: string) => `a[href="/gv/lop/${id}"] >> nth=0`;

test('GV-10: giáo viên thấy lớp của mình (sĩ số, buổi tiếp theo), không thấy lớp của người khác', async ({
  page,
}) => {
  await loginStaff(page, nguoiDayBai('gv'));
  await expect(page).toHaveURL(/\/gv$/);
  await page.goto('/gv/lop');
  await expect(page.getByRole('heading', { level: 1, name: 'Lớp của tôi' })).toBeVisible();
  const mine = page.locator(link(myClass));
  await expect(mine).toBeVisible();
  // Dòng (bảng) hoặc thẻ (điện thoại) của lớp: sĩ số, vai, trạng thái.
  const card = page
    .locator('tbody tr, ul[aria-label="Lớp học của tôi"] > li')
    .filter({ has: mine });
  await expect(card).toContainText(/\d+ em/);
  await expect(card).toContainText('Dạy chính');
  await expect(card).toContainText(/Đang học|Chưa khai giảng/);
  await expect(page.locator(link(otherClass))).toHaveCount(0);
  await expectAccessible(page);
  // Chat 05:40 15/12 (sau thang chữ #1393): mã lớp và tên cơ sở MỘT dòng, trang không tràn ngang ở laptop 1366 và 1470.
  if (isPhone(page)) return;
  const row = page.locator('tbody tr').filter({ has: mine });
  const code = row.getByText(/^CS5-/).first();
  for (const width of [1366, 1470]) {
    await page.setViewportSize({ width, height: 900 });
    const box = (await code.boundingBox())!;
    // Chữ phụ cao một dòng 20px; bẻ hai dòng thì 40px.
    expect(box.height, `${width}: mã lớp một dòng`).toBeLessThan(30);
    const overflow = await page.evaluate<number>(
      'document.documentElement.scrollWidth - document.documentElement.clientWidth',
    );
    expect(overflow, `${width}: không tràn ngang`).toBeLessThanOrEqual(0);
  }
});

test('GV2-05: tìm ở máy chủ không ra lớp lạ; máy tính có Dạng thẻ', async ({ page }) => {
  await loginStaff(page, nguoiDayBai('gv'));
  await expect(page).toHaveURL(/\/gv$/);
  await page.goto('/gv/lop');
  await expect(page.locator(link(myClass))).toBeVisible();
  await page.getByPlaceholder('Tìm mã lớp, tên lớp…').fill('khong-co-lop-nay');
  await expect(page.locator(link(myClass))).toHaveCount(0);
  await expect(page.getByText('Không có kết quả khớp bộ lọc')).toBeVisible();
  await page.getByRole('button', { name: 'Xoá bộ lọc' }).click();
  await expect(page.locator(link(myClass))).toBeVisible();
  const views = page.getByRole('group', { name: 'Kiểu xem' });
  if (isPhone(page)) {
    await expect(views.getByRole('button', { name: 'Dạng thẻ' })).toHaveCount(0);
    await expect(page.getByRole('button', { name: 'Cột', exact: true })).toHaveCount(0);
    return;
  }
  await views.getByRole('button', { name: 'Dạng thẻ' }).click();
  await expect(page.locator(link(myClass))).toBeVisible();
  // Artifact GV10c: dạng thẻ bỏ ba ô số, có chip lọc trạng thái.
  await expect(page.getByRole('group', { name: 'Lớp đang dạy' })).toHaveCount(0);
  await expect(page.getByRole('group', { name: 'Lọc theo trạng thái lớp' })).toBeVisible();
  await expectAccessible(page);
});

test('GV-10: trợ giảng thấy lớp được phân công cho mình', async ({ page }) => {
  await loginStaff(page, nguoiDayBai('tg'));
  await expect(page).toHaveURL(/\/gv$/);
  await page.goto('/gv/lop');
  await expect(page.locator(link(otherClass))).toBeVisible();
});

test('GV-10: bấm lớp dẫn tới trang lớp (GV-11)', async ({ page }) => {
  await loginStaff(page, nguoiDayBai('gv'));
  await expect(page).toHaveURL(/\/gv$/);
  await page.goto('/gv/lop');
  await page.locator(link(myClass)).click();
  await expect(page).toHaveURL(new RegExp(`/gv/lop/${myClass}$`));
});
