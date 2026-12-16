// Bước 6 buổi dạy «Gửi phụ huynh» (artifact PH00 anh Trường duyệt 15/12, Chat 15:25): thanh bước có bước 6, màn liệt kê phiếu từng em và báo cáo cả lớp,
// «Xem» mở hộp xem phiếu (Esc đóng), PNG/PDF tải tệp tên không dấu. Em vắng không có phiếu (R-GV-04). Máy tính 1366 và 1470 (Chat: cổng GV ưu tiên laptop).
// Dữ liệu giả dựng bằng SQL rồi dọn sau bài: một lớp, một buổi hôm nay Đã chốt, ba em (có mặt, đi muộn, vắng), có nội dung và BTVN.
import { expect, test } from '@playwright/test';
import pg from 'pg';
import { PASSWORD, expectAccessible, isPhone, loginStaffUntil } from './helpers';
import { donBuoiCuCuaBai, emailNguoiDayBai, nguoiDayBai } from './nguoi-day-bai';

const DB_URL = process.env.DB_URL ?? '';
test.skip(!PASSWORD || !DB_URL, 'Cần SEED_PASSWORD và DB_URL (dựng buổi học giả).');
test.describe.configure({ mode: 'serial' });

const MARK = 'E2EGPH';
const tag = (project: string) => (project === 'dien-thoai' ? 'DT' : 'MT');
// Mã lớp dài như mã thật (CS5-2627-TOAN-K06-CB-S-018) để bắt lỗi thẻ «Mã lớp» tràn, cắt thẻ Điểm danh (Ra soát 10:19 16/12).
const classCode = (project: string) => `${MARK}-${tag(project)}-2627-TOAN-K06-CB-S-018`;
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
  const code = classCode(project);
  await db.query('begin');
  await db.query("set local session_replication_role = 'replica'");
  const sessions = `(select id from app.class_session where class_id in (select id from app.class where code = $1))`;
  for (const table of [
    'homework_result',
    'session_review_score',
    'session_student_review',
    'session_review_criterion',
    'session_attendance',
    'session_content_line',
    'session_content',
    'session_class_report_export',
    'session_class_report',
  ]) {
    await db.query(`delete from app.${table} where session_id in ${sessions}`, [code]);
  }
  await db.query(
    'delete from app.class_session where class_id in (select id from app.class where code = $1)',
    [code],
  );
  await db.query('delete from app.class where code = $1', [code]);
  await db.query('delete from app.student where code like $1', [`${MARK}-${tag(project)}-%`]);
  await db.query('delete from app.parent where code = $1', [`${MARK}-${tag(project)}-P`]);
  await db.query('commit');
}

// eslint-disable-next-line no-empty-pattern
test.beforeAll(async ({}, testInfo) => {
  await donBuoiCuCuaBai();
  const project = testInfo.project.name;
  await withDb(async (db) => {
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
         values ($1, $2, '2627', 'TOAN', 'K08', 'CB', 'A', (now() at time zone 'Asia/Ho_Chi_Minh')::date, 2) returning id`,
        [classCode(project), branch],
      )
    ).rows[0]!.id;
    sessionId = (
      await db.query<{ id: string }>(
        `insert into app.class_session (class_id, branch_id, session_no, session_date, start_time, end_time, teacher_id, status_code)
         values ($1, $2, 1, (now() at time zone 'Asia/Ho_Chi_Minh')::date, '18:00', '19:30', $3, 'DA_CHOT') returning id`,
        [cls, branch, teacher],
      )
    ).rows[0]!.id;
    await db.query(
      // Mig 873 (R-V2-35): bước nội dung đủ khi đã chọn Giao kèm chữ BTVN.
      "insert into app.session_content (session_id, branch_id, homework_text, homework_mode) values ($1, $2, 'Bài giả E2E trang 10', 'GIAO')",
      [sessionId, branch],
    );
    await db.query(
      "insert into app.session_content_line (session_id, branch_id, line_text, sort_order) values ($1, $2, 'Nội dung giả E2E', 1)",
      [sessionId, branch],
    );
    const parent = (
      await db.query<{ id: string }>(
        "insert into app.parent (code, full_name, phone, branch_id) values ($1, 'Phụ huynh giả E2E', '0900000002', $2) returning id",
        [`${MARK}-${tag(project)}-P`, branch],
      )
    ).rows[0]!.id;
    const plan: [string, string, string][] = [
      ['A', 'Em giả E2E An', 'CO_MAT'],
      ['B', 'Em giả E2E Bình', 'DI_MUON'],
      ['C', 'Em giả E2E Chi', 'VANG_KHONG_PHEP'],
    ];
    for (const [key, name, status] of plan) {
      const student = (
        await db.query<{ id: string }>(
          `insert into app.student (code, parent_id, full_name, birth_year, branch_id) values ($1, $2, $3, 2012, $4) returning id`,
          [`${MARK}-${tag(project)}-${key}`, parent, name, branch],
        )
      ).rows[0]!.id;
      await db.query(
        `insert into app.session_attendance (session_id, class_id, branch_id, student_id, teacher_status_code)
         values ($1, $2, $3, $4, $5)`,
        [sessionId, cls, branch, student, status],
      );
    }
    await db.query('commit');
  });
});

// eslint-disable-next-line no-empty-pattern
test.afterAll(async ({}, testInfo) => {
  await withDb((db) => clear(db, testInfo.project.name));
});

const today = () => {
  const d = new Date(new Date().toLocaleString('en-US', { timeZone: 'Asia/Ho_Chi_Minh' }));
  const p = (n: number) => String(n).padStart(2, '0');
  return `${p(d.getDate())}-${p(d.getMonth() + 1)}-${d.getFullYear()}`;
};

test('GPH-0: chưa chấm nhận xét thì mọi nút xuất khoá, bấm không tải tệp; chấm đủ thì mở (anh Trường 00:34 16/12)', async ({
  page,
}) => {
  test.skip(isPhone(page), 'Cổng Giáo viên ưu tiên laptop (Chat 15:25: máy tính 1366/1470).');
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.goto(`/gv/buoi/${sessionId}/gui-phu-huynh`);
  await expect(page.getByText('Chưa đủ các bước nên chưa xuất phiếu')).toBeVisible();
  await expect(page.getByRole('link', { name: 'Mở bước Chấm nhận xét từng em' })).toHaveAttribute(
    'href',
    `/gv/buoi/${sessionId}/cham-nhan-xet`,
  );
  await expect(page.getByRole('link', { name: /^Mở bước/ })).toHaveCount(1);
  let downloads = 0;
  page.on('download', () => (downloads += 1));
  for (const name of ['Tải PNG Em giả E2E An', 'Tải PDF báo cáo cả lớp', 'Tải tất cả PNG (ZIP)']) {
    const button = page.getByRole('button', { name });
    await expect(button).toHaveAttribute('aria-disabled', 'true');
    await expect(button).toHaveAttribute('title', /Chấm nhận xét từng em/);
    await button.click({ force: true });
  }
  await page.waitForTimeout(500); // allow-number: chờ xem có tệp tải về không
  expect(downloads).toBe(0);

  // Chấm đủ mọi tiêu chí cho hai em có mặt: hết chặn.
  await withDb(async (db) => {
    await db.query('begin');
    await db.query("set local session_replication_role = 'replica'");
    await db.query(
      `insert into app.session_review_criterion (session_id, branch_id, criterion_id, group_code, name, sort_order)
       select s.id, s.branch_id, rc.id, rc.group_code, rc.name, rc.sort_order
         from app.class_session s join app.class c on c.id = s.class_id join lateral app.review_criteria_for_subject(c.subject_code) rc on true
        where s.id = $1 on conflict do nothing`,
      [sessionId],
    );
    await db.query(
      `insert into app.session_review_score (session_id, branch_id, session_criterion_id, attendance_id, state, score)
       select sa.session_id, sa.branch_id, rc.id, sa.id, 'DA_DANH_GIA', 3
         from app.session_attendance sa join app.session_review_criterion rc on rc.session_id = sa.session_id
        where sa.session_id = $1 and sa.teacher_status_code in ('CO_MAT', 'DI_MUON')
       on conflict do nothing`,
      [sessionId],
    );
    await db.query('commit');
  });
  await page.reload();
  await expect(page.getByText('Chưa đủ các bước nên chưa xuất phiếu')).toHaveCount(0);
  await expect(page.getByRole('button', { name: 'Tải PNG Em giả E2E An' })).not.toHaveAttribute(
    'aria-disabled',
    'true',
  );
});

test('GPH-1: thanh bước có bước 6 «Gửi phụ huynh»; màn liệt kê phiếu, em vắng không có phiếu', async ({
  page,
}) => {
  test.skip(isPhone(page), 'Cổng Giáo viên ưu tiên laptop (Chat 15:25: máy tính 1366/1470).');
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.goto(`/gv/buoi/${sessionId}/cham-btvn`);
  // GPH-0 đã chấm đủ nên các bước trước đủ: bước 6 là liên kết (luồng buổi dạy chặn khi bước trước thiếu).
  const step = page.getByRole('link', { name: /Gửi phụ huynh/ });
  await expect(step).toHaveAttribute('href', `/gv/buoi/${sessionId}/gui-phu-huynh`);
  await step.click();
  await expect(page).toHaveURL(new RegExp(`/gv/buoi/${sessionId}/gui-phu-huynh$`));
  await expect(page.getByRole('heading', { level: 1, name: /Gửi phụ huynh/ })).toBeVisible();
  await expect(page.getByRole('heading', { name: 'Báo cáo cả lớp' })).toBeVisible();
  await expect(page.getByRole('heading', { name: 'Phiếu từng em' })).toBeVisible();
  await expect(page.getByText('Đã xuất 0 / 2 phiếu · em vắng không có phiếu')).toBeVisible();
  const absent = page.getByRole('row').filter({ hasText: 'Em giả E2E Chi' });
  await expect(absent.getByText('Không có phiếu')).toBeVisible();
  await expect(absent.getByRole('button')).toHaveCount(0);
  // Anh đã bỏ phiếu hiện sẵn trên màn: phiếu chỉ ở hộp xem.
  await expect(page.getByRole('region', { name: /Phiếu nhận xét học tập/ })).toHaveCount(0);
  await expect(page.getByRole('link', { name: 'Về Chấm BTVN' })).toBeVisible();
  await expect(page.getByRole('link', { name: 'Xong, về Trang chủ' })).toHaveAttribute(
    'href',
    '/gv',
  );
  await expectAccessible(page);
});

test('GPH-2: «Xem» mở hộp xem phiếu, Esc đóng; PNG, PDF tải tệp tên không dấu (1366 và 1470)', async ({
  page,
}) => {
  test.skip(isPhone(page), 'Cổng Giáo viên ưu tiên laptop (Chat 15:25: máy tính 1366/1470).');
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  for (const [width, height] of [
    [1366, 768],
    [1470, 956],
  ] as const) {
    await page.setViewportSize({ width, height });
    await page.goto(`/gv/buoi/${sessionId}/gui-phu-huynh`);
    await page.getByRole('button', { name: 'Xem phiếu Em giả E2E An' }).click();
    const dialog = page.getByRole('dialog', { name: 'Phiếu nhận xét · Em giả E2E An' });
    await expect(dialog).toBeVisible();
    await expect(dialog.getByRole('region', { name: /Phiếu nhận xét học tập/ })).toBeVisible();
    await expect(dialog.getByText('Nội dung giả E2E')).toBeVisible();
    await expect(dialog.getByText('Bài giả E2E trang 10')).toBeVisible();
    // Hộp không tràn ngang cửa sổ.
    const box = await dialog.boundingBox();
    expect(box && box.x >= 0 && box.x + box.width <= width).toBe(true);
    await page.keyboard.press('Escape');
    await expect(dialog).toHaveCount(0);
  }

  // Phiếu dùng để xuất (khối ẩn cuối màn): hàng 4 thẻ không tràn, thẻ Điểm danh nằm trọn trong phiếu với mã lớp dài.
  const overflow = await page.evaluate<
    number[]
  >(`[...document.querySelectorAll('[data-phieu] .info-row')].map((row) => {
    const box = row.getBoundingClientRect();
    const last = row.lastElementChild.getBoundingClientRect();
    return Math.max(row.scrollWidth - row.clientWidth, last.right - box.right);
  })`);
  expect(overflow.length).toBeGreaterThan(0);
  for (const px of overflow) expect(px).toBeLessThanOrEqual(0);

  // Một em: PNG (ảnh 2x) và PDF; tên tệp không dấu theo ngày buổi.
  const png = page.waitForEvent('download');
  await page.getByRole('button', { name: 'Tải PNG Em giả E2E An' }).click();
  expect((await png).suggestedFilename()).toBe(`Nhan-xet-Em-gia-E2E-An-${today()}.png`);
  const pdf = page.waitForEvent('download');
  await page.getByRole('button', { name: 'Tải PDF Em giả E2E Bình' }).click();
  expect((await pdf).suggestedFilename()).toBe(`Nhan-xet-Em-gia-E2E-Binh-${today()}.pdf`);
  await expect(page.getByText('Đã xuất 2 / 2 phiếu · em vắng không có phiếu')).toBeVisible();

  // Báo cáo cả lớp: xem trong hộp, PDF tải tệp Bao-cao-lop-<mã lớp>-<ngày>.pdf.
  await page.getByRole('button', { name: 'Xem phiếu', exact: true }).click();
  const classDialog = page.getByRole('dialog', { name: 'Báo cáo cả lớp' });
  await expect(classDialog.getByRole('region', { name: /Báo cáo buổi học của lớp/ })).toBeVisible();
  await expect(classDialog.getByText('Có mặt 2/3')).toBeVisible();
  const classPdf = page.waitForEvent('download');
  await classDialog.getByRole('button', { name: /^Tải PDF/ }).click();
  expect((await classPdf).suggestedFilename()).toMatch(
    /^Bao-cao-lop-E2EGPH-MT-2627-TOAN-K06-CB-S-018-\d{2}-\d{2}-\d{4}\.pdf$/,
  );

  // Tải tất cả PNG: một tệp ZIP.
  await page.keyboard.press('Escape');
  const zip = page.waitForEvent('download');
  await page.getByRole('button', { name: 'Tải tất cả PNG (ZIP)' }).click();
  expect((await zip).suggestedFilename()).toMatch(
    /^Nhan-xet-E2EGPH-MT-2627-TOAN-K06-CB-S-018-\d{2}-\d{2}-\d{4}\.zip$/,
  );
});
