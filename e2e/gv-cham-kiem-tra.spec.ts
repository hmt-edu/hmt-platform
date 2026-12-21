// GV-07K: màn Chấm kiểm tra (cổng Giáo viên). Dữ liệu giả dựng bằng SQL trực tiếp rồi dọn sau bài: một buổi Kiểm tra Đã chốt, cấu hình 3 nhóm 3 + 4 + 3 = 10,
// ba em giả (có mặt, đi muộn, vắng có phép). Luật R-V2-20: tổng tự cộng, ô trống ≠ 0; R-GV-04: em vắng không nhập điểm.
import { expect, test, type Locator } from '@playwright/test';
import pg from 'pg';
import { PASSWORD, expectAccessible, isPhone, loginStaffUntil } from './helpers';
import { donBuoiCuCuaBai, emailNguoiDayBai, nguoiDayBai } from './nguoi-day-bai';

const DB_URL = process.env.DB_URL ?? '';
test.skip(!PASSWORD || !DB_URL, 'Cần SEED_PASSWORD và DB_URL (dựng buổi học giả).');
test.describe.configure({ mode: 'serial' });

const MARK = 'E2EGV07K';
const tag = (project: string) => (project === 'dien-thoai' ? 'DT' : 'MT');
let sessionId = '';

async function withDb<T>(run: (db: pg.Client) => Promise<T>): Promise<T> {
  const db = new pg.Client({ connectionString: DB_URL });
  await db.connect();
  try {
    return await run(db);
  } finally {
    await db.end();
  }
}

async function clear(db: pg.Client, project: string) {
  const code = `${MARK}-${tag(project)}`;
  await db.query('begin');
  await db.query("set local session_replication_role = 'replica'");
  const sessions = `(select id from app.class_session where class_id in (select id from app.class where code = $1))`;
  for (const table of [
    'exam_score',
    'session_student_review',
    'session_exam',
    'session_attendance',
  ]) {
    await db.query(`delete from app.${table} where session_id in ${sessions}`, [code]);
  }
  await db.query(
    'delete from app.class_session where class_id in (select id from app.class where code = $1)',
    [code],
  );
  await db.query('delete from app.class where code = $1', [code]);
  await db.query('delete from app.student where code like $1', [`${code}-%`]);
  await db.query('delete from app.parent where code = $1', [`${code}-P`]);
  await db.query('commit');
}

/** Bỏ trống hoặc trả lại điểm danh của Chi: bước Điểm danh còn thiếu thì chặn các bước sau. */
async function datDiemDanhChi(status: string | null) {
  await withDb(async (db) => {
    await db.query('begin');
    await db.query("set local session_replication_role = 'replica'");
    await db.query(
      `update app.session_attendance set teacher_status_code = $2
        where session_id = $1 and student_id in (select id from app.student where full_name = 'Em giả E2E Chi')`,
      [sessionId, status],
    );
    await db.query('commit');
  });
}

// eslint-disable-next-line no-empty-pattern
test.beforeAll(async ({}, testInfo) => {
  // Người dạy riêng của bài (R-LOP-08): huỷ buổi còn sống dư từ lần chạy trước trước khi dựng.
  await donBuoiCuCuaBai();
  const project = testInfo.project.name;
  const code = `${MARK}-${tag(project)}`;
  sessionId = await withDb(async (db) => {
    await clear(db, project);
    await db.query('begin');
    await db.query("set local session_replication_role = 'replica'");
    const branch = (await db.query<{ id: string }>("select id from app.branch where code = 'CS5'"))
      .rows[0]!.id;
    const teacher = (
      await db.query<{ id: string }>('select id from app.user_account where login_name = $1', [
        emailNguoiDayBai('gv'),
      ])
    ).rows[0]!.id;
    const cls = (
      await db.query<{ id: string }>(
        `insert into app.class (code, branch_id, year_code, subject_code, grade_code, class_type_code, level_code, start_date, total_sessions)
         values ($1, $2, '2627', 'TOAN', 'K08', 'CB', 'A', (now() at time zone 'Asia/Ho_Chi_Minh')::date, 3) returning id`,
        [code, branch],
      )
    ).rows[0]!.id;
    const session = (
      await db.query<{ id: string }>(
        `insert into app.class_session (class_id, branch_id, session_no, session_date, start_time, end_time, teacher_id, status_code, type_code, review_form)
         values ($1, $2, 1, (now() at time zone 'Asia/Ho_Chi_Minh')::date, '23:00', '23:59', $3, 'DA_CHOT', 'KIEM_TRA', 'DIEM') returning id`,
        [cls, branch, teacher],
      )
    ).rows[0]!.id;
    await db.query(
      `insert into app.session_exam (session_id, branch_id, scope_text, max_score, entry_mode, max_memory, max_understand, max_apply)
       values ($1, $2, 'Phương trình bậc nhất một ẩn', 10, 'NHOM', 3, 4, 3)`,
      [session, branch],
    );
    const parent = (
      await db.query<{ id: string }>(
        "insert into app.parent (code, full_name, phone, branch_id) values ($1, 'Phụ huynh giả E2E', '0900000002', $2) returning id",
        [`${code}-P`, branch],
      )
    ).rows[0]!.id;
    const plan: [string, string, string][] = [
      ['A', 'Em giả E2E An', 'CO_MAT'],
      ['B', 'Em giả E2E Bình', 'DI_MUON'],
      ['C', 'Em giả E2E Chi', 'VANG_CO_PHEP'],
    ];
    for (const [key, name, status] of plan) {
      const student = (
        await db.query<{ id: string }>(
          'insert into app.student (code, parent_id, full_name, birth_year, branch_id) values ($1, $2, $3, 2012, $4) returning id',
          [`${code}-${key}`, parent, name, branch],
        )
      ).rows[0]!.id;
      await db.query(
        `insert into app.session_attendance (session_id, class_id, branch_id, student_id, teacher_status_code) values ($1, $2, $3, $4, $5)`,
        [session, cls, branch, student, status],
      );
    }
    await db.query('commit');
    return session;
  });
});

// eslint-disable-next-line no-empty-pattern
test.afterAll(async ({}, testInfo) => {
  await withDb((db) => clear(db, testInfo.project.name));
});

test('GV-07K: nhập điểm tổng (buổi cũ đặt 3 nhóm cũng vậy, mig 905), chặn vượt tối đa, tự lưu; em vắng không nhập; Kiểm tra bù bỏ điểm', async ({
  page,
}) => {
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  // Màn nhận xét 9 tiêu chí chuyển sang màn chấm kiểm tra khi là buổi Kiểm tra.
  await page.goto(`/gv/buoi/${sessionId}/cham-nhan-xet`);
  await expect(page).toHaveURL(new RegExp(`/gv/buoi/${sessionId}/cham-kiem-tra$`));
  await expect(page.getByRole('heading', { level: 1, name: /Chấm kiểm tra/ })).toBeVisible();
  await expect(page.getByText('Phương trình bậc nhất một ẩn')).toBeVisible();
  await expect(page.getByText('Đã chấm 0 / 2', { exact: true })).toBeVisible();
  await expect(page.getByRole('button', { name: 'Đánh dấu đã xong' })).toHaveAttribute(
    'aria-disabled',
    'true',
  );
  await expectAccessible(page);

  // Tự lưu (Chat 09/12 00:45): không còn nút Lưu.
  await expect(page.getByRole('button', { name: 'Lưu', exact: true })).toHaveCount(0);
  await expect(page.getByLabel('Nhớ của Em giả E2E An')).toHaveCount(0);
  await page.getByLabel('Điểm của Em giả E2E An').fill('9,5');
  // Vượt điểm tối đa: chặn, nêu lý do, không lưu.
  await page.getByLabel('Điểm của Em giả E2E Bình').fill('10,5');
  await expect(page.getByText('Điểm phải từ 0 đến 10. Ô này chưa được lưu.')).toBeVisible();
  await expect(page.getByText('Còn 1 ô chưa lưu')).toBeVisible();
  await page.getByLabel('Điểm của Em giả E2E Bình').fill('9');
  await page.getByLabel('Nhận xét của Em giả E2E Bình').fill('Làm bài tốt');
  // Chờ đúng lần tự lưu sau khi rời ô (lần lưu trước đó cũng có thể đã hiện «Đã lưu»).
  const saved = page.waitForResponse(
    (r) =>
      r.url().includes('/rpc/save_exam_grading') &&
      r.ok() &&
      (r.request().postData() ?? '').includes('Làm bài tốt'),
  );
  await page.getByLabel('Nhận xét của Em giả E2E Bình').blur();
  await saved;

  await page.reload();
  await expect(page.getByLabel('Điểm của Em giả E2E An')).toHaveValue('9,5');
  await expect(page.getByText('Đã chấm 2 / 2', { exact: true })).toBeVisible();
  // Chat 03:24 15/12: buổi Kiểm tra xuất phiếu điểm, báo cáo lớp từ menu ⌄ cạnh «Đánh dấu đã xong» ở chân (đầu trang không còn nút xuất).
  await expect(page.getByRole('button', { name: 'Xuất cả lớp' })).toHaveCount(0);
  await page.getByRole('button', { name: 'Thêm thao tác' }).click();
  await expect(page.getByRole('menuitem', { name: 'Xuất báo cáo lớp' })).toBeVisible();
  await page.getByRole('menuitem', { name: 'Xuất phiếu điểm cả lớp' }).click();
  await expect(page.getByRole('dialog', { name: 'Xuất nhận xét cả lớp' })).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(page.getByRole('dialog', { name: 'Xuất nhận xét cả lớp' })).toHaveCount(0);
  // Em vắng: không có ô điểm.
  await expect(page.getByText(/^Em vắng buổi kiểm tra \(theo điểm danh\)/)).toBeVisible();
  await expect(page.getByLabel('Điểm của Em giả E2E Chi')).toHaveCount(0);

  // Đổi em đang có điểm sang Kiểm tra bù: hỏi lại, đồng ý thì điểm bị xoá và em không còn tính vào mẫu số.
  const status = page.getByRole('group', { name: 'Tình trạng bài kiểm tra của Em giả E2E Bình' });
  await status.getByRole('button', { name: 'Kiểm tra bù' }).click();
  const ask = page.getByRole('alertdialog', { name: 'Đổi sang «Kiểm tra bù»?' });
  await expect(ask).toContainText('đang có điểm 9');
  await ask.getByRole('button', { name: 'Giữ nguyên' }).click();
  await expect(page.getByLabel('Điểm của Em giả E2E Bình')).toHaveValue('9');
  const doi = page.waitForResponse(
    (r) =>
      r.url().includes('/rpc/save_exam_grading') &&
      r.ok() &&
      (r.request().postData() ?? '').includes('KIEM_TRA_BU'),
  );
  await status.getByRole('button', { name: 'Kiểm tra bù' }).click();
  await ask.getByRole('button', { name: 'Đổi và xoá điểm' }).click();
  await doi;
  await page.reload();
  await expect(page.getByText('Đã chấm 1 / 1', { exact: true })).toBeVisible();
  await expect(page.getByLabel('Điểm của Em giả E2E Bình')).toHaveCount(0);
  await expect(page.getByLabel('Nhận xét của Em giả E2E Bình')).toHaveValue('Làm bài tốt');
});

test('Nội dung buổi của buổi Kiểm tra: không đòi nội dung; «Tiếp theo: Chấm điểm» chỉ chuyển bước, không chốt buổi (Q-59)', async ({
  page,
}) => {
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.goto(`/gv/buoi/${sessionId}/noi-dung`);
  const chot: string[] = [];
  page.on('request', (request) => {
    if (request.url().includes('/rpc/save_attendance_teacher')) chot.push(request.url());
  });
  await page.getByRole('button', { name: 'Tiếp theo: Chấm điểm' }).click();
  await expect(page).toHaveURL(new RegExp(`/gv/buoi/${sessionId}/cham-kiem-tra$`));
  await expect(page.getByLabel('Điểm của Em giả E2E An')).toBeEnabled();
  expect(chot).toEqual([]);
});

test('S03: buổi Kiểm tra đã điểm danh đủ thì nút kế tiếp ở trang Buổi dạy là «Tiếp theo: Chấm điểm» (Ra soát 09:20 21/12)', async ({
  page,
}) => {
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.goto(`/gv/buoi/${sessionId}`);
  await expect(page.getByRole('link', { name: 'Tiếp theo: Chấm điểm' })).toHaveAttribute(
    'href',
    `/gv/buoi/${sessionId}/cham-kiem-tra`,
  );
  await expect(page.getByRole('link', { name: 'Tiếp theo: Ghi nội dung buổi' })).toHaveCount(0);
});

test('S05: buổi Kiểm tra điểm danh đủ thì nút cuối bước Điểm danh là «Tiếp theo: Chấm điểm» (Chat 10:13 21/12)', async ({
  page,
}) => {
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.goto(`/gv/buoi/${sessionId}/diem-danh`);
  const next = page.getByRole('link', { name: 'Tiếp theo: Chấm điểm' });
  await expect(next).toHaveAttribute('href', `/gv/buoi/${sessionId}/cham-kiem-tra`);
  await expect(page.getByRole('link', { name: 'Tiếp theo: Ghi nội dung buổi' })).toHaveCount(0);
  // 10.16: em đã có điểm ghi «Đã chấm điểm ở bước 3», không ghi «nhận xét» (Ra soát 11:49 21/12).
  await expect(page.getByText(/^Đã chấm điểm ở bước 3\./).first()).toBeVisible();
  await expect(page.getByText(/Đã chấm nhận xét ở bước 3/)).toHaveCount(0);
  await next.click();
  await expect(page).toHaveURL(new RegExp(`/gv/buoi/${sessionId}/cham-kiem-tra$`));
});

test('S03: buổi Kiểm tra, đang ở Chấm BTVN cũ mà bước trước còn thiếu thì bấm lùi «Chấm điểm» vẫn bị chặn (không đi vòng; Chat 20:21 17/12)', async ({
  page,
}) => {
  await datDiemDanhChi(null);
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.goto(`/gv/buoi/${sessionId}/cham-btvn`);
  const steps = page.getByRole('list', { name: 'Các bước của buổi' });
  // Còn một em chưa điểm danh: «Chấm điểm» không phải liên kết mà là nút, bấm ra hộp báo; không rời màn Chấm BTVN cũ.
  await expect(steps.getByRole('link', { name: 'Chấm điểm' })).toHaveCount(0);
  await steps.getByRole('button', { name: 'Chấm điểm' }).click();
  await expect(page.getByRole('dialog', { name: 'Chưa mở được bước Chấm điểm' })).toBeVisible();
  await expect(page).toHaveURL(new RegExp(`/gv/buoi/${sessionId}/cham-btvn$`));
});

test('Luồng buổi dạy: bước trước thiếu thì không nhảy tới được; hộp báo có «Mở bước …», «Sang Chấm BTVN cũ» luôn đi được (anh Trường 00:17 16/12)', async ({
  page,
}) => {
  await datDiemDanhChi(null);
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  // Còn một em chưa điểm danh: bước Chấm điểm (3) và Gửi phụ huynh (6) bị chặn, Chấm BTVN cũ (5) vẫn là liên kết.
  await page.goto(`/gv/buoi/${sessionId}`);
  const steps = page.getByRole('list', { name: 'Các bước của buổi' });
  await expect(steps.getByRole('link', { name: 'Chấm BTVN cũ' })).toBeVisible();
  await expect(steps.getByRole('link', { name: 'Chấm điểm' })).toHaveCount(0);
  await steps.getByRole('button', { name: 'Chấm điểm' }).click();
  const dialog = page.getByRole('dialog', { name: 'Chưa mở được bước Chấm điểm' });
  await expect(dialog).toContainText('1 em chưa điểm danh');
  // Buổi Kiểm tra không đòi nội dung (Q-231).
  await expect(dialog).not.toContainText('Nội dung buổi');
  // Ba nút (anh Trường 21:53 20/12): máy tính một hàng, nút cam ngoài cùng bên phải; điện thoại xếp dọc, rộng đều, nút cam trên cùng.
  const box = async (nut: Locator) => (await nut.boundingBox())!;
  const dong = await box(dialog.getByText('Đóng', { exact: true }));
  const btvn = await box(dialog.getByRole('link', { name: 'Sang Chấm BTVN cũ' }));
  const mo = await box(dialog.getByRole('link', { name: 'Mở bước Điểm danh' }));
  if (isPhone(page)) {
    expect(mo.y).toBeLessThan(btvn.y);
    expect(btvn.y).toBeLessThan(dong.y);
    expect(Math.abs(mo.width - btvn.width)).toBeLessThanOrEqual(1);
  } else {
    expect(Math.abs(mo.y - btvn.y)).toBeLessThanOrEqual(1);
    expect(dong.x).toBeLessThan(btvn.x);
    expect(btvn.x).toBeLessThan(mo.x);
  }
  await expect(dialog.getByRole('link', { name: 'Mở bước Điểm danh' })).toHaveAttribute(
    'href',
    `/gv/buoi/${sessionId}/diem-danh`,
  );
  await expect(page).toHaveURL(new RegExp(`/gv/buoi/${sessionId}$`));
  await dialog.getByRole('link', { name: 'Sang Chấm BTVN cũ' }).click();
  await expect(page).toHaveURL(new RegExp(`/gv/buoi/${sessionId}/cham-btvn$`));
  await datDiemDanhChi('VANG_CO_PHEP');
});

test('S03: buổi Kiểm tra sang bước Chấm BTVN cũ, thanh bước vẫn ghi «Chấm điểm»', async ({
  page,
}) => {
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.goto(`/gv/buoi/${sessionId}/cham-btvn`);
  const steps = page.getByRole('list', { name: 'Các bước của buổi' });
  // Bước phía trước còn thiếu thì là nút (hộp báo), không phải liên kết; chỉ cần tên bước đúng.
  await expect(steps.getByText('Chấm điểm')).toBeVisible();
  await expect(steps.getByText('Nhận xét HS')).toHaveCount(0);
});

test('S03: màn Buổi dạy vừa khung laptop, không cuộn cả trang', async ({ page }) => {
  test.skip(isPhone(page), 'điện thoại cuộn trang bình thường');
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  for (const size of [
    { width: 1440, height: 900 },
    { width: 1366, height: 768 },
    { width: 1280, height: 720 },
  ]) {
    await page.setViewportSize(size);
    await page.goto(`/gv/buoi/${sessionId}`);
    await expect(page.getByRole('list', { name: 'Các bước của buổi' })).toBeVisible();
    await expect(page.getByText('BTVN cần chấm')).toBeVisible();
    const extra = await page.evaluate<number>(
      'document.documentElement.scrollHeight - document.documentElement.clientHeight',
    );
    expect(extra, `${size.width}x${size.height}`).toBeLessThanOrEqual(0);
  }
});

test('S08: màn Chấm kiểm tra không cuộn cả trang ở 1440, 1800, 2150', async ({ page }) => {
  test.skip(isPhone(page), 'điện thoại cuộn trang bình thường');
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  for (const width of [1440, 1800, 2150]) {
    await page.setViewportSize({ width, height: 900 });
    await page.goto(`/gv/buoi/${sessionId}/cham-kiem-tra`);
    await expect(page.getByRole('list', { name: 'Học sinh' })).toBeVisible();
    const extra = await page.evaluate<number>(
      'document.documentElement.scrollHeight - document.documentElement.clientHeight',
    );
    expect(extra, String(width)).toBeLessThanOrEqual(0);
  }
});
