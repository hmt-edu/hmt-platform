// GV2-02 Báo cáo lớp (R-GV-22): nút «Xuất báo cáo lớp» ở trang Buổi dạy. Dữ liệu giả dựng bằng SQL rồi dọn sau bài: một buổi hôm qua Đã chốt,
// em An có mặt (có lời nhắn), em Chi vắng. Xuất ảnh: tải về tệp PNG tên theo mã lớp, ngày; cờ buổi «Đã xuất báo cáo lớp» ghi giáo viên.
import { expect, test } from '@playwright/test';
import pg from 'pg';
import { PASSWORD, expectAccessible, loginStaffUntil } from './helpers';
import { donBuoiCuCuaBai, emailNguoiDayBai, nguoiDayBai } from './nguoi-day-bai';

const DB_URL = process.env.DB_URL ?? '';
test.skip(!PASSWORD || !DB_URL, 'Cần SEED_PASSWORD và DB_URL (dựng buổi học giả).');
test.describe.configure({ mode: 'serial' });

const MARK = 'E2EGV202';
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
  await db.query(
    `delete from app.session_student_review where attendance_id in (select id from app.session_attendance where session_id in ${sessions})`,
    [code],
  );
  for (const table of [
    'session_class_report_export',
    'session_class_report',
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
  const project = testInfo.project.name;
  const code = `${MARK}-${tag(project)}`;
  // Người dạy riêng của bài (R-LOP-08): huỷ buổi còn sống dư từ lần chạy trước trước khi dựng.
  await donBuoiCuCuaBai();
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
    await db.query(
      "insert into app.session_content (session_id, branch_id, homework_text, class_comment) values ($1, $2, 'Bài giả 1 đến 3', 'Nhận xét chung giả')",
      [session, branch],
    );
    const parent = (
      await db.query<{ id: string }>(
        "insert into app.parent (code, full_name, phone, branch_id) values ($1, 'Phụ huynh giả E2E', '0900000202', $2) returning id",
        [`${code}-P`, branch],
      )
    ).rows[0]!.id;
    for (const [key, name, status] of [
      ['A', 'Em giả E2E An', 'CO_MAT'],
      ['C', 'Em giả E2E Chi', 'VANG_CO_PHEP'],
    ] as const) {
      const student = (
        await db.query<{ id: string }>(
          'insert into app.student (code, parent_id, full_name, birth_year, branch_id) values ($1, $2, $3, 2012, $4) returning id',
          [`${code}-${key}`, parent, name, branch],
        )
      ).rows[0]!.id;
      const att = (
        await db.query<{ id: string }>(
          `insert into app.session_attendance (session_id, class_id, branch_id, student_id, teacher_status_code)
           values ($1, $2, $3, $4, $5) returning id`,
          [session, cls, branch, student, status],
        )
      ).rows[0]!.id;
      await db.query(
        'insert into app.session_student_review (attendance_id, session_id, branch_id, teacher_comment) values ($1, $2, $3, $4)',
        [att, session, branch, `Lời nhắn giả ${key}`],
      );
    }
    await db.query('commit');
  });
});

// eslint-disable-next-line no-empty-pattern
test.afterAll(async ({}, testInfo) => {
  await withDb((db) => clear(db, testInfo.project.name));
});

test('GV2-02: xuất báo cáo lớp dạng ảnh, ghi cờ buổi Đã xuất báo cáo lớp', async ({ page }) => {
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.goto(`/gv/buoi/${session}/cham-nhan-xet`);
  // Artifact S07 (Chat 12:18 15/12): lối xuất ở menu ⌄ cạnh «Đánh dấu đã xong», như S08.
  await page.getByRole('button', { name: 'Thêm thao tác' }).click();
  await page.getByRole('menuitem', { name: 'Xuất báo cáo lớp' }).click();
  const dialog = page.getByRole('dialog', { name: 'Xuất báo cáo lớp' });
  await expect(dialog).toBeVisible();
  await expect(dialog).toContainText('1/2 em có mặt');
  await expect(dialog).toContainText('phụ huynh trong nhóm Zalo lớp sẽ thấy nhận xét');
  await expectAccessible(page);
  const download = page.waitForEvent('download');
  await dialog.getByRole('button', { name: 'Xuất', exact: true }).click();
  expect((await download).suggestedFilename()).toMatch(
    /^bao-cao-lop_E2EGV202-(MT|DT)_\d{4}-\d{2}-\d{2}\.png$/,
  );
  // Thông báo (vùng đọc màn hình ghi «Thông báo …»); trang Buổi có thể có nhãn cùng chữ nên không khớp chữ trần.
  await expect(page.getByText('Thông báo Đã xuất báo cáo lớp')).toHaveCount(1);
  await expect(dialog).toBeHidden();
  const flag = await withDb(
    async (db) =>
      (
        await db.query<{ export_count: number; by: string }>(
          `select r.export_count, u.login_name as by from app.session_class_report r join app.user_account u on u.id = r.last_exported_by
            where r.session_id = $1`,
          [session],
        )
      ).rows[0],
  );
  expect(flag).toEqual({ export_count: 1, by: emailNguoiDayBai('gv') });
  // Mở lại: hộp ghi lần xuất cuối.
  // Artifact S07 (Chat 12:18 15/12): lối xuất ở menu ⌄ cạnh «Đánh dấu đã xong», như S08.
  await page.getByRole('button', { name: 'Thêm thao tác' }).click();
  await page.getByRole('menuitem', { name: 'Xuất báo cáo lớp' }).click();
  await expect(page.getByRole('dialog', { name: 'Xuất báo cáo lớp' })).toContainText(
    'Đã xuất lần cuối',
  );
});
