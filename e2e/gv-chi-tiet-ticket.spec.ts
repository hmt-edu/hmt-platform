// GV2-06 Chi tiết ticket ở cổng Giáo viên (khung GV2-06_chi_tiet_ticket, migration 749). Dữ liệu giả: bật cờ AFTERSALE ở CS5 (trả lại như cũ sau bài),
// giáo viên gv.cs5 tạo một ticket giáo viên; dựng sẵn trạng thái Đã xử lý, một ghi chú nội bộ và một dòng Trao đổi.
// Giáo viên không thấy ghi chú nội bộ (R-GV-25); «Chưa ổn, mở lại» cần lý do; gửi phản hồi; «Xác nhận đã ổn» đóng yêu cầu.
import { expect, test } from '@playwright/test';
import pg from 'pg';
import { DB_URL } from './bao-gia-seed';
import { DOMAIN, PASSWORD, expectAccessible, loginStaffUntil } from './helpers';

test.skip(!PASSWORD || !DB_URL, 'Cần SEED_PASSWORD và DB_URL (dựng ticket giả).');
test.describe.configure({ mode: 'serial' });

const TAG = `CT${Date.now().toString(36).slice(-5).toUpperCase()}`;
const BRANCH = "(select id from app.branch where code = 'CS5')";
let ticketId = '';
let flagBefore: boolean | null = null;

async function withDb<T>(fn: (db: pg.Client) => Promise<T>): Promise<T> {
  const db = new pg.Client({ connectionString: DB_URL });
  await db.connect();
  try {
    return await fn(db);
  } finally {
    await db.end();
  }
}

/** Dựng ticket về trạng thái Đã xử lý (bằng quyền chủ DB, như người xử lý đã làm). */
async function markResolved(db: pg.Client, resolution: string) {
  await db.query(
    `update app.ticket set status_code = 'DA_XU_LY', resolution = $2, resolved_at = now(),
            assignee_id = (select id from auth.users where email = $3) where id = $1`,
    [ticketId, resolution, `quantri.cs5@${DOMAIN}`],
  );
}

test.beforeAll(async () => {
  await withDb(async (db) => {
    flagBefore =
      (
        await db.query<{ enabled: boolean }>(
          `select enabled from app.feature_flag where module_code = 'AFTERSALE' and branch_id = ${BRANCH}`,
        )
      ).rows[0]?.enabled ?? null;
    await db.query('begin');
    await db.query(
      `insert into app.feature_flag (module_code, branch_id, enabled) select 'AFTERSALE', id, true from app.branch where code = 'CS5'
       on conflict (module_code, branch_id) do update set enabled = true`,
    );
    const gv = (
      await db.query<{ id: string }>('select id from auth.users where email = $1', [
        `gv.cs5@${DOMAIN}`,
      ])
    ).rows[0]!.id;
    await db.query(
      `select set_config('request.jwt.claims', (app.custom_access_token_hook(jsonb_build_object('user_id', $1::uuid,
         'claims', jsonb_build_object('sub', $1::uuid, 'role', 'authenticated', 'aal', 'aal1'))) -> 'claims')::text, true)`,
      [gv],
    );
    await db.query('set local role authenticated');
    ticketId = (
      await db.query<{ id: string }>(
        `select (app.create_ticket(jsonb_build_object('ticket_type', 'GV', 'title', $1::text, 'description', 'Mô tả giả E2E',
           'channel_code', 'GIAO_VIEN_BAO', 'category_code', 'GV_01_10')) ->> 'id') as id`,
        [`Máy chiếu giả ${TAG}`],
      )
    ).rows[0]!.id;
    await db.query('reset role');
    await db.query(
      `insert into app.ticket_event (ticket_id, branch_id, event_type, note, visibility) values
         ($1, ${BRANCH}, 'GHI_CHU', 'Ghi chú nội bộ giả E2E', 'NOI_BO'),
         ($1, ${BRANCH}, 'GHI_CHU', 'Trao đổi giả E2E với thầy cô', 'GIAO_VIEN')`,
      [ticketId],
    );
    await markResolved(db, 'Đã thay dây giả');
    await db.query('commit');
  });
});

test.afterAll(async () => {
  await withDb(async (db) => {
    await db.query('begin');
    await db.query("set local session_replication_role = 'replica'");
    await db.query('delete from app.ticket_event where ticket_id = $1', [ticketId]);
    await db.query('delete from app.ticket where id = $1', [ticketId]);
    if (flagBefore === null)
      await db.query(
        `delete from app.feature_flag where module_code = 'AFTERSALE' and branch_id = ${BRANCH}`,
      );
    else
      await db.query(
        `update app.feature_flag set enabled = $1 where module_code = 'AFTERSALE' and branch_id = ${BRANCH}`,
        [flagBefore],
      );
    await db.query('commit');
  });
});

test('GV2-06 Kanban (máy tính): ra đủ 7 cột, thẻ ticket mở được chi tiết (C-30-29)', async ({
  page,
}, testInfo) => {
  test.skip(
    testInfo.project.name === 'dien-thoai',
    'Điện thoại không có Kanban (chip trạng thái thay).',
  );
  await loginStaffUntil(page, 'gv.cs5', /\/gv$/);
  await page.goto('/gv/ho-tro');
  await page.getByRole('button', { name: 'Kanban', exact: true }).click();
  const board = page.getByRole('region', { name: 'Kanban yêu cầu' });
  await expect(board.getByRole('heading', { level: 2 })).toHaveText([
    /^Mới/,
    /^Đã giao/,
    /^Đang xử lý/,
    /^Chờ thông tin/,
    /^Đã xử lý/,
    /^Đã đóng/,
    /^Đã huỷ/,
  ]);
  const card = board.locator(`a[href="/gv/ho-tro/${ticketId}"]`);
  await expect(card).toBeVisible();
  await expectAccessible(page);
  await card.click();
  await expect(page.getByRole('heading', { name: `Máy chiếu giả ${TAG}` })).toBeVisible();
});

test('GV2-06: chi tiết ticket: không thấy ghi chú nội bộ; mở lại cần lý do; phản hồi; xác nhận đã ổn', async ({
  page,
}) => {
  await loginStaffUntil(page, 'gv.cs5', /\/gv$/);
  await page.goto('/gv/ho-tro');
  // Chip lọc ở máy chủ (migration 750): ticket Đã xử lý có ở «Đã xử lý, chờ xác nhận», không có ở «Đang mở».
  // Laptop là bảng, điện thoại là thẻ (khung GV2-06_dt_danh_sach): chọn liên kết đang hiện.
  const open = page.locator(`a[href="/gv/ho-tro/${ticketId}"]:visible`);
  await page.getByRole('button', { name: /^Đang mở/ }).click();
  await expect(open).toHaveCount(0);
  await page.getByRole('button', { name: /^Đã xử lý, chờ xác nhận/ }).click();
  await expect(open).toHaveCount(1);
  await expectAccessible(page);
  await open.click();
  await expect(page).toHaveURL(new RegExp(`/gv/ho-tro/${ticketId}$`));
  await expect(page.getByRole('heading', { name: `Máy chiếu giả ${TAG}` })).toBeVisible();
  const talk = page.getByRole('list', { name: 'Lịch sử trao đổi' });
  await expect(talk).toContainText('Trao đổi giả E2E với thầy cô');
  await expect(page.getByText('Ghi chú nội bộ giả E2E')).toHaveCount(0);
  await expect(page.getByText('Người phụ trách đã xử lý.')).toBeVisible();
  await expectAccessible(page);

  // Mở lại: thiếu lý do thì không bấm được.
  await page.getByRole('button', { name: 'Chưa ổn, mở lại' }).click();
  const dialog = page.getByRole('dialog', { name: 'Chưa ổn, mở lại' });
  await expect(dialog.getByRole('button', { name: 'Mở lại' })).toBeDisabled();
  await dialog.getByLabel('Lý do').fill('Máy vẫn tắt giả');
  await dialog.getByRole('button', { name: 'Mở lại' }).click();
  await expect(dialog).toBeHidden();
  await expect(talk).toContainText('Chưa ổn, mở lại: Máy vẫn tắt giả');
  await expect(page.getByRole('button', { name: 'Xác nhận đã ổn' })).toHaveCount(0);

  await page.getByLabel('Phản hồi').fill('Em gửi thêm thông tin giả');
  await page.getByRole('button', { name: 'Gửi phản hồi' }).click();
  await expect(talk).toContainText('Em gửi thêm thông tin giả');

  await withDb((db) => markResolved(db, 'Đã thay quạt giả'));
  await page.reload();
  await page.getByRole('button', { name: 'Xác nhận đã ổn' }).click();
  await expect(page.getByText('Đã xác nhận, yêu cầu đã đóng', { exact: true })).toBeVisible();
  await expect(page.getByRole('button', { name: 'Gửi phản hồi' })).toHaveCount(0);
  const status = await withDb(
    async (db) =>
      (
        await db.query<{ status_code: string }>(
          'select status_code from app.ticket where id = $1',
          [ticketId],
        )
      ).rows[0]!.status_code,
  );
  expect(status).toBe('DA_DONG');
});
