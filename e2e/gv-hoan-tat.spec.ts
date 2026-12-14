// GV-09: hộp «Hoàn tất buổi» ở GV-04. Dữ liệu giả dựng bằng SQL rồi dọn sau bài: một lớp, một buổi hôm qua Đã chốt, ba em, một em chưa điểm danh.
// Thiếu điểm danh 1 em → hộp liệt kê em đó, nút Hoàn tất khoá. Đủ việc → hiện dấu Đúng hạn / Trễ hạn (hai ca dùng phản hồi session_overview đã sửa,
// vì «đủ hết» cần cả chấm nhận xét; hạn là hạn thật của máy chủ). Màn không đổi tình trạng buổi (R-GV-08).
import { expect, test, type Page } from '@playwright/test';
import pg from 'pg';
import { PASSWORD, expectAccessible, loginStaffUntil } from './helpers';
import { donBuoiCuCuaBai, emailNguoiDayBai, nguoiDayBai } from './nguoi-day-bai';

const DB_URL = process.env.DB_URL ?? '';
test.skip(!PASSWORD || !DB_URL, 'Cần SEED_PASSWORD và DB_URL (dựng buổi học giả).');
test.describe.configure({ mode: 'serial' });

const MARK = 'E2EGV09';
const tag = (project: string) => (project === 'dien-thoai' ? 'DT' : 'MT');
let session = '';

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
    'session_review_criterion',
    'session_content_line',
    'session_content',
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

// eslint-disable-next-line no-empty-pattern
test.beforeAll(async ({}, testInfo) => {
  // Người dạy riêng của bài (R-LOP-08): huỷ buổi còn sống dư từ lần chạy trước trước khi dựng.
  await donBuoiCuCuaBai();
  const project = testInfo.project.name;
  const code = `${MARK}-${tag(project)}`;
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
         values ($1, $2, '2627', 'TOAN', 'K08', 'CB', 'A', (now() at time zone 'Asia/Ho_Chi_Minh')::date, 3) returning id`,
        [code, branch],
      )
    ).rows[0]!.id;
    session = (
      await db.query<{ id: string }>(
        `insert into app.class_session (class_id, branch_id, session_no, session_date, start_time, end_time, teacher_id, status_code)
         values ($1, $2, 1, (now() at time zone 'Asia/Ho_Chi_Minh')::date - 1, '18:00', '19:30', $3, 'DA_CHOT') returning id`,
        [cls, branch, teacher],
      )
    ).rows[0]!.id;
    const parent = (
      await db.query<{ id: string }>(
        "insert into app.parent (code, full_name, phone, branch_id) values ($1, 'Phụ huynh giả E2E', '0900000009', $2) returning id",
        [`${code}-P`, branch],
      )
    ).rows[0]!.id;
    const plan: [string, string, string | null][] = [
      ['A', 'Em giả E2E An', 'CO_MAT'],
      ['B', 'Em giả E2E Bình', 'CO_MAT'],
      ['C', 'Em giả E2E Chi', null],
    ];
    for (const [key, name, status] of plan) {
      const student = (
        await db.query<{ id: string }>(
          'insert into app.student (code, parent_id, full_name, birth_year, branch_id) values ($1, $2, $3, 2012, $4) returning id',
          [`${code}-${key}`, parent, name, branch],
        )
      ).rows[0]!.id;
      await db.query(
        `insert into app.session_attendance (session_id, class_id, branch_id, student_id, teacher_status_code)
         values ($1, $2, $3, $4, $5)`,
        [session, cls, branch, student, status],
      );
    }
    await db.query('commit');
  });
});

// eslint-disable-next-line no-empty-pattern
test.afterAll(async ({}, testInfo) => {
  await withDb((db) => clear(db, testInfo.project.name));
});

/** Sửa phản hồi session_overview: mọi bước đủ, đặt hạn hoàn tất (giờ ISO). */
async function overviewComplete(page: Page, deadline: string) {
  await page.route('**/rpc/session_overview', async (route) => {
    const response = await route.fetch();
    const body = (await response.json()) as Record<string, unknown>;
    await route.fulfill({
      response,
      json: {
        ...body,
        attendance_marked: body.attendance_total,
        has_content: true,
        content_lines: 1,
        homework_text: 'BTVN',
        grading_present: 2,
        grading_done: 2,
        grading_missing: [],
        prev_homework_state: 'DAU_LOP',
        homework_present: 0,
        homework_done: 0,
        homework_missing: [],
        pending_reason: null,
        deadline_at: deadline,
      },
    });
  });
}

test('GV-09: thiếu điểm danh 1 em: hộp liệt kê em đó, Hoàn tất khoá, Đi tới mở màn điểm danh', async ({
  page,
}) => {
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.goto(`/gv/buoi/${session}/cham-nhan-xet`);
  await page.getByRole('button', { name: 'Kiểm và hoàn tất' }).click();
  const dialog = page.getByRole('dialog', { name: 'Kiểm và hoàn tất buổi' });
  await expect(dialog).toBeVisible();
  await expectAccessible(page);
  const missing = dialog.getByRole('list', { name: 'Việc còn thiếu' });
  const attendance = missing.getByRole('listitem').filter({ hasText: '1 em chưa điểm danh' });
  await expect(attendance).toContainText('Em giả E2E Chi');
  await expect(attendance).not.toContainText('Em giả E2E An');
  // Hai em có mặt chưa chấm nhận xét: mục chấm liệt kê họ, không liệt kê em chưa điểm danh. Tham số
  // session_done_requires_review đang tắt (migration 110) nên mục này nằm ở «Không chặn hoàn tất», không ở việc còn thiếu.
  await expect(missing.getByText('2 em có mặt chưa chấm đủ')).toHaveCount(0);
  const optional = dialog.getByRole('list', { name: 'Không chặn hoàn tất' });
  const grading = optional.getByRole('listitem').filter({ hasText: '2 em có mặt chưa chấm đủ' });
  await expect(grading).toContainText('Em giả E2E An');
  await expect(grading).toContainText('Em giả E2E Bình');
  await expect(dialog.getByRole('button', { name: 'Hoàn tất buổi', exact: true })).toBeDisabled();
  await dialog.getByRole('link', { name: 'Đi tới' }).first().click();
  await expect(page).toHaveURL(new RegExp(`/gv/buoi/${session}/diem-danh$`));
  // Màn không đổi tình trạng buổi (R-GV-08).
  const status = await withDb(
    async (db) =>
      (
        await db.query<{ status_code: string }>(
          'select status_code from app.class_session where id = $1',
          [session],
        )
      ).rows[0]!.status_code,
  );
  expect(status).toBe('DA_CHOT');
});

test('GV-09: đủ việc trước hạn: hiện Đúng hạn', async ({ page }) => {
  await overviewComplete(page, new Date(Date.now() + 5 * 3_600_000).toISOString());
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.goto(`/gv/buoi/${session}/cham-nhan-xet`);
  await page.getByRole('button', { name: 'Kiểm và hoàn tất' }).click();
  const stamp = page.getByTestId('gv09-stamp');
  await expect(stamp).toHaveText('Đúng hạn');
  await expect(page.getByRole('link', { name: 'Hoàn tất buổi', exact: true })).toBeVisible();
});

test('GV-09: đủ việc sau hạn: hiện Trễ hạn (3 giờ 1 phút làm tròn thành 4 giờ)', async ({
  page,
}) => {
  await overviewComplete(page, new Date(Date.now() - (3 * 3_600_000 + 60_000)).toISOString());
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.goto(`/gv/buoi/${session}/cham-nhan-xet`);
  await page.getByRole('button', { name: 'Kiểm và hoàn tất' }).click();
  await expect(page.getByTestId('gv09-stamp')).toHaveText('Trễ hạn 4 giờ');
});

test('S03: Buổi dạy ghi quá hạn điểm danh, nút «Điểm danh» vào thẳng màn điểm danh; điểm danh tự lưu', async ({
  page,
}) => {
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.goto(`/gv/buoi/${session}`);
  const students = page.getByRole('region', { name: /^Danh sách học sinh/ });
  await expect(students.getByRole('listitem').filter({ hasText: 'Em giả E2E Chi' })).toContainText(
    'Chưa điểm danh',
  );
  // Buổi hôm qua: quá hạn điểm danh, nút vẫn bấm được.
  await expect(page.getByText('Quá hạn điểm danh', { exact: true })).toBeVisible();
  await expectAccessible(page);
  await page.getByRole('link', { name: 'Điểm danh', exact: true }).last().click();
  await expect(page).toHaveURL(new RegExp(`/gv/buoi/${session}/diem-danh$`));
  await expect(page.getByText('Đã điểm danh 2/3')).toBeVisible();
  const present = page
    .getByRole('radiogroup', { name: 'Trạng thái của Em giả E2E Chi' })
    .getByRole('radio', { name: 'Có mặt' });
  await present.click();
  await expect(page.getByText(/^Đã lưu \d{2}:\d{2}$/)).toBeVisible();
  await page.reload();
  await expect(present).toBeChecked();
});

test('GV2-01: tự lưu khi điểm danh là việc cuối còn thiếu không chốt buổi; bấm «Tiếp: Nhận xét» thì Hoàn thành, nội dung vừa sửa không mất', async ({
  page,
}) => {
  // Hai em vắng, em Chi chưa điểm danh, nội dung đã có: ghi Vắng cho Chi là đủ việc, buổi Done ngay.
  await withDb(async (db) => {
    await db.query('begin');
    await db.query("set local session_replication_role = 'replica'");
    await db.query(
      `update app.session_attendance a
          set teacher_status_code = case when s.full_name = 'Em giả E2E Chi' then null else 'VANG_CO_PHEP' end,
              ops_status_code = case when s.full_name = 'Em giả E2E Chi' then null else 'VANG_CO_PHEP' end,
              ops_source = case when s.full_name = 'Em giả E2E Chi' then null else 'GIAO_VIEN' end
         from app.student s where s.id = a.student_id and a.session_id = $1`,
      [session],
    );
    // Đã mở phần nhận xét (điều kiện Done); không em nào có mặt nên không còn ô phải chấm.
    await db.query(
      `insert into app.session_review_criterion (session_id, branch_id, criterion_id, group_code, name, sort_order)
       select s.id, s.branch_id, rc.id, rc.group_code, rc.name, rc.sort_order
         from app.class_session s join app.class c on c.id = s.class_id
         join lateral app.review_criteria_for_subject(c.subject_code) rc on true where s.id = $1
       on conflict do nothing`,
      [session],
    );
    await db.query(
      "insert into app.session_content (session_id, branch_id, homework_mode) select id, branch_id, 'KHONG_GIAO' from app.class_session where id = $1 on conflict (session_id) do update set homework_mode = 'KHONG_GIAO'",
      [session],
    );
    await db.query(
      `insert into app.session_content_line (session_id, branch_id, sort_order, line_text)
       select id, branch_id, 1, 'Nội dung đã lưu trước' from app.class_session where id = $1
       on conflict (session_id, sort_order) do update set line_text = excluded.line_text, is_active = true`,
      [session],
    );
    await db.query('commit');
  });
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.goto(`/gv/buoi/${session}/diem-danh`);
  await page
    .getByRole('radiogroup', { name: 'Trạng thái của Em giả E2E Chi' })
    .getByRole('radio', { name: 'Vắng có phép' })
    .click();
  // Mig 822 (Chat 09/12 02:48): tự lưu ghi điểm danh, nội dung nhưng KHÔNG chốt buổi.
  await expect(page.getByText(/^Đã lưu \d{2}:\d{2}$/)).toBeVisible();
  await page.goto(`/gv/buoi/${session}/noi-dung`);
  await page
    .getByRole('radiogroup', { name: 'BTVN của buổi' })
    .getByRole('radio', { name: 'Giao BTVN', exact: true })
    .check();
  const homework = page.getByLabel('Bài tập về nhà giao mới');
  await homework.fill('Bài tập viết sau điểm danh');
  await homework.blur();
  await expect(page.getByText(/^Đã lưu \d{2}:\d{2}$/)).toBeVisible();
  await page.goto(`/gv/buoi/${session}`);
  await expect(page.getByRole('heading', { name: 'Đã điểm danh 3/3' })).toBeVisible();
  await expect(page.getByText('Buổi đã Hoàn thành.', { exact: true })).toHaveCount(0);
  // Bấm «Tiếp theo: Nhận xét HS» thì chốt buổi: đủ việc nên Hoàn thành.
  await page.goto(`/gv/buoi/${session}/noi-dung`);
  await page.getByRole('button', { name: 'Tiếp theo: Nhận xét HS' }).click();
  await expect(page).toHaveURL(new RegExp(`/gv/buoi/${session}/cham-nhan-xet`));
  await page.goto(`/gv/buoi/${session}`);
  await expect(page.getByText('Buổi đã Hoàn thành.', { exact: true })).toBeVisible();
  await page.goto(`/gv/buoi/${session}/noi-dung`);
  await expect(page.getByLabel('Bài tập về nhà giao mới')).toHaveValue(
    'Bài tập viết sau điểm danh',
  );
});

test('E-30-30 + mig 822: tự lưu nội dung không chốt buổi; «Tiếp: Nhận xét» chốt Hoàn thành thì phần chấm khoá', async ({
  page,
}) => {
  // Buổi Đã chốt: hai em có mặt (hai cột điểm danh khớp), một em vắng, đã mở nhận xét, chưa có nội dung. Chỉ còn nội dung.
  await withDb(async (db) => {
    await db.query('begin');
    await db.query("set local session_replication_role = 'replica'");
    await db.query(
      `update app.class_session set status_code = 'DA_CHOT', completion_late = null, completion_late_hours = null where id = $1`,
      [session],
    );
    await db.query(
      `update app.session_attendance a
          set teacher_status_code = case when s.full_name = 'Em giả E2E Chi' then 'VANG_CO_PHEP' else 'CO_MAT' end,
              ops_status_code = case when s.full_name = 'Em giả E2E Chi' then 'VANG_CO_PHEP' else 'CO_MAT' end,
              ops_source = 'GIAO_VIEN'
         from app.student s where s.id = a.student_id and a.session_id = $1`,
      [session],
    );
    await db.query(
      `insert into app.session_review_criterion (session_id, branch_id, criterion_id, group_code, name, sort_order)
       select s.id, s.branch_id, rc.id, rc.group_code, rc.name, rc.sort_order
         from app.class_session s join app.class c on c.id = s.class_id
         join lateral app.review_criteria_for_subject(c.subject_code) rc on true where s.id = $1
       on conflict do nothing`,
      [session],
    );
    await db.query('delete from app.session_content_line where session_id = $1', [session]);
    await db.query('delete from app.session_content where session_id = $1', [session]);
    await db.query('commit');
  });
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.goto(`/gv/buoi/${session}/noi-dung`);
  const line = page.getByLabel('Dòng nội dung 1');
  await line.fill('Dữ liệu giả: ôn phân số');
  // Tự lưu khi rời ô.
  await line.blur();
  await expect(page.getByText(/^Đã lưu \d{2}:\d{2}$/)).toBeVisible();
  await page.goto(`/gv/buoi/${session}`);
  await expect(page.getByRole('heading', { name: 'Đã điểm danh 3/3' })).toBeVisible();
  await expect(page.getByText('Buổi đã Hoàn thành.', { exact: true })).toHaveCount(0);
  // Bấm «Tiếp theo: Nhận xét HS» thì chốt buổi; màn chấm khoá ngay. (R-V2-35 sửa 14/12: buổi thường phải chọn Giao / Không giao.)
  await page.goto(`/gv/buoi/${session}/noi-dung`);
  await page
    .getByRole('radiogroup', { name: 'BTVN của buổi' })
    .getByRole('radio', { name: 'Không giao BTVN', exact: true })
    .check();
  await page.getByRole('button', { name: 'Tiếp theo: Nhận xét HS' }).click();
  await expect(page).toHaveURL(new RegExp(`/gv/buoi/${session}/cham-nhan-xet`));
  await expect(page.getByText(/Buổi này đã Hoàn thành hoặc chưa chốt lịch/)).toBeVisible();
  await expect(page.getByRole('button', { name: 'Gửi ticket sửa nhận xét' })).toBeVisible();
});
