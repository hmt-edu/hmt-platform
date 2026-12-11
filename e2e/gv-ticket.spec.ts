// GV-14 Tạo ticket từ cổng giáo viên + ticket lớp tôi (R-CS-10, AS-05; sau cờ AFTERSALE tắt mặc định). Máy tính và iPhone. Dữ liệu giả: bật cờ ở CS5, dựng một lớp
// Đại số 9 CS5 đã duyệt (giáo viên riêng của bài, e2e/nguoi-day-rieng.ts) có hai học sinh giả đang học. Giáo viên tạo ticket nhóm Học sinh, nhóm con «Nghỉ nhiều» (tên theo BA Cổng GV mục 9.2, mig 728) (bắt buộc lớp, học sinh), rồi thấy ở danh sách lớp.
import { expect, test } from '@playwright/test';
import pg from 'pg';
import { DB_URL } from './bao-gia-seed';
import {
  DOMAIN,
  PASSWORD,
  expectAccessible,
  isPhone,
  loginStaffUntil,
  pickOption,
} from './helpers';
import { donBuoiCuCuaBai, emailNguoiDayBai, nguoiDayBai } from './nguoi-day-bai';

test.skip(!PASSWORD || !DB_URL, 'Cần SEED_PASSWORD và DB_URL (dựng lớp giả).');
// KHO 5.12: màn tạm gỡ khỏi cổng Giáo viên (đường cũ về Trang chủ), mã giữ để làm lại; bỏ dòng này khi dựng lại.
test.skip(true, 'Màn tạm gỡ (KHO 5.12)');
test.describe.configure({ mode: 'serial' });

const TAG = `TK${Date.now().toString(36).slice(-5).toUpperCase()}`;
const STUDENT = `Em ${TAG} A`;
let classCode = '';

async function withDb<T>(fn: (db: pg.Client) => Promise<T>): Promise<T> {
  const db = new pg.Client({ connectionString: DB_URL });
  await db.connect();
  try {
    return await fn(db);
  } finally {
    await db.end();
  }
}

test.beforeAll(async () => {
  // Người dạy riêng của bài (R-LOP-08): huỷ buổi còn sống dư từ lần chạy trước trước khi dựng.
  await donBuoiCuCuaBai();
  classCode = await withDb(async (db) => {
    await db.query('begin');
    const branch = "(select id from app.branch where code = 'CS5')";
    await db.query(
      `insert into app.feature_flag (module_code, branch_id, enabled)
       select m, id, true from app.branch, (values ('VAN_HANH_LOP'), ('AFTERSALE')) f (m) where code = 'CS5'
       on conflict (module_code, branch_id) do update set enabled = true`,
    );
    const ids = await db.query<{ admin: string; gv: string }>(
      `select (select id from auth.users where email = $1) as admin, (select id from auth.users where email = $2) as gv`,
      [`quantri.cs5@${DOMAIN}`, emailNguoiDayBai('gv')],
    );
    const { admin, gv } = ids.rows[0] ?? { admin: '', gv: '' };
    await db.query(
      `select set_config('request.jwt.claims', (app.custom_access_token_hook(jsonb_build_object('user_id', $1::uuid,
         'claims', jsonb_build_object('sub', $1::uuid, 'role', 'authenticated', 'aal', 'aal2'))) -> 'claims')::text, true)`,
      [admin],
    );
    await db.query('set local role authenticated');
    const created = await db.query<{ id: string; code: string }>(
      `select r ->> 'id' as id, r ->> 'code' as code from (select app.create_class(jsonb_build_object('branch_id', ${branch},
         'year_code', '2627', 'subject_code', 'DAI', 'grade_code', 'K09', 'class_type_code', 'CB', 'level_code', 'A', 'max_students', 0,
         'start_date', (date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh')::date) + interval '14 days')::date, 'total_sessions', 4,
         'slots', jsonb_build_array(jsonb_build_object('weekday', 1, 'start_time', '18:00', 'end_time', '19:30', 'repeat_weeks', 1,
           'first_date', (date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh')::date) + interval '14 days')::date, 'teacher_id', $1::uuid)))) as r) x`,
      [gv],
    );
    const cls = created.rows[0];
    if (!cls) throw new Error('Không tạo được lớp giả.');
    for (const step of ['DA_TRINH', 'DA_XAC_NHAN', 'DA_DUYET'])
      await db.query('select app.transition_class($1::uuid, $2)', [cls.id, step]);
    await db.query('reset role');
    await db.query(
      `insert into app.parent (code, full_name, phone, branch_id) values ($1, $2, $3, ${branch})`,
      [`PH${TAG}`, `Phụ huynh ${TAG}`, `09${String(Date.now()).slice(-8)}`],
    );
    for (const [i, name] of [STUDENT, `Em ${TAG} B`].entries()) {
      const st = await db.query<{ id: string }>(
        `insert into app.student (code, parent_id, full_name, birth_year, branch_id)
         values ($1, (select id from app.parent where code = $2), $3, 2011, ${branch}) returning id`,
        [`HS${TAG}${i + 1}`, `PH${TAG}`, name],
      );
      const e = await db.query<{ id: string }>(
        `insert into app.enrollment (code, student_id, parent_id, branch_id, package_id, subject_code, delivery_mode_code, status_code, purchased_hours)
         values ($1, $2, (select id from app.parent where code = $3), ${branch}, (select id from app.sales_package where code = 'LC-TOAN-K09'), 'DAI', 'OFF', 'DANG_HOC', 24)
         returning id`,
        [`GD${TAG}${i + 1}`, st.rows[0]?.id, `PH${TAG}`],
      );
      await db.query(
        `insert into app.enrollment_class (enrollment_id, class_id, branch_id, start_date) values ($1, $2, ${branch}, (now() at time zone 'Asia/Ho_Chi_Minh')::date)`,
        [e.rows[0]?.id, cls.id],
      );
    }
    await db.query('commit');
    return cls.code;
  });
});

test.afterAll(async () => {
  await withDb((db) =>
    db.query(
      `update app.feature_flag set enabled = false where module_code = 'AFTERSALE'
         and branch_id = (select id from app.branch where code = 'CS5')`,
    ),
  );
});

test('GV-14: mở Hỗ trợ; form trắng báo lỗi; tạo ticket Học sinh · Nghỉ nhiều thì hiện ở danh sách lớp tôi', async ({
  page,
}) => {
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  // UX LH-5: trang Lớp học bỏ link «Ticket của lớp tôi» (khung GV2-05 không có); vào bằng mục Hỗ trợ.
  await page.goto('/gv/ho-tro');
  await expect(page.getByRole('heading', { level: 1, name: 'Hỗ trợ' })).toBeVisible();
  await page.getByRole('link', { name: 'Tạo yêu cầu' }).first().click();
  await expect(page.getByRole('heading', { level: 1, name: 'Tạo yêu cầu' })).toBeVisible();
  await page.getByRole('button', { name: 'Gửi yêu cầu' }).click();
  await expect(page.getByText('Chọn nhóm.')).toBeVisible();
  await expect(page.getByText('Chọn nhóm con.')).toBeVisible();
  await expect(page.getByText('Mô tả là bắt buộc.')).toBeVisible();
  await expectAccessible(page);
  await pickOption(page, page.getByRole('combobox', { name: 'Nhóm', exact: true }), /^Học sinh$/);
  await pickOption(page, page.getByRole('combobox', { name: 'Nhóm con' }), /^Nghỉ nhiều$/);
  await expect(page.getByTestId('tinh-chat')).toHaveText('Phản ánh');
  // GV2-06 d (mig 755): mức độ gắn sẵn theo nhóm con; khối «Sau khi gửi» xem trước hạn xử lý.
  await expect(page.getByTestId('muc-do')).not.toHaveText('—');
  await expect(page.getByRole('heading', { name: 'Sau khi gửi' })).toBeVisible();
  await expect(page.getByText(/\(ví dụ\)$/)).toBeVisible();
  await page.getByRole('button', { name: 'Gửi yêu cầu' }).click();
  await expect(page.getByText('Nhóm con này bắt buộc chọn lớp.')).toBeVisible();
  await expect(page.getByText('Nhóm con này bắt buộc chọn học sinh.')).toBeVisible();
  await pickOption(
    page,
    page.getByRole('combobox', { name: 'Lớp', exact: true }),
    new RegExp(classCode),
  );
  await pickOption(
    page,
    page.getByRole('combobox', { name: 'Học sinh', exact: true }),
    new RegExp(STUDENT),
  );
  await page.getByLabel('Tiêu đề').fill(`Nghỉ nhiều ${TAG}`);
  await page.getByLabel('Mô tả').fill('Em nghỉ ba buổi liền không báo trước.');
  await page.getByRole('button', { name: 'Gửi yêu cầu' }).click();
  // Gửi xong mở trang chi tiết yêu cầu vừa tạo (máy tính và điện thoại cùng một trang).
  await expect(page).toHaveURL(/\/gv\/ho-tro\/[0-9a-f-]{36}$/);
  await expect(page.getByRole('heading', { level: 1, name: `Nghỉ nhiều ${TAG}` })).toBeVisible();
  const info = page.locator('dl').first();
  await expect(info).toContainText('Học sinh › Nghỉ nhiều');
  await expect(info).toContainText(classCode);
  await expect(info).toContainText(STUDENT);
  await expect(page.getByText('Mới', { exact: true }).first()).toBeVisible();
});

test('GV2-06: tìm ở máy chủ theo tiêu đề; máy tính chuyển được sang Kanban chỉ xem', async ({
  page,
}) => {
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.goto('/gv/ho-tro');
  const title = `Nghỉ nhiều ${TAG}`;
  await expect(page.getByText(title).filter({ visible: true })).toBeVisible();
  const search = page.getByPlaceholder('Tìm mã, tiêu đề, tên học sinh…');
  await search.fill('khong-co-yeu-cau-nay');
  await expect(page.getByText('Không có kết quả khớp bộ lọc')).toBeVisible();
  await search.fill(TAG);
  await expect(page.getByText(title).filter({ visible: true })).toBeVisible();
  const views = page.getByRole('group', { name: 'Kiểu xem' });
  if (isPhone(page)) {
    await expect(views.getByRole('button', { name: 'Kanban' })).toHaveCount(0);
    await expect(page.getByRole('button', { name: 'Cột', exact: true })).toHaveCount(0);
  } else {
    await views.getByRole('button', { name: 'Kanban' }).click();
    await expect(page.getByRole('region', { name: 'Kanban yêu cầu' })).toContainText(title);
  }
  await expectAccessible(page);
});

// D-30-15 (RS-30-44), đặt TRƯỚC bài tắt cờ bên dưới: nút «Tạo yêu cầu về em này» ở Hồ sơ học sinh mở biểu mẫu đã chọn sẵn lớp và em.
test('Hồ sơ học sinh: «Tạo yêu cầu về em này» mở biểu mẫu có sẵn lớp và học sinh', async ({
  page,
}) => {
  const ids = await withDb(async (db) => {
    const r = await db.query<{ cls: string; stu: string }>(
      `select (select id from app.class where code = $1) as cls, (select id from app.student where full_name = $2) as stu`,
      [classCode, STUDENT],
    );
    return r.rows[0] ?? { cls: '', stu: '' };
  });
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.goto(`/gv/lop/${ids.cls}/hoc-sinh/${ids.stu}`);
  await page.getByRole('link', { name: 'Tạo yêu cầu về em này' }).click();
  await expect(page).toHaveURL(
    new RegExp(`/gv/ho-tro/tao\\?class_id=${ids.cls}&student_id=${ids.stu}&tu=ho-so$`),
  );
  await expect(page.getByRole('combobox', { name: 'Lớp', exact: true })).toContainText(classCode);
  await expect(page.getByRole('combobox', { name: 'Học sinh', exact: true })).toContainText(
    STUDENT,
  );
  // C-30-33 (GV2-06_tao_yeu_cau): ô chọn có nhãn nhìn thấy; «Nhờ CSKH liên hệ» điền sẵn nhóm Học sinh, nhóm con Nhờ liên hệ phụ huynh.
  await expect(page.locator('label', { hasText: /^Nhóm con$/ })).toBeVisible();
  await expect(page.locator('label', { hasText: /^Buổi$/ })).toBeVisible();
  await page.goto(`/gv/lop/${ids.cls}/hoc-sinh/${ids.stu}`);
  await page.getByRole('link', { name: 'Nhờ CSKH liên hệ' }).click();
  await expect(page.getByRole('combobox', { name: 'Nhóm', exact: true })).toContainText('Học sinh');
  await expect(page.getByRole('combobox', { name: 'Nhóm con', exact: true })).toContainText(
    'Nhờ liên hệ phụ huynh',
  );
  await expect(page.getByRole('combobox', { name: 'Học sinh', exact: true })).toContainText(
    STUDENT,
  );
});

test('GV-14: cờ tắt thì báo phân hệ chưa bật', async ({ page }) => {
  await withDb((db) =>
    db.query(
      `update app.feature_flag set enabled = false where module_code = 'AFTERSALE'
         and branch_id = (select id from app.branch where code = 'CS5')`,
    ),
  );
  await loginStaffUntil(page, nguoiDayBai('gv'), /\/gv$/);
  await page.goto('/gv/ho-tro');
  await expect(page.getByText(/chưa bật/i).first()).toBeVisible();
});
