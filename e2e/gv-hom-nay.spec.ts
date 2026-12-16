// Trang chủ cổng Giáo viên (canvas S01, 10/12). Các bài dùng dữ liệu giả do bài chặn lời gọi app.teacher_my_sessions (hàm của Code 2, bài pgTAP riêng) để kiểm
// cách hiện; không phụ thuộc buổi trong cơ sở dữ liệu (bài GV-05 dựng buổi hôm nay cho cùng tài khoản gv.cs5, nên "hôm nay trống" không thể dựa vào dữ liệu thật).
import { expect, test, type Page } from '@playwright/test';
import { PASSWORD, expectAccessible, isPhone, loginStaff } from './helpers';

test.skip(!PASSWORD, 'Cần SEED_PASSWORD.');

// Lời gọi sang địa chỉ Supabase là khác nguồn gốc: trả kèm tiêu đề CORS và trả lời luôn lời hỏi trước (OPTIONS).
const cors = {
  'access-control-allow-origin': '*',
  'access-control-allow-headers': '*',
  'access-control-allow-methods': 'POST, OPTIONS',
};

/** Máy chủ giả lọc theo khoảng ngày như hàm thật: Trang chủ gọi riêng hôm nay và 13 ngày trước. */
async function mockSessions(page: Page, rows: { session_date: string }[]) {
  await page.route('**/rest/v1/rpc/teacher_my_sessions*', (route) => {
    if (route.request().method() === 'OPTIONS')
      return route.fulfill({ status: 204, headers: cors });
    // Lời gọi việc còn nợ (p_mode CAN_LAM) không gửi khoảng ngày: trả mọi buổi.
    const { p_from, p_to } = route.request().postDataJSON() as { p_from?: string; p_to?: string };
    const found = rows.filter(
      (r) => (!p_from || r.session_date >= p_from) && (!p_to || r.session_date <= p_to),
    );
    return route.fulfill({
      status: 200,
      contentType: 'application/json',
      headers: cors,
      body: JSON.stringify({ total: found.length, rows: found }),
    });
  });
}

test('S01: hôm nay không có buổi thì ghi rõ, có đường dẫn sang Lịch dạy', async ({ page }) => {
  await page.route('**/rest/v1/rpc/teacher_my_sessions*', (route) =>
    route.request().method() === 'OPTIONS'
      ? route.fulfill({ status: 204, headers: cors })
      : route.fulfill({
          status: 200,
          contentType: 'application/json',
          headers: cors,
          body: JSON.stringify({ total: 0, rows: [] }),
        }),
  );
  await loginStaff(page, 'gv.cs5');
  await expect(page).toHaveURL(/\/gv$/);
  await expect(page.getByRole('heading', { level: 1, name: /xin chào/i })).toBeVisible();
  await expect(page.getByText('Hôm nay không có buổi dạy.')).toBeVisible();
  await expect(page.getByRole('link', { name: 'Xem lịch dạy' })).toBeVisible();
  await expect(
    page.getByRole('region', { name: 'Tổng quan lớp học và kết quả học tập' }),
  ).toBeVisible();
  await expectAccessible(page);
});

test('S01: «Lịch dạy hôm nay» ghi trạng thái từng buổi; «Vào lớp» mở đúng màn; buổi quá hạn không vào «Công việc» (R-V2-37)', async ({
  page,
}) => {
  // Giờ 00:00–00:01 để "đã kết thúc" đúng gần như mọi giờ chạy.
  const base = {
    class_id: 'c',
    subject_name: 'Toán',
    session_date: new Date().toLocaleDateString('en-CA', { timeZone: 'Asia/Ho_Chi_Minh' }),
    start_time: '00:00:00',
    end_time: '00:01:00',
    type_code: 'CHINH',
    my_role: 'GIAO_VIEN',
    has_content: false,
    pending_reason: null,
  };
  const inHours = (h: number) => new Date(Date.now() + h * 3_600_000).toISOString();
  const rows = [
    {
      ...base,
      session_id: 'a',
      class_code: 'LDONE',
      session_no: 9,
      status_code: 'DONE',
      deadline_at: inHours(-2),
    },
    {
      ...base,
      session_id: 'b',
      class_code: 'LSAP',
      session_no: 6,
      status_code: 'DA_CHOT',
      deadline_at: inHours(1),
      progress: { attendance_done: 1, attendance_total: 4 },
    },
    {
      ...base,
      session_id: 'c',
      class_code: 'LQUA',
      session_no: 3,
      status_code: 'DA_CHOT',
      deadline_at: inHours(-1),
      progress: { attendance_done: 1, attendance_total: 4 },
    },
  ];
  await mockSessions(page, rows);
  await loginStaff(page, 'gv.cs5');
  const today = page.getByRole('region', { name: 'Lịch dạy hôm nay' });
  await expect(today.getByRole('listitem')).toHaveCount(3);
  await expect(today.getByText('Hoàn thành', { exact: true })).toBeVisible();
  // Artifact S01: dòng 2 là «Cơ sở · sĩ số», mã lớp đầy đủ nằm ở tooltip (title) của tên lớp.
  const lsap = today.getByRole('listitem').filter({ has: page.getByTitle('LSAP') });
  await expect(lsap.getByRole('link', { name: 'Vào lớp' })).toHaveAttribute(
    'href',
    '/gv/buoi/b/diem-danh',
  );
  const todo = page.getByRole('region', { name: /Công việc cần xử lý/ });
  await expect(todo).toContainText('Điểm danh chưa xong');
  await expect(todo.getByRole('link', { name: /Điểm danh chưa xong/ })).toHaveAttribute(
    'title',
    /Toán · LSAP · Buổi 6/,
  );
  await expect(todo).not.toContainText('LQUA');
  await expect(todo.getByRole('link', { name: /Điểm danh chưa xong/ })).toHaveAttribute(
    'href',
    '/gv/buoi/b',
  );
  await expectAccessible(page);
});

test('GV2-04: chỉ còn buổi quá hạn thì không ghi «Đã xong hết việc»', async ({ page }) => {
  const late = {
    session_id: 'q',
    class_id: 'c',
    class_code: 'LQUA',
    subject_name: 'Toán',
    session_no: 3,
    session_date: new Date(Date.now() - 86_400_000).toLocaleDateString('en-CA', {
      timeZone: 'Asia/Ho_Chi_Minh',
    }),
    start_time: '18:00:00',
    end_time: '19:30:00',
    type_code: 'CHINH',
    status_code: 'DA_CHOT',
    my_role: 'GIAO_VIEN',
    has_content: false,
    pending_reason: null,
    deadline_at: new Date(Date.now() - 3_600_000).toISOString(),
    progress: { attendance_done: 1, attendance_total: 4 },
  };
  await mockSessions(page, [late]);
  await loginStaff(page, 'gv.cs5');
  const todo = page.getByRole('region', { name: /Công việc cần xử lý/ });
  await expect(todo.getByText('Còn việc quá hạn')).toBeVisible();
  await expect(todo.getByText('Đã xong hết việc')).toHaveCount(0);
  await expect(todo).not.toContainText('LQUA');
  await expect(todo.getByRole('link', { name: 'Xem buổi còn việc' })).toHaveAttribute(
    'href',
    '/gv/lich?kieu=ds&goc=no',
  );
  await expectAccessible(page);
});

test('Gói 2: buổi đã điểm danh xong mà chưa có nội dung thì Trang chủ có dòng «Buổi chưa có nội dung», bấm mở màn nội dung', async ({
  page,
}) => {
  // Buổi hôm qua 18:00–19:30, hạn còn 6 giờ: đã kết thúc ở mọi giờ chạy bài, chưa quá hạn (R-V2-37). Buổi quá hạn cùng điều kiện không được nhắc.
  const yesterday = new Date(Date.now() - 86_400_000).toLocaleDateString('en-CA', {
    timeZone: 'Asia/Ho_Chi_Minh',
  });
  const base = {
    class_id: 'c',
    subject_name: 'Toán',
    session_date: yesterday,
    start_time: '18:00:00',
    end_time: '19:30:00',
    type_code: 'CHINH',
    status_code: 'DA_CHOT',
    my_role: 'GIAO_VIEN',
    has_content: false,
    pending_reason: null,
    progress: { attendance_done: 4, attendance_total: 4 },
  };
  const rows = [
    {
      ...base,
      session_id: 'nd',
      class_code: 'LNOIDUNG',
      session_no: 7,
      deadline_at: new Date(Date.now() + 6 * 3_600_000).toISOString(),
    },
    {
      ...base,
      session_id: 'qh',
      class_code: 'LQUA',
      session_no: 3,
      deadline_at: new Date(Date.now() - 3_600_000).toISOString(),
    },
  ];
  await mockSessions(page, rows);
  await loginStaff(page, 'gv.cs5');
  // B3: nhắc là dòng ĐẦU của «Công việc cần xử lý»; buổi nào thì hiện khi rê chuột (canvas S01).
  const todo = page.getByRole('region', { name: /Công việc cần xử lý/ });
  const first = todo.getByRole('listitem').first().getByRole('link');
  await expect(first).toContainText('Buổi chưa có nội dung');
  await expect(first).toHaveAttribute('title', /Toán · LNOIDUNG · Buổi 7/);
  await expect(first).not.toHaveAttribute('title', /LQUA/);
  await expectAccessible(page);
  await first.click();
  await expect(page).toHaveURL(/\/gv\/buoi\/nd\/noi-dung$/);
});

// Chat 23:18 15/12 (anh Trường 23:12): Trang chủ laptop vừa MỘT màn, không cuộn trang; Lịch dạy nhiều buổi thì danh sách cuộn riêng, đầu
// khối và «Xem tất cả» đứng yên. Số buổi giả chỉ cần đủ nhiều để tràn khối; bài không giả định khối chứa được mấy dòng.
for (const [width, height] of [
  [1366, 768],
  [1470, 956],
] as const) {
  test(`S01 laptop ${width}×${height}: Trang chủ không cuộn trang; Lịch dạy nhiều buổi thì cuộn riêng trong khối`, async ({
    page,
  }) => {
    test.skip(isPhone(page), 'điện thoại giữ cuộn trang bình thường');
    await page.setViewportSize({ width, height });
    const date = new Date().toLocaleDateString('en-CA', { timeZone: 'Asia/Ho_Chi_Minh' });
    const many = Array.from({ length: 30 }, (_, i) => ({
      session_id: `m${i}`,
      class_id: 'c',
      class_code: `LNHIEU${i}`,
      subject_name: 'Toán',
      session_no: i + 1,
      session_date: date,
      start_time: '23:00:00',
      end_time: '23:59:00',
      type_code: 'CHINH',
      status_code: 'DA_CHOT',
      my_role: 'GIAO_VIEN',
      has_content: false,
      pending_reason: null,
      deadline_at: new Date(Date.now() + 86_400_000).toISOString(),
    }));
    await mockSessions(page, many);
    await loginStaff(page, 'gv.cs5');
    const schedule = page.getByRole('region', { name: 'Lịch dạy hôm nay' });
    await expect(schedule.getByRole('listitem')).toHaveCount(many.length);
    // Không cuộn ở cấp trang.
    expect(
      await page.evaluate<number>('document.documentElement.scrollHeight - window.innerHeight'),
    ).toBeLessThanOrEqual(0);
    // Danh sách tràn khối thì cuộn riêng; cuộn tới dòng cuối, đầu khối vẫn trong màn.
    // Đo bằng chuỗi (thư mục e2e không có kiểu DOM), như gv-bo-cuc.spec.ts.
    expect(
      await page.evaluate<string>(`(() => {
        const ul = document.querySelector('section[aria-labelledby=gv-sessions] ul');
        return ul.scrollHeight > ul.clientHeight ? getComputedStyle(ul).overflowY : 'không tràn';
      })()`),
    ).toBe('auto');
    await schedule.getByRole('listitem').last().scrollIntoViewIfNeeded();
    await expect(schedule.getByRole('listitem').last()).toBeInViewport();
    await expect(schedule.getByRole('heading', { name: 'Lịch dạy hôm nay' })).toBeInViewport();
    await expect(schedule.getByRole('link', { name: 'Xem tất cả' })).toBeInViewport();
    expect(
      await page.evaluate<number>('document.documentElement.scrollTop || window.scrollY'),
    ).toBe(0);
  });
}
