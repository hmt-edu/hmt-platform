// GV-11 Chi tiết lớp (cổng giáo viên). Dữ liệu giả: lớp của giáo viên riêng của bài dựng bằng gv-diem-danh-seed.ts (buổi hôm nay); lớp giao cho người khác dựng ngay trong bài.
import { expect, test } from '@playwright/test';
import pg from 'pg';
import { DB_URL } from './bao-gia-seed';
import { DOMAIN, PASSWORD, expectAccessible, loginStaff } from './helpers';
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
    // Ba buổi seed (hôm nay 18:00, gồm cả buổi của giáo viên thứ hai) đặt về hôm qua để chắc chắn đã diễn ra, không phụ thuộc giờ chạy;
    // thêm đúng một buổi tuần sau cho mục «Sắp tới».
    await db.query(
      `update app.class_session set session_date = (now() at time zone 'Asia/Ho_Chi_Minh')::date - 1 where id in ($1, $2, $3)`,
      [seed.chot, seed.nhap, seed.khac],
    );
    await db.query(
      `insert into app.class_session (class_id, branch_id, session_no, session_date, start_time, end_time, teacher_id, status_code, type_code)
       select class_id, branch_id, 904, (now() at time zone 'Asia/Ho_Chi_Minh')::date + 7, start_time, end_time, teacher_id, 'DA_CHOT', type_code
         from app.class_session where id = $1`,
      [seed.chot],
    );
    // BTVN giao ở buổi 901 để thử tab BTVN. Dữ liệu giả.
    await db.query(
      `insert into app.session_content (session_id, branch_id, homework_text)
       select id, branch_id, 'Làm bài 1 đến 5 trang 10' from app.class_session where id = $1
       on conflict (session_id) do update set homework_text = excluded.homework_text`,
      [seed.chot],
    );
  } finally {
    await db.end();
  }
  otherClass = await seedOtherClass();
});

test('GV-11: mở lớp của mình thấy đủ các khối theo canvas với dữ liệu đúng của lớp', async ({
  page,
}) => {
  await loginStaff(page, nguoiDayBai('gv'));
  await expect(page).toHaveURL(/\/gv$/);
  await page.goto(`/gv/lop/${myClass}`);
  // Canvas GV11: thứ tự tab cố định (tab Yêu cầu còn tới nhóm Hỗ trợ).
  await expect(page.getByRole('tab')).toHaveText([
    'Tổng quan',
    /^Học sinh/,
    'Buổi học',
    'Nhận xét',
    'Bài tập về nhà',
    'Yêu cầu',
  ]);
  for (const name of ['Thông tin lớp', 'Buổi học', 'Điểm TB nhận xét cả lớp', 'Yêu cầu của lớp'])
    await expect(page.getByRole('heading', { level: 2, name })).toBeVisible();
  await expect(page.getByText(/T2 18:00–19:30/).first()).toBeVisible();
  // Thẻ «Yêu cầu» chỉ có khi phân hệ Chăm sóc bật, nên kiểm từng thẻ theo tên thay vì đếm.
  for (const name of [/Học sinh ·/, /Bài tập về nhà ·/, /Nhận xét ·/])
    await expect(
      page.getByRole('list', { name: 'Số liệu lớp' }).getByRole('button', { name }),
    ).toBeVisible();
  // Buổi học: buổi hôm qua nằm ở «Đã qua», buổi tuần sau ở «Sắp tới»; mỗi dòng mở màn buổi.
  await expect(page.getByRole('link', { name: /Buổi 901 ·/ })).toHaveAttribute(
    'href',
    `/gv/buoi/${seed.chot}`,
  );
  await expect(page.getByRole('link', { name: /Buổi 902 ·/ })).toBeVisible();
  await expect(page.getByRole('link', { name: /Buổi 904 ·/ })).toBeVisible();
  // A4, C1: tab «Buổi học» có mọi buổi của lớp; bấm một buổi mở ngăn bên phải xem nhận xét từng em.
  await page.getByRole('tab', { name: 'Buổi học', exact: true }).click();
  await expect(page).toHaveURL(/\?tab=buoi-hoc$/);
  await page.getByRole('button', { name: /^Xem nhận xét Buổi 901 ·/ }).click();
  const drawer = page.getByRole('dialog', { name: /^Nhận xét · Buổi 901 ·/ });
  await expect(drawer.getByRole('link', { name: 'Mở buổi' })).toHaveAttribute(
    'href',
    `/gv/buoi/${seed.chot}`,
  );
  await expect(drawer.getByRole('list', { name: 'Nhận xét từng em' })).toBeVisible();
  await expectAccessible(page);
  await page.keyboard.press('Escape');
  await expect(drawer).toBeHidden();
  // G3: mở buổi từ lớp thì đường dẫn vẫn giữ tên lớp.
  await page.getByRole('tab', { name: 'Tổng quan', exact: true }).click();
  await page.getByRole('link', { name: /Buổi 901 ·/ }).click();
  await expect(page).toHaveURL(new RegExp(`/gv/buoi/${seed.chot}$`));
  await expect(
    page.getByRole('navigation', { name: 'Đường dẫn' }).locator(`a[href="/gv/lop/${myClass}"]`),
  ).toHaveCount(1);
  await page.goto(`/gv/lop/${myClass}`);
  await expect(page.getByRole('link', { name: 'Xem tất cả trong Lịch dạy' })).toHaveAttribute(
    'href',
    `/gv/lich?lop=${myClass}`,
  );
  // G1: «Phòng» là phòng học của lịch cố định (lớp giả chưa xếp phòng), cơ sở là dòng riêng.
  const info = page.getByRole('heading', { level: 2, name: 'Thông tin lớp' }).locator('..');
  await expect(info.getByText('Chưa xếp phòng')).toBeVisible();
  await expect(info.getByText('Cơ sở', { exact: true })).toBeVisible();
  await expectAccessible(page);
  // Tab Học sinh: dữ liệu giả không xếp học sinh vào lớp (chỉ có dòng điểm danh), nên trống và báo rõ; tab nằm trên địa chỉ.
  await page.getByRole('tab', { name: /^Học sinh/ }).click();
  await expect(page).toHaveURL(/\?tab=hoc-sinh$/);
  await expect(page.getByRole('heading', { level: 2, name: /^Học sinh · / })).toBeVisible();
  await expect(page.getByText('Lớp chưa có học sinh')).toBeVisible();
  await expectAccessible(page);
  // Tab BTVN: cùng dữ liệu máy chủ, tab nằm trên địa chỉ; lớp giả chưa xếp học sinh nên danh sách trống.
  await page.getByRole('tab', { name: 'Bài tập về nhà', exact: true }).click();
  await expect(page).toHaveURL(/\?tab=btvn$/);
  await expect(
    page.getByRole('heading', { level: 2, name: 'Học sinh', exact: true }),
  ).toBeVisible();
  await expect(page.getByText('Lớp chưa có học sinh')).toBeVisible();
  await expectAccessible(page);
  // Tab Nhận xét: tab nằm trên địa chỉ; dữ liệu giả không xếp học sinh vào lớp nên danh sách trống.
  await page.getByRole('tab', { name: 'Nhận xét', exact: true }).click();
  await expect(page).toHaveURL(/\?tab=nhan-xet$/);
  await expect(
    page.getByRole('heading', { level: 2, name: 'Điểm TB nhận xét cả lớp' }),
  ).toBeVisible();
  await expect(page.getByText('Lớp chưa có học sinh')).toBeVisible();
  await expectAccessible(page);
  // Tab Yêu cầu: tab nằm trên địa chỉ; nút tạo điền sẵn lớp hoặc báo phân hệ chưa bật.
  await page.getByRole('tab', { name: 'Yêu cầu', exact: true }).click();
  await expect(page).toHaveURL(/\?tab=yeu-cau$/);
  await expect(page.getByRole('heading', { level: 2, name: 'Yêu cầu của lớp' })).toBeVisible();
  await expectAccessible(page);
});

test('G2: «Xem tất cả trong Lịch dạy» mở Lịch dạy lọc theo lớp: Danh sách, chip «Lớp: …» bỏ được, giữ khi đổi kiểu xem', async ({
  page,
}) => {
  await loginStaff(page, nguoiDayBai('gv'));
  await expect(page).toHaveURL(/\/gv$/);
  await page.goto(`/gv/lop/${myClass}`);
  // Máy chủ nhận p_class_id của lớp (lọc ở DB, vẫn chỉ buổi của mình).
  const filtered = page.waitForRequest(
    (r) =>
      r.url().includes('/rpc/teacher_my_sessions') &&
      (r.postDataJSON() as { p_class_id?: string } | null)?.p_class_id === myClass,
  );
  await page.getByRole('link', { name: 'Xem tất cả trong Lịch dạy' }).click();
  await filtered;
  await expect(page).toHaveURL(new RegExp(`/gv/lich\\?lop=${myClass}$`));
  const views = page.getByRole('group', { name: 'Kiểu xem' });
  await expect(views.getByRole('button', { name: 'Danh sách' })).toHaveAttribute(
    'aria-pressed',
    'true',
  );
  await expect(page.getByText(/^Lớp: /)).toBeVisible();
  // G3: «Lớp học › <tên lớp> › Lịch dạy», bấm tên lớp quay lại đúng lớp.
  const crumbs = page.getByRole('navigation', { name: 'Đường dẫn' });
  // Điện thoại chỉ hiện hai mẩu cuối nên mẩu «Lớp học» có trong trang nhưng ẩn: kiểm theo địa chỉ.
  await expect(crumbs.locator('a[href="/gv/lop"]')).toHaveCount(1);
  await expect(crumbs.locator(`a[href="/gv/lop/${myClass}"]`)).toBeVisible();
  await expectAccessible(page);
  // Đổi kiểu xem: vẫn lọc theo lớp.
  await views.getByRole('button').first().click();
  await expect(page).toHaveURL(new RegExp(`lop=${myClass}`));
  await expect(page.getByText(/^Lớp: /)).toBeVisible();
  // Bỏ chip: hết lọc, đường dẫn về «Lịch dạy».
  await page.getByRole('button', { name: 'Bỏ lọc lớp' }).click();
  await expect(page).toHaveURL(/\/gv\/lich$/);
  await expect(page.getByText(/^Lớp: /)).toHaveCount(0);
  await expect(crumbs.locator('a[href="/gv/lop"]')).toHaveCount(0);
});

test('GV-11: lớp của người khác: báo không có quyền, không lộ dữ liệu', async ({ page }) => {
  await loginStaff(page, nguoiDayBai('gv'));
  await expect(page).toHaveURL(/\/gv$/);
  await page.goto(`/gv/lop/${otherClass}`);
  // Khung 9189 GV11_quyen: trạng thái không có quyền riêng (GvForbidden), không còn dòng lỗi đỏ chung.
  await expect(page.getByText('Bạn không xem được mục này')).toBeVisible();
  await expect(page.getByRole('tab', { name: /^Học sinh/ })).toHaveCount(0);
});

test('GV-11: từ danh sách GV-10 bấm lớp tới chi tiết', async ({ page }) => {
  await loginStaff(page, nguoiDayBai('gv'));
  await expect(page).toHaveURL(/\/gv$/);
  await page.goto('/gv/lop');
  await page.locator(`a[href="/gv/lop/${myClass}"]`).first().click();
  await expect(page.getByRole('tab', { name: /^Học sinh/ })).toBeVisible();
});

// GV-13 Học sinh (hồ sơ rút gọn): mở từ địa chỉ, vì dữ liệu giả của bài này chỉ có dòng điểm danh (chưa xếp lớp) nên khối Học sinh của GV-11 trống.
async function studentIdByName(name: string): Promise<string> {
  const db = new pg.Client({ connectionString: DB_URL });
  await db.connect();
  try {
    const r = await db.query<{ id: string }>('select id from app.student where full_name = $1', [
      name,
    ]);
    return r.rows[0]?.id ?? '';
  } finally {
    await db.end();
  }
}

test('GV-13: hồ sơ học sinh: sáu tab, lọc thời gian; không lộ phụ huynh', async ({ page }) => {
  const studentId = await studentIdByName(seed.names[0]);
  expect(studentId).not.toBe('');
  await loginStaff(page, nguoiDayBai('gv'));
  await expect(page).toHaveURL(/\/gv$/);
  await page.goto(`/gv/lop/${myClass}/hoc-sinh/${studentId}`);
  await expect(page.getByRole('heading', { level: 1, name: seed.names[0] })).toBeVisible();
  await expect(
    page
      .getByRole('group', { name: 'Khoảng thời gian' })
      .getByRole('button', { name: /Toàn khoá/ }),
  ).toHaveAttribute('aria-pressed', 'true');
  await expect(page.getByRole('group', { name: 'Chuyên cần' })).toBeVisible();
  // Không có tên phụ huynh, số điện thoại (R-GV-13).
  await expect(page.getByText(/Phụ huynh E2E GV/)).toHaveCount(0);
  await expectAccessible(page);
  await page.getByRole('tab', { name: 'Chuyên cần' }).click();
  await expect(page.getByRole('heading', { level: 2, name: /^Bản đồ \d+ buổi$/ })).toBeVisible();
  await expectAccessible(page);
  await page.getByRole('tab', { name: 'Nhận xét' }).click();
  await expect(
    page
      .getByRole('group', { name: 'Khoảng thời gian' })
      .getByRole('button', { name: 'Chọn ngày' }),
  ).toBeVisible();
  await expectAccessible(page);
  await page.getByRole('tab', { name: 'BTVN' }).click();
  await expect(
    page.getByRole('heading', { level: 2, name: 'Chi tiết từng buổi', exact: true }),
  ).toBeVisible();
  await expect(page.getByText(/Buổi 901/).first()).toBeVisible();
  await expectAccessible(page);
  await page.getByRole('tab', { name: 'Bài kiểm tra' }).click();
  // Dữ liệu giả của bài này không có buổi kiểm tra.
  await expect(page.getByRole('heading', { level: 2, name: 'Chưa có bài kiểm tra' })).toBeVisible();
  await expectAccessible(page);
  await page.getByRole('tab', { name: 'Lời nhắn' }).click();
  await expect(
    page.getByRole('heading', { level: 2, name: 'Lịch sử lời nhắn cho phụ huynh' }),
  ).toBeVisible();
  await expectAccessible(page);
  // «Tạo yêu cầu về em này» sang biểu mẫu ticket giáo viên, điền sẵn lớp và em; tu=ho-so để form ghi «Điền sẵn từ Hồ sơ học sinh.» (GV2-06_tao_yeu_cau).
  await expect(page.getByRole('link', { name: 'Tạo yêu cầu về em này' })).toHaveAttribute(
    'href',
    `/gv/ho-tro/tao?class_id=${myClass}&student_id=${studentId}&tu=ho-so`,
  );
});

test('GV-13: em không thuộc lớp này: báo không có quyền, không lộ dữ liệu', async ({ page }) => {
  const studentId = await studentIdByName(seed.names[0]);
  await loginStaff(page, nguoiDayBai('gv'));
  await expect(page).toHaveURL(/\/gv$/);
  await page.goto(`/gv/lop/${otherClass}/hoc-sinh/${studentId}`);
  await expect(page.getByText('Bạn không xem được mục này')).toBeVisible();
  await expect(page.getByText(seed.names[0])).toHaveCount(0);
});
