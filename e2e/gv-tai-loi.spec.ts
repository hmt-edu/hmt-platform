// E-30-21: ba màn cổng Giáo viên có chỗ tải lỗi được bổ sung «Thử lại» (Trang chủ, Chi tiết yêu cầu, Tạo yêu cầu).
// Lỗi và dữ liệu đều giả bằng cách chặn lời gọi máy chủ, không phụ thuộc cơ sở dữ liệu ngoài tài khoản đăng nhập.
import { expect, test, type Page } from '@playwright/test';
import { PASSWORD, expectAccessible, loginStaffUntil, pickOption } from './helpers';

test.skip(!PASSWORD, 'Cần SEED_PASSWORD.');

// Lời gọi sang địa chỉ Supabase là khác nguồn gốc: trả kèm tiêu đề CORS và trả lời luôn lời hỏi trước (OPTIONS).
const cors = {
  'access-control-allow-origin': '*',
  'access-control-allow-headers': '*',
  'access-control-allow-methods': 'POST, OPTIONS',
};

/** Chặn một hàm máy chủ: lỗi máy chủ cho tới khi gọi `recover()`, sau đó trả `body`. */
async function flaky(page: Page, fn: string, body: unknown) {
  const state = { failing: true, calls: 0 };
  await page.route(`**/rest/v1/rpc/${fn}*`, (route) => {
    if (route.request().method() === 'OPTIONS')
      return route.fulfill({ status: 204, headers: cors });
    state.calls += 1;
    return route.fulfill({
      status: state.failing ? 500 : 200,
      contentType: 'application/json',
      headers: cors,
      body: JSON.stringify(state.failing ? { code: 'XX000', message: 'lỗi giả' } : body),
    });
  });
  return {
    state,
    recover: () => {
      state.failing = false;
    },
  };
}

test('Trang chủ: khối «Tuần này» lỗi thì báo, Thử lại thì hiện số', async ({ page }) => {
  const none = { done: 0, on_time: 0, late: 0, unstamped: 0, rate: null };
  const server = await flaky(page, 'teacher_week_summary', {
    week_start: '2026-11-30',
    week_end: '2026-12-06',
    sessions: { done: 1, total: 15 },
    hours: { done: 1.5, total: 22.5 },
    on_time: { this_week: none, last_week: none },
  });
  await loginStaffUntil(page, 'gv.cs5', /\/gv$/);
  await expect(page.getByText(/Chưa tải được khối «Tuần này»/)).toBeVisible();
  await expect(page.getByRole('heading', { level: 1, name: 'Trang chủ' })).toBeVisible();
  await expectAccessible(page);
  server.recover();
  await page.getByRole('button', { name: 'Thử lại' }).first().click();
  await expect(page.getByRole('region', { name: 'Tuần này' })).toContainText('1/15');
});

test('Chi tiết yêu cầu: tải lỗi có Thử lại, bấm thì gọi lại máy chủ', async ({ page }) => {
  const server = await flaky(page, 'teacher_ticket_detail', null);
  await loginStaffUntil(page, 'gv.cs5', /\/gv$/);
  await page.goto('/gv/ho-tro/00000000-0000-0000-0000-000000000000');
  await expect(page.getByText('Không tải được yêu cầu')).toBeVisible();
  await expectAccessible(page);
  const before = server.state.calls;
  await page.getByRole('button', { name: 'Thử lại' }).click();
  await expect.poll(() => server.state.calls).toBeGreaterThan(before);
  await expect(page.getByRole('link', { name: 'Về Hỗ trợ' })).toBeVisible();
});

test('Tạo yêu cầu: tải danh sách buổi lỗi thì báo, Thử lại thì hết báo', async ({ page }) => {
  await page.route('**/rest/v1/rpc/teacher_ticket_options*', (route) =>
    route.request().method() === 'OPTIONS'
      ? route.fulfill({ status: 204, headers: cors })
      : route.fulfill({
          status: 200,
          contentType: 'application/json',
          headers: cors,
          body: JSON.stringify({
            categories: [],
            classes: [{ id: 'c1', code: 'LOP-GIA', subject_name: 'Toán', students: [] }],
          }),
        }),
  );
  const server = await flaky(page, 'teacher_my_sessions', { total: 0, rows: [] });
  await loginStaffUntil(page, 'gv.cs5', /\/gv$/);
  await page.goto('/gv/ho-tro/tao');
  await pickOption(page, page.getByRole('combobox', { name: 'Lớp', exact: true }), /LOP-GIA/);
  const alert = page.getByText(/Chưa tải được danh sách buổi/);
  await expect(alert).toBeVisible();
  server.recover();
  await page.getByRole('button', { name: 'Thử lại' }).click();
  await expect(alert).toHaveCount(0);
});
