// B-27-05: tab mở từ trước khi cập nhật bản mới, tệp của màn xác thực hai bước không còn (máy chủ trả HTML thay JS).
// Không cần đăng nhập: chưa đăng nhập thì màn này chuyển về trang đăng nhập sau khi tải được mã của màn.
import { expect, test } from '@playwright/test';

const CHUNK = '**/assets/MfaPages-*.js';
const staleResponse = {
  status: 200,
  contentType: 'text/html',
  body: '<!doctype html><title>x</title>',
};

test('tệp màn cũ: trang tự tải lại một lần rồi mở được màn', async ({ page, browserName }) => {
  let documents = 0;
  page.on('request', (r) => {
    if (r.isNavigationRequest() && r.frame() === page.mainFrame()) documents += 1;
  });
  // Lần mở đầu: tệp cũ. Sau khi trang tải lại: tệp có thật.
  await page.route(CHUNK, (route) =>
    documents < 2 ? route.fulfill(staleResponse) : route.continue(),
  );
  // Máy chủ đã có bản mới: lần hỏi lại index.html (không phải mở trang) thấy tên tệp gốc khác.
  await page.route(
    (url) => url.pathname === '/',
    (route) =>
      route.request().resourceType() === 'fetch'
        ? route.fulfill({
            status: 200,
            contentType: 'text/html',
            body: '<script type="module" src="/assets/index-moi.js"></script>',
          })
        : route.continue(),
  );
  await page.goto('/xac-thuc-hai-buoc');
  await expect.poll(() => documents).toBe(2);
  if (browserName === 'webkit') {
    // WebKit của Playwright giữ tệp giả trong bộ nhớ đệm qua lần tải lại (ngoài đời bản mới đổi tên tệp nên không gặp):
    // chỉ đòi trang lên được (đăng nhập hoặc khung lỗi) và không tải lại lần nữa.
    await expect(
      page.getByText('Hệ thống vừa cập nhật').or(page.getByLabel('Mật khẩu', { exact: true })),
    ).toBeVisible();
  } else {
    await expect(page).toHaveURL(/\/dang-nhap$/);
  }
  expect(documents).toBe(2);
});

// Soi UX Bán hàng 23/12: khung lỗi tải tệp màn nói «Hệ thống vừa cập nhật», nút Tải lại; không lộ câu lỗi kỹ thuật.
test('tệp màn lỗi mãi: khung «Hệ thống vừa cập nhật» có nút Tải lại, không lộ câu lỗi kỹ thuật', async ({
  page,
}) => {
  await page.route(CHUNK, (route) => route.fulfill(staleResponse));
  await page.goto('/xac-thuc-hai-buoc');
  await expect(page.getByText('Hệ thống vừa cập nhật')).toBeVisible();
  await expect(page.getByRole('button', { name: 'Tải lại' })).toBeVisible();
  await expect(page.getByText(/dynamically imported module|Mã lỗi/)).toHaveCount(0);
});
