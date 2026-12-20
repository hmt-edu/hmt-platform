// GV-08 và GV-07: màn Chấm BTVN buổi trước và màn Chấm nhận xét (cổng Giáo viên). Dữ liệu giả dựng bằng SQL trực tiếp rồi dọn sau bài: lớp có hai buổi,
// buổi 1 có giao BTVN (bốn em giả), buổi 2 (hôm nay, Đã chốt) là buổi chấm. Luật R-GV-11: 5 trạng thái, điểm thang theo Cài đặt (mặc định 10, bước 0,5), vắng buổi giao bài = Không áp dụng,
// vắng buổi chấm = Nộp sau (suy từ điểm danh); Q-243: hai người cùng sửa thì từ chối lưu.
import { expect, test } from '@playwright/test';
import pg from 'pg';
import { PASSWORD, expectAccessible, loginStaffUntil, isPhone } from './helpers';
import { donBuoiCuCuaBai, emailNguoiDayBai, nguoiDayBai } from './nguoi-day-bai';

const DB_URL = process.env.DB_URL ?? '';
test.skip(!PASSWORD || !DB_URL, 'Cần SEED_PASSWORD và DB_URL (dựng buổi học giả).');
test.describe.configure({ mode: 'serial' });

const MARK = 'E2EGV08';
const tag = (project: string) => (project === 'dien-thoai' ? 'DT' : 'MT');
const classCode = (project: string) => `${MARK}-${tag(project)}`;
let gradingSession = '';
let assignedSession = '';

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
  ]) {
    await db.query(`delete from app.${table} where session_id in ${sessions}`, [code]);
  }
  await db.query(`delete from app.session_attendance where session_id in ${sessions}`, [code]);
  await db.query(`delete from app.session_content_line where session_id in ${sessions}`, [code]);
  await db.query(`delete from app.session_content where session_id in ${sessions}`, [code]);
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
  // Người dạy riêng của bài (R-LOP-08): huỷ buổi còn sống dư từ lần chạy trước trước khi dựng.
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
         values ($1, $2, '2627', 'TOAN', 'K08', 'CB', 'A', (now() at time zone 'Asia/Ho_Chi_Minh')::date - 7, 3) returning id`,
        [classCode(project), branch],
      )
    ).rows[0]!.id;
    const session = async (no: number, date: string) =>
      (
        await db.query<{ id: string }>(
          `insert into app.class_session (class_id, branch_id, session_no, session_date, start_time, end_time, teacher_id, status_code)
           values ($1, $2, $3, ${date}, '18:00', '19:30', $4, 'DA_CHOT') returning id`,
          [cls, branch, no, teacher],
        )
      ).rows[0]!.id;
    assignedSession = await session(1, "(now() at time zone 'Asia/Ho_Chi_Minh')::date - 7");
    gradingSession = await session(2, "(now() at time zone 'Asia/Ho_Chi_Minh')::date");
    await db.query(
      "insert into app.session_content (session_id, branch_id, homework_text) values ($1, $2, 'Bài 1 đến bài 5 trang 42')",
      [assignedSession, branch],
    );
    const parent = (
      await db.query<{ id: string }>(
        "insert into app.parent (code, full_name, phone, branch_id) values ($1, 'Phụ huynh giả E2E', '0900000001', $2) returning id",
        [`${MARK}-${tag(project)}-P`, branch],
      )
    ).rows[0]!.id;
    // A, C: có mặt cả hai buổi. B: vắng buổi giao bài, có mặt buổi chấm. D: có mặt buổi giao bài, vắng buổi chấm.
    const plan: [string, string, string, string][] = [
      ['A', 'Em giả E2E An', 'CO_MAT', 'CO_MAT'],
      ['B', 'Em giả E2E Bình', 'VANG_KHONG_PHEP', 'CO_MAT'],
      ['C', 'Em giả E2E Chi', 'CO_MAT', 'DI_MUON'],
      ['D', 'Em giả E2E Dũng', 'CO_MAT', 'VANG_CO_PHEP'],
    ];
    for (const [key, name, first, second] of plan) {
      const student = (
        await db.query<{ id: string }>(
          `insert into app.student (code, parent_id, full_name, birth_year, branch_id) values ($1, $2, $3, 2012, $4) returning id`,
          [`${MARK}-${tag(project)}-${key}`, parent, name, branch],
        )
      ).rows[0]!.id;
      for (const [sid, status] of [
        [assignedSession, first],
        [gradingSession, second],
      ] as const) {
        await db.query(
          `insert into app.session_attendance (session_id, class_id, branch_id, student_id, teacher_status_code)
           values ($1, $2, $3, $4, $5)`,
          [sid, cls, branch, student, status],
        );
      }
    }
    await db.query('commit');
  });
});

// eslint-disable-next-line no-empty-pattern
test.afterAll(async ({}, testInfo) => {
  await withDb((db) => clear(db, testInfo.project.name));
});

const row = (page: import('@playwright/test').Page, name: string) =>
  page.getByRole('listitem').filter({ has: page.getByText(name, { exact: true }) });

test('GV-08: chấm BTVN buổi trước; em vắng buổi giao bài đặt sẵn Không áp dụng; em vắng hôm nay trong danh sách cả lớp (mig 888)', async ({
  page,
}) => {
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.goto(`/gv/buoi/${gradingSession}/cham-btvn`);
  await expect(page.getByRole('heading', { level: 1, name: /Chấm BTVN buổi trước/ })).toBeVisible();
  await expect(page.getByText(/Bài 1 đến bài 5 trang 42/)).toBeVisible();
  await expectAccessible(page);
  // Artifact S09 (Chat 12:18 15/12): không dòng «Học sinh có mặt», «Có trạng thái», câu «Chấm trong hạn…», dòng «Bấm 1–5…», nút «Lưu nháp».
  await expect(
    page.getByText(/Học sinh có mặt ·|Có trạng thái|Chấm trong hạn|Bấm 1–5/),
  ).toHaveCount(0);
  await expect(page.getByRole('button', { name: 'Lưu nháp' })).toHaveCount(0);
  await expect(
    page.getByRole('region', { name: 'Danh sách chấm BTVN' }).getByRole('group', {
      name: /^Trạng thái BTVN của/,
    }),
  ).toHaveCount(4);
  // Chân trang: «Đã lưu tự động ✓»; cột điểm ghi thang lấy từ Cài đặt.
  await expect(page.getByText('Đã lưu tự động')).toBeVisible();
  if (!isPhone(page)) await expect(page.getByText(/^Điểm \(thang \d+\)$/)).toBeVisible();
  await expect(
    row(page, 'Em giả E2E Bình').getByText('Vắng buổi giao bài', { exact: true }),
  ).toBeVisible();
  await expect(
    row(page, 'Em giả E2E Bình').getByRole('button', { name: /Không áp dụng/ }),
  ).toHaveAttribute('aria-pressed', 'true');
  // Luồng buổi dạy (anh Trường 00:17 16/12): em vắng hôm nay vẫn trong danh sách, có nhãn, đặt sẵn Nộp sau; không còn mục riêng.
  await expect(
    row(page, 'Em giả E2E Dũng').getByText('Vắng hôm nay', { exact: true }),
  ).toBeVisible();
  await expect(
    row(page, 'Em giả E2E Dũng').getByRole('button', { name: /Nộp sau/ }),
  ).toHaveAttribute('aria-pressed', 'true');
  await expect(page.getByText(/Em vắng buổi này ·/)).toHaveCount(0);

  // Tự lưu (Chat 09/12 00:45): không còn nút «Lưu chấm BTVN».
  await expect(page.getByRole('button', { name: 'Lưu chấm BTVN' })).toHaveCount(0);
  // Đã chấm mà chưa chọn điểm: chưa lưu em này, nêu lý do.
  await row(page, 'Em giả E2E An')
    .getByRole('button', { name: /Đã chấm/ })
    .click();
  await expect(page.getByRole('alert').filter({ hasText: 'Chọn điểm.' })).toBeVisible();
  // R-GV-11 (14/12/2026, mig 875): điểm thang 10 bước 0,5, chọn trong danh sách.
  await row(page, 'Em giả E2E An')
    .getByRole('combobox', { name: /Điểm của/ })
    .selectOption('8');
  // Artifact S09: số điểm tô theo tình trạng (trước 20/12 luôn đen vì đọc nhầm biến `status` của trình duyệt).
  if (!isPhone(page))
    await expect(
      row(page, 'Em giả E2E An').getByRole('combobox', { name: /Điểm của/ }),
    ).toHaveClass(/text-success/);
  // Laptop: ô điểm không làm tràn trang ở các cỡ màn (Tester 04:55).
  // Artifact S09 (Ra soát 01:13 16/12): chân chỉ «Đã lưu tự động» · «Về Buổi dạy» · «Đánh dấu đã xong»; không «Quay lại», không dấu ‹.
  await expect(page.getByRole('button', { name: 'Về Buổi dạy', exact: true })).toBeVisible();
  await expect(page.getByRole('link', { name: /Quay lại/ })).toHaveCount(0);
  if (!isPhone(page)) {
    const original = page.viewportSize()!;
    for (const [width, height] of [
      [1440, 900],
      [1366, 768],
      [1280, 720],
    ] as const) {
      await page.setViewportSize({ width, height });
      // L16: ở 1366x768 bảng cuộn trong khung, trang không cuộn (thanh «Về buổi dạy» luôn thấy).
      if (width === 1366)
        expect(
          await page.evaluate<number>('document.documentElement.scrollHeight - window.innerHeight'),
        ).toBeLessThanOrEqual(0);
    }
    await page.setViewportSize(original);
  }
  // Sau #1480 «Đã lưu tự động ✓» hiện sẵn, giờ lưu chỉ ở chữ rê chuột và đã có từ lần lưu điểm của em An: không còn chờ được
  // đúng lần lưu của em Chi bằng chữ ấy. Chờ phản hồi của lần tự lưu sau cú bấm (đăng ký trước khi bấm).
  const savedChi = page.waitForResponse(
    (r) =>
      r.url().includes('/rpc/save_homework_grading') &&
      r.ok() &&
      (r.request().postData() ?? '').includes('KHONG_LAM'),
  );
  await row(page, 'Em giả E2E Chi')
    .getByRole('button', { name: /Không làm/ })
    .click();
  await savedChi;

  await page.reload();
  await expect(row(page, 'Em giả E2E An').getByRole('combobox', { name: /Điểm của/ })).toHaveValue(
    '8',
  );
  await expect(
    row(page, 'Em giả E2E Chi').getByRole('button', { name: /Không làm/ }),
  ).toHaveAttribute('aria-pressed', 'true');
  // Không làm không phải điểm 0: không hiện ô điểm.
  await expect(row(page, 'Em giả E2E Chi').getByRole('combobox', { name: /Điểm của/ })).toHaveCount(
    0,
  );
});

test('S03: màn Buổi dạy hiện tiến độ BTVN buổi trước; bước «Chấm BTVN cũ» mở màn chấm', async ({
  page,
}) => {
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.goto(`/gv/buoi/${gradingSession}`);
  // Mig 892: «đã chấm» chỉ đếm trạng thái chốt; em D vắng buổi chấm đặt sẵn Nộp sau (đủ trạng thái cho bước, nhưng chưa tính là đã chấm): 3/4.
  await expect(page.getByRole('region', { name: 'Tổng quan buổi học' })).toContainText(
    'đã chấm 3/4 em',
  );
  await page
    .getByRole('list', { name: 'Các bước của buổi' })
    .getByRole('link', { name: 'Chấm BTVN cũ' })
    .click();
  await expect(page.getByRole('heading', { level: 1, name: /Chấm BTVN buổi trước/ })).toBeVisible();
});

test('GV-08: em vắng hôm nay chấm ngay trong danh sách cả lớp, không lặp ở mục Bài Nộp sau (mig 888)', async ({
  page,
}) => {
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.goto(`/gv/buoi/${gradingSession}/cham-btvn`);
  await expect(page.getByRole('heading', { name: /Bài Nộp sau chờ cập nhật/ })).toHaveCount(0);
  const absent = row(page, 'Em giả E2E Dũng');
  await expect(absent.getByText('Vắng hôm nay', { exact: true })).toBeVisible();
  await absent.getByRole('button', { name: /Đã chấm/ }).click();
  await absent.getByRole('combobox', { name: /Điểm của/ }).selectOption('6');
  await expect(page.getByTitle(/^Đã lưu \d{2}:\d{2}$/)).toBeVisible();
  await page.reload();
  await expect(
    row(page, 'Em giả E2E Dũng').getByRole('combobox', { name: /Điểm của/ }),
  ).toHaveValue('6');
});

test('GV-08: người khác vừa sửa thì từ chối lưu, «Giữ của tôi» lưu lại bản của mình (Q-243)', async ({
  page,
}, testInfo) => {
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.goto(`/gv/buoi/${gradingSession}/cham-btvn`);
  await expect(row(page, 'Em giả E2E An')).toBeVisible();
  // Người khác (trợ giảng) lưu trước khi bạn bấm: tăng phiên bản dòng. Bạn bấm thì tự lưu và bị từ chối.
  await withDb((db) =>
    db.query(
      `update app.homework_result set score = 2, version = version + 1
        where session_id = $1 and student_id = (select id from app.student where code = $2)`,
      [assignedSession, `${MARK}-${tag(testInfo.project.name)}-A`],
    ),
  );
  await row(page, 'Em giả E2E An')
    .getByRole('combobox', { name: /Điểm của/ })
    .selectOption('10');
  // Câu lỗi hiện ở hộp xung đột và ở dòng trạng thái lưu.
  await expect(
    page.getByText('Ô này vừa được người khác sửa, tải lại để xem.').first(),
  ).toBeVisible();
  await page.getByRole('button', { name: 'Giữ của tôi' }).click();
  await expect(row(page, 'Em giả E2E An').getByRole('combobox', { name: /Điểm của/ })).toHaveValue(
    '10',
  );
  // «Giữ của tôi» tải phiên bản mới rồi tự lưu lại bản của mình.
  await expect(page.getByText(/Ô này vừa được người khác sửa/)).toHaveCount(0);
  await expect(page.getByTitle(/^Đã lưu \d{2}:\d{2}$/)).toBeVisible();
  await page.reload();
  await expect(row(page, 'Em giả E2E An').getByRole('combobox', { name: /Điểm của/ })).toHaveValue(
    '10',
  );
});

// Laptop chấm bằng bảng cả lớp (canvas S07), điện thoại chấm từng em: hai đường thao tác, cùng dữ liệu.
type Page = import('@playwright/test').Page;

const cellButton = (page: Page, criterion: string, name: string) =>
  page.getByRole('button', { name: new RegExp(`^.+, ${criterion} của ${name}$`) });

/** Chấm mức 3 cho mọi tiêu chí còn trống của một em (đang mở thẻ em đó ở điện thoại). */
async function rateAll(page: Page, name: string) {
  if (isPhone(page)) {
    const card = page.getByRole('region', { name: new RegExp(`Thẻ chấm ${name}`) });
    const groups = card.getByRole('group', { name: new RegExp(` của ${name}$`) });
    for (const group of await groups.all()) {
      if ((await group.locator('button[aria-pressed="true"]').count()) === 0) {
        await group.getByRole('button', { name: 'Mức 3' }).click();
      }
    }
    return;
  }
  const empty = page.getByRole('button', { name: new RegExp(`^(–, |Nhận xét ).* của ${name}$`) });
  while ((await empty.count()) > 0) {
    await empty.first().click();
    const groups = page.getByRole('dialog').getByRole('group');
    for (const group of await groups.all()) {
      if ((await group.locator('button[aria-pressed="true"]').count()) === 0) {
        await group.getByRole('button', { name: 'Mức 3' }).click();
      }
    }
    await page.keyboard.press('Escape');
  }
}

test('GV-07: màn Nhận xét: bắt buộc mức 1–5, tự lưu khi bấm và khi rời ô chữ; em vắng không chấm', async ({
  page,
}) => {
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.goto(`/gv/buoi/${gradingSession}/cham-nhan-xet`);
  await expect(page.getByRole('heading', { level: 1, name: /Nhận xét/ })).toBeVisible();
  // RS-1409 nhóm 1(c): vào thẳng bảng, không còn trang chặn và nút «Mở nhận xét của buổi».
  await expect(page.getByRole('button', { name: 'Mở nhận xét của buổi' })).toHaveCount(0);
  // Artifact S07 (Chat 12:18 15/12): không còn hàng thẻ tiến độ; cột «Học sinh» ghi số em có mặt.
  await expect(page.getByText('đã đủ 0/3 em')).toHaveCount(0);
  if (!isPhone(page)) await expect(page.getByText('(3 HS có mặt)')).toBeVisible();
  await expect(page.getByRole('button', { name: 'Lưu', exact: true })).toHaveCount(0);
  await expectAccessible(page);
  // RS-511 L11: thanh nút bám đáy khung ở cả màn rộng.
  if (!isPhone(page)) {
    // Artifact S07: chân không còn «Về buổi dạy», «Lưu nháp», «Làm lại»; neo bằng «Xem mô tả tiêu chí».
    await expect(page.getByRole('button', { name: /Về buổi dạy/ })).toHaveCount(0);
    await expect(page.getByRole('button', { name: 'Lưu nháp' })).toHaveCount(0);
    await expect(page.getByRole('button', { name: 'Làm lại' })).toHaveCount(0);
    const back = page.getByRole('button', { name: 'Xem mô tả tiêu chí' });
    for (const width of [1440, 1800, 2150]) {
      await page.setViewportSize({ width, height: 900 });
      const box = (await back.boundingBox())!;
      expect(900 - (box.y + box.height), `${width}: đáy`).toBeLessThanOrEqual(16);
    }
    // Ra soát 05:30 15/12: laptop hẹp (thanh trái 240px) chân được xuống dòng, không tràn ngang.
    await page.setViewportSize({ width: 1024, height: 900 });
    await expect(page.getByRole('button', { name: 'Xem mô tả tiêu chí' })).toBeVisible();
    const overflow = await page.evaluate<number>(
      'document.documentElement.scrollWidth - document.documentElement.clientWidth',
    );
    expect(overflow, '1024: tràn ngang').toBeLessThanOrEqual(0);
  }

  const group = () => page.getByRole('group', { name: 'Tập trung của Em giả E2E An' });
  const openCell = async () => {
    if (!isPhone(page))
      await cellButton(page, 'Tập trung', 'Em giả E2E An')
        .or(page.getByRole('button', { name: 'Nhận xét Thái độ của Em giả E2E An' }))
        .click();
  };
  const closeCell = async () => {
    if (!isPhone(page)) await page.keyboard.press('Escape');
  };
  await openCell();
  // Bỏ «Chưa đủ căn cứ» (anh Trường 08/12 23:44, mig 819).
  await expect(page.getByRole('button', { name: 'Chưa đủ căn cứ' })).toHaveCount(0);
  await group().getByRole('button', { name: 'Mức 4' }).click();
  await expect(page.getByText(/^Mức 4(: |$)/).first()).toBeVisible();
  await closeCell();
  await expect(page.getByText(/^Đã lưu \d{2}:\d{2}$/)).toBeVisible();

  const noteButton = page.getByRole('button', { name: /Lời nhắn cho Em giả E2E An$/ });
  if (!isPhone(page)) await noteButton.click();
  const note = page.getByLabel('Nhận xét thêm gửi phụ huynh');
  await note.fill('Tập trung tốt');
  await note.blur();
  await closeCell();
  await expect(page.getByText('Đang lưu…')).toHaveCount(0);
  if (isPhone(page)) {
    // BTVN buổi trước chấm ngay trên thẻ em (bài trước đã chấm An Đã chấm, điểm 5 cũ = 10 sau quy đổi mig 875); laptop chấm ở bước «Chấm BTVN cũ».
    const homework = page.getByRole('region', { name: 'Bài tập về nhà buổi trước' });
    await expect(homework.getByRole('combobox', { name: 'Điểm BTVN' })).toHaveValue('10');
  }

  await page.reload();
  await openCell();
  await expect(group().getByRole('button', { name: 'Mức 4' })).toHaveAttribute(
    'aria-pressed',
    'true',
  );
  await closeCell();
  if (!isPhone(page)) await noteButton.click();
  await expect(page.getByLabel('Nhận xét thêm gửi phụ huynh')).toHaveValue('Tập trung tốt');
  await closeCell();

  // Em vắng có phép (Dũng) không chấm (E-23-21 mục 6, #629).
  if (isPhone(page)) {
    await page.getByRole('button', { name: /^Em 1\/\d+ · Em giả E2E An/ }).click();
    await page.getByRole('button', { name: /Em giả E2E Dũng/ }).click();
    await expect(page.getByText('Em vắng có phép: không chấm.')).toBeVisible();
  } else {
    // Artifact S07: em vắng không có dòng trong bảng, tên ghi ở dòng «Vắng không chấm» dưới bảng.
    await expect(page.getByRole('row').filter({ hasText: 'Em giả E2E Dũng' })).toHaveCount(0);
    await expect(page.getByText(/Vắng không chấm: .*Em giả E2E Dũng/)).toBeVisible();
  }
});

test('GV-07: chấm đủ mọi tiêu chí của một em; mỗi lần bấm tự lưu', async ({ page }) => {
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.goto(`/gv/buoi/${gradingSession}/cham-nhan-xet`);
  if (isPhone(page)) {
    await page.getByRole('button', { name: /^Em 1\/\d+ ·/ }).click();
    await page.getByRole('button', { name: /Em giả E2E Bình/ }).click();
    await expect(page.getByRole('region', { name: /Thẻ chấm Em giả E2E Bình/ })).toBeVisible();
  } else {
    await expect(page.getByRole('table', { name: 'Bảng nhận xét cả lớp' })).toBeVisible();
  }
  await rateAll(page, 'Em giả E2E Bình');
  await expect(page.getByText(/^Đã lưu \d{2}:\d{2}$/)).toBeVisible();
  await expect(page.getByText('Đang lưu…')).toHaveCount(0);
});

test('GV-07X: chấm đủ thì xuất được phiếu nhận xét (PNG) từ menu ⌄ cạnh «Đánh dấu đã xong»', async ({
  page,
}) => {
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.goto(`/gv/buoi/${gradingSession}/cham-nhan-xet`);
  // Bài trước đã chấm đủ Bình; An còn ô trống thì chấm cho đủ (tự lưu).
  await rateAll(page, 'Em giả E2E An');
  await expect(page.getByText('Đang lưu…')).toHaveCount(0);
  // Artifact S07 (Chat 12:18 15/12): không còn nút «Xuất» từng dòng và ba nút đầu buổi; lối xuất ở menu ⌄ như S08.
  await expect(page.getByRole('button', { name: 'Xuất: Em giả E2E An' })).toHaveCount(0);
  await expect(page.getByRole('button', { name: 'Xuất cả lớp' })).toHaveCount(0);
  // Tắt chia sẻ tệp để điện thoại giả lập cũng tải về (như bài báo giá).
  await page.evaluate('navigator.canShare = undefined');
  await page.getByRole('button', { name: 'Thêm thao tác' }).click();
  await page.getByRole('menuitem', { name: 'Xuất nhận xét cả lớp' }).click();
  const dialog = page.getByRole('dialog', { name: 'Xuất nhận xét cả lớp' });
  await expect(dialog).toBeVisible();
  // Xuất cả lớp tải mỗi em một tệp liền nhau; trình duyệt chạy ẩn chỉ cho tệp đầu (tải nhiều tệp cần người dùng cho phép),
  // nên kiểm tệp đầu đúng dạng phiếu của một em trong lớp.
  const download = page.waitForEvent('download');
  await dialog.getByRole('button', { name: 'Xuất', exact: true }).click();
  expect((await download).suggestedFilename()).toMatch(/-Em-gia-E2E-[A-Za-z]+\.png$/);
  await expect(page.getByText(/Đã xuất (\d+ )?nhận xét/).first()).toBeVisible();
});

test('S03: màn Buổi dạy chỉ xem tổng quan và danh sách em, không có ô nhập', async ({ page }) => {
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.goto(`/gv/buoi/${gradingSession}`);
  await expect(page.getByRole('region', { name: 'Tổng quan buổi học' })).toBeVisible();
  await expect(
    page.getByRole('region', { name: /^Danh sách học sinh/ }).getByRole('listitem'),
  ).not.toHaveCount(0);
  await expect(page.getByRole('main').getByRole('textbox')).toHaveCount(0);
  await expect(page.getByRole('main').getByRole('radio')).toHaveCount(0);
  await expectAccessible(page);
});

test('GV-07: «Nhận xét chung cả lớp» nhập ở bước Nhận xét HS, tự lưu, mở lại còn nguyên; nội dung buổi không đổi (R-GV-21)', async ({
  page,
}) => {
  // Máy chủ đòi ít nhất một dòng nội dung mới lưu được (R-V2-35).
  await withDb(async (db) => {
    await db.query(
      `insert into app.session_content (session_id, branch_id)
       select id, branch_id from app.class_session where id = $1 on conflict (session_id) do nothing`,
      [gradingSession],
    );
    await db.query(
      `insert into app.session_content_line (session_id, branch_id, sort_order, line_text)
       select id, branch_id, 1, 'Dòng E2E' from app.class_session where id = $1
       on conflict (session_id, sort_order) do update set line_text = excluded.line_text, is_active = true`,
      [gradingSession],
    );
  });
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.goto(`/gv/buoi/${gradingSession}/cham-nhan-xet`);
  const comment = page.getByLabel('Nhận xét chung cả lớp');
  const saved = page.waitForResponse(
    (r) => r.url().includes('/rpc/save_session_content') && r.ok(),
  );
  await comment.fill('Cả lớp làm bài tốt');
  await comment.blur();
  await saved;
  await page.reload();
  await expect(comment).toHaveValue('Cả lớp làm bài tốt');
  await expectAccessible(page);
  await page.goto(`/gv/buoi/${gradingSession}/noi-dung`);
  await expect(page.getByLabel('Dòng nội dung 1')).toHaveValue('Dòng E2E');
});

test('GV-08 (L16): lớp 9 em ở 1366x768: trang không cuộn, vùng danh sách lấp tới thanh dưới và thấy ít nhất 6 em', async ({
  page,
}, testInfo) => {
  test.skip(isPhone(page), 'laptop');
  const project = testInfo.project.name;
  // Thêm 6 em có mặt cả hai buổi (dọn cùng lớp ở afterAll theo mã học sinh và buổi).
  await withDb(async (db) => {
    const cls = (
      await db.query<{ id: string; branch_id: string }>(
        'select id, branch_id from app.class where code = $1',
        [classCode(project)],
      )
    ).rows[0]!;
    const parent = (
      await db.query<{ id: string }>('select id from app.parent where code = $1', [
        `${MARK}-${tag(project)}-P`,
      ])
    ).rows[0]!.id;
    await db.query('begin');
    await db.query("set local session_replication_role = 'replica'");
    for (const n of [1, 2, 3, 4, 5, 6]) {
      const student = (
        await db.query<{ id: string }>(
          `insert into app.student (code, parent_id, full_name, birth_year, branch_id) values ($1, $2, $3, 2012, $4) returning id`,
          [`${MARK}-${tag(project)}-X${n}`, parent, `Em giả E2E Thêm ${n}`, cls.branch_id],
        )
      ).rows[0]!.id;
      for (const sid of [assignedSession, gradingSession]) {
        await db.query(
          `insert into app.session_attendance (session_id, class_id, branch_id, student_id, teacher_status_code)
           values ($1, $2, $3, $4, 'CO_MAT')`,
          [sid, cls.id, cls.branch_id, student],
        );
      }
    }
    await db.query('commit');
  });
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.setViewportSize({ width: 1366, height: 768 });
  await page.goto(`/gv/buoi/${gradingSession}/cham-btvn`);
  // Mig 888: danh sách là cả lớp (gồm em Dũng vắng hôm nay), nên 10 em.
  await expect(
    page.getByRole('region', { name: 'Danh sách chấm BTVN' }).getByRole('group', {
      name: /^Trạng thái BTVN của/,
    }),
  ).toHaveCount(10);
  const overflow = await page.evaluate<number>(
    'document.documentElement.scrollHeight - window.innerHeight',
  );
  expect(overflow, 'trang không cuộn').toBeLessThanOrEqual(0);
  const rows = page.getByRole('listitem').filter({ hasText: 'Em giả E2E' });
  let inView = 0;
  for (const r of await rows.all())
    if (await r.isVisible()) inView += (await isInViewport(r)) ? 1 : 0;
  expect(inView, 'số em thấy ngay không cuộn').toBeGreaterThanOrEqual(6);
});

async function isInViewport(locator: import('@playwright/test').Locator): Promise<boolean> {
  const box = await locator.boundingBox();
  const size = locator.page().viewportSize()!;
  return box !== null && box.y >= 0 && box.y + box.height <= size.height;
}
