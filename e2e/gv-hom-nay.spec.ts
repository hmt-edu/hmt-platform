// GV2-04 Trang chủ (cổng giáo viên; trước là «Hôm nay»). Cả hai bài dùng dữ liệu giả do bài chặn lời gọi app.teacher_my_sessions (hàm của Code 2, bài pgTAP riêng) để kiểm
// cách hiện; không phụ thuộc buổi trong cơ sở dữ liệu (bài GV-05 dựng buổi hôm nay cho cùng tài khoản gv.cs5, nên "hôm nay trống" không thể dựa vào dữ liệu thật).
import { expect, test, type Route } from '@playwright/test';
import { PASSWORD, expectAccessible, loginStaff } from './helpers';

test.skip(!PASSWORD, 'Cần SEED_PASSWORD.');

// Lời gọi sang địa chỉ Supabase là khác nguồn gốc: trả kèm tiêu đề CORS và trả lời luôn lời hỏi trước (OPTIONS).
const cors = {
  'access-control-allow-origin': '*',
  'access-control-allow-headers': '*',
  'access-control-allow-methods': 'POST, OPTIONS',
};

test('GV2-04: hôm nay không có buổi thì khung trên hiện buổi gần nhất trong 7 ngày, có đường dẫn sang Lịch dạy', async ({
  page,
}) => {
  const inDays = (n: number) =>
    new Date(Date.now() + n * 86_400_000).toLocaleDateString('en-CA', {
      timeZone: 'Asia/Ho_Chi_Minh',
    });
  const next = {
    session_id: 'n',
    class_id: 'c',
    class_code: 'LNEXT',
    subject_name: 'Toán',
    session_no: 2,
    session_date: inDays(2),
    start_time: '19:30:00',
    end_time: '21:00:00',
    type_code: 'CHINH',
    status_code: 'DA_CHOT',
    my_role: 'GIAO_VIEN',
    has_content: false,
    deadline_at: `${inDays(3)}T05:00:00+07:00`,
    pending_reason: null,
  };
  await page.route('**/rest/v1/rpc/teacher_my_sessions*', (route) =>
    route.request().method() === 'OPTIONS'
      ? route.fulfill({ status: 204, headers: cors })
      : route.fulfill({
          status: 200,
          contentType: 'application/json',
          headers: cors,
          body: JSON.stringify({ total: 1, rows: [next] }),
        }),
  );
  await loginStaff(page, 'gv.cs5');
  await expect(page).toHaveURL(/\/gv$/);
  await expect(page.getByRole('heading', { level: 1, name: 'Trang chủ' })).toBeVisible();
  const card = page.getByRole('region', { name: 'Buổi gần nhất trong 7 ngày tới' });
  await expect(card).toContainText('Toán · LNEXT · Buổi 2');
  await expect(card).toContainText('Bắt đầu sau');
  await expect(card.getByRole('link', { name: 'Mở buổi' })).toHaveAttribute('href', '/gv/buoi/n');
  await expect(page.getByText('Hôm nay không có buổi dạy.')).toBeVisible();
  await expect(page.getByRole('link', { name: 'Mở Lịch dạy' })).toBeVisible();
  await expectAccessible(page);
});

test('GV2-04 A1: buổi của lớp có trong «Lớp học» ghi tên lớp ngắn (môn · khối · số buổi), mã lớp chữ nhỏ riêng', async ({
  page,
}) => {
  const inDays = (n: number) =>
    new Date(Date.now() + n * 86_400_000).toLocaleDateString('en-CA', {
      timeZone: 'Asia/Ho_Chi_Minh',
    });
  const next = {
    session_id: 'n',
    class_id: 'c-toan-9',
    class_code: 'CS5-2627-TOAN-K09-NC-A-001',
    subject_name: 'Toán',
    session_no: 20,
    session_date: inDays(2),
    start_time: '19:30:00',
    end_time: '21:00:00',
    type_code: 'CHINH',
    status_code: 'DA_CHOT',
    my_role: 'GIAO_VIEN',
    has_content: false,
    deadline_at: `${inDays(3)}T05:00:00+07:00`,
    pending_reason: null,
  };
  const reply = (body: unknown) => (route: Route) =>
    route.request().method() === 'OPTIONS'
      ? route.fulfill({ status: 204, headers: cors })
      : route.fulfill({
          status: 200,
          contentType: 'application/json',
          headers: cors,
          body: JSON.stringify(body),
        });
  await page.route('**/rest/v1/rpc/teacher_my_sessions*', reply({ total: 1, rows: [next] }));
  await page.route(
    '**/rest/v1/rpc/teacher_my_classes*',
    reply({
      total: 1,
      rows: [
        {
          class_id: 'c-toan-9',
          class_code: 'CS5-2627-TOAN-K09-NC-A-001',
          subject_name: 'Toán',
          grade_name: 'Khối 9',
          branch_name: 'Cơ sở 5',
          slots: [],
          done_sessions: 19,
          total_sessions: 30,
          student_count: 12,
          attendance: { present: 0, total: 0, rate: null },
          my_role: 'GIAO_VIEN',
          state: 'DANG_HOC',
        },
      ],
    }),
  );
  await loginStaff(page, 'gv.cs5');
  await expect(page).toHaveURL(/\/gv$/);
  const card = page.getByRole('region', { name: 'Buổi gần nhất trong 7 ngày tới' });
  await expect(card.getByText('Toán · Khối 9 · Buổi 20', { exact: true })).toBeVisible();
  await expect(card.getByText('CS5-2627-TOAN-K09-NC-A-001', { exact: true })).toBeVisible();
  await expectAccessible(page);
});

test('GV-02: có buổi: «Việc cần làm» và danh sách buổi hôm nay; buổi quá hạn không vào «Việc cần làm» (R-V2-37)', async ({
  page,
}) => {
  // Buổi phải mang ngày hôm nay để vào danh sách «Hôm nay»; giờ 00:00–00:01 để "đã kết thúc" đúng gần như mọi giờ chạy.
  const base = {
    class_id: 'c',
    subject_name: 'Toán',
    session_date: new Date().toLocaleDateString('en-CA', { timeZone: 'Asia/Ho_Chi_Minh' }),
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
      start_time: '00:00:00',
      end_time: '00:01:00',
      status_code: 'DONE',
      deadline_at: inHours(-2),
    },
    {
      ...base,
      session_id: 'b',
      class_code: 'LSAP',
      session_no: 6,
      start_time: '00:00:00',
      end_time: '00:01:00',
      status_code: 'DA_CHOT',
      deadline_at: inHours(1),
      progress: { attendance_done: 1, attendance_total: 4 },
    },
    {
      ...base,
      session_id: 'c',
      class_code: 'LQUA',
      session_no: 3,
      start_time: '00:00:00',
      end_time: '00:01:00',
      status_code: 'DA_CHOT',
      deadline_at: inHours(-1),
      progress: { attendance_done: 1, attendance_total: 4 },
    },
  ];
  await page.route('**/rest/v1/rpc/teacher_my_sessions*', (route) =>
    route.request().method() === 'OPTIONS'
      ? route.fulfill({ status: 204, headers: cors })
      : route.fulfill({
          status: 200,
          contentType: 'application/json',
          headers: cors,
          body: JSON.stringify({ total: rows.length, rows }),
        }),
  );
  await loginStaff(page, 'gv.cs5');
  await expect(page.getByText(/^Chào .* · (Thứ|Chủ Nhật) .*\d{2}\/\d{2}$/)).toBeVisible();
  const todo = page.getByRole('region', { name: 'Việc cần làm' });
  await expect(todo.getByRole('listitem')).toHaveCount(1);
  // Dòng điểm danh chỉ cần buổi đã bắt đầu (00:00) nên đúng cả khi bài chạy ngay sau nửa đêm, lúc buổi chưa tới 00:01.
  await expect(todo).toContainText('Điểm danh chưa xong');
  await expect(todo).toContainText('Toán · LSAP · Buổi 6');
  await expect(todo).not.toContainText('LQUA');
  await expect(todo.getByRole('link', { name: /LSAP/ })).toHaveAttribute('href', '/gv/buoi/b');
  const today = page.getByRole('region', { name: 'Hôm nay' });
  await expect(today.getByRole('listitem')).toHaveCount(3);
  await expect(today.getByText('Hoàn thành', { exact: true })).toBeVisible();
  await expect(today.getByText('Chốt lịch', { exact: true })).toHaveCount(2);
  await expect(today.getByRole('link', { name: /LSAP/ })).toHaveAttribute('href', '/gv/buoi/b');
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
  await page.route('**/rest/v1/rpc/teacher_my_sessions*', (route) =>
    route.request().method() === 'OPTIONS'
      ? route.fulfill({ status: 204, headers: cors })
      : route.fulfill({
          status: 200,
          contentType: 'application/json',
          headers: cors,
          body: JSON.stringify({ total: 1, rows: [late] }),
        }),
  );
  await loginStaff(page, 'gv.cs5');
  const todo = page.getByRole('region', { name: 'Việc cần làm' });
  await expect(todo.getByText('Còn việc quá hạn')).toBeVisible();
  await expect(todo.getByText('Đã xong hết việc')).toHaveCount(0);
  await expect(todo).not.toContainText('LQUA');
  await expect(todo.getByRole('link', { name: 'Xem buổi còn việc' })).toHaveAttribute(
    'href',
    '/gv/lich?kieu=ds&goc=no',
  );
  await expectAccessible(page);
});

test('Gói 2: buổi đã điểm danh xong mà chưa có nội dung thì Trang chủ có banner «Hoàn tất buổi», bấm mở màn nội dung', async ({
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
  await page.route('**/rest/v1/rpc/teacher_my_sessions*', (route) =>
    route.request().method() === 'OPTIONS'
      ? route.fulfill({ status: 204, headers: cors })
      : route.fulfill({
          status: 200,
          contentType: 'application/json',
          headers: cors,
          body: JSON.stringify({ total: rows.length, rows }),
        }),
  );
  await loginStaff(page, 'gv.cs5');
  // B3 (GV2-04): nhắc là dòng ĐẦU của «Việc cần làm», nút «Nhập nội dung buổi» ngay trên dòng; không còn banner riêng.
  const todo = page.getByRole('region', { name: 'Việc cần làm' });
  const banner = todo
    .getByRole('listitem')
    .filter({ hasText: 'đã điểm danh xong nhưng chưa có nội dung buổi' });
  await expect(banner).toHaveCount(1);
  await expect(todo.getByRole('listitem').first()).toContainText('chưa có nội dung buổi');
  await expect(page.getByRole('status').filter({ hasText: 'chưa có nội dung buổi' })).toHaveCount(
    0,
  );
  await expect(banner).toContainText('Toán · LNOIDUNG · Buổi 7');
  await expect(banner).not.toContainText('LQUA');
  await expectAccessible(page);
  await banner.getByRole('link', { name: 'Nhập nội dung buổi' }).click();
  await expect(page).toHaveURL(/\/gv\/buoi\/nd\/noi-dung$/);
});

test('GV2-04: «Yêu cầu của tôi» chỉ hiện yêu cầu chưa đóng mà mình mở được, bấm sang chi tiết', async ({
  page,
}) => {
  const ticket = (id: string, title: string, status_code: string, can_open: boolean) => ({
    id,
    title,
    status_code,
    can_open,
  });
  const rows = [
    ticket('t1', 'Máy chiếu giả chập chờn', 'DA_XU_LY', true),
    ticket('t2', 'Yêu cầu giả của người khác', 'MOI', false),
    ticket('t3', 'Yêu cầu giả đã đóng', 'DA_DONG', true),
  ];
  await page.route('**/rest/v1/rpc/teacher_class_tickets*', (route) =>
    route.request().method() === 'OPTIONS'
      ? route.fulfill({ status: 204, headers: cors })
      : route.fulfill({
          status: 200,
          contentType: 'application/json',
          headers: cors,
          body: JSON.stringify({ total: rows.length, rows, status_counts: {} }),
        }),
  );
  await loginStaff(page, 'gv.cs5');
  const block = page.getByRole('region', { name: 'Yêu cầu của tôi' });
  await expect(block.getByRole('listitem')).toHaveCount(1);
  await expect(block.getByRole('link', { name: /Máy chiếu giả/ })).toHaveAttribute(
    'href',
    '/gv/ho-tro/t1',
  );
  await expect(block.getByText('Đã xử lý, chờ xác nhận')).toBeVisible();
  await expectAccessible(page);
});

test('GV2-04: khối «Tuần này» hiện số máy chủ trả và dẫn sang Báo cáo', async ({ page }) => {
  const none = { done: 0, on_time: 0, late: 0, unstamped: 0, rate: null };
  await page.route('**/rest/v1/rpc/teacher_week_summary*', (route) =>
    route.request().method() === 'OPTIONS'
      ? route.fulfill({ status: 204, headers: cors })
      : route.fulfill({
          status: 200,
          contentType: 'application/json',
          headers: cors,
          body: JSON.stringify({
            week_start: '2026-11-30',
            week_end: '2026-12-06',
            sessions: { done: 1, total: 15 },
            hours: { done: 1.5, total: 22.5 },
            on_time: {
              this_week: none,
              last_week: { ...none, done: 4, on_time: 3, late: 1, rate: 75 },
            },
          }),
        }),
  );
  await loginStaff(page, 'gv.cs5');
  const week = page.getByRole('region', { name: 'Tuần này' });
  await expect(week).toContainText('1/15');
  await expect(week).toContainText('1,5/22,5');
  await expect(week).toContainText('Tuần trước: 3/4 buổi đúng hạn (75%).');
  await expect(week.getByRole('link', { name: 'Xem báo cáo' })).toHaveAttribute(
    'href',
    '/gv/bao-cao',
  );
  await expectAccessible(page);
});

test('GV2-04: «Học sinh cần chú ý» hiện lý do máy chủ trả, bấm sang hồ sơ học sinh', async ({
  page,
}) => {
  const month = new Date()
    .toLocaleDateString('en-CA', { timeZone: 'Asia/Ho_Chi_Minh' })
    .slice(0, 8);
  await page.route('**/rest/v1/rpc/teacher_report_students*', (route) =>
    route.request().method() === 'OPTIONS'
      ? route.fulfill({ status: 204, headers: cors })
      : route.fulfill({
          status: 200,
          contentType: 'application/json',
          headers: cors,
          body: JSON.stringify({
            month: `${month}01`,
            total: 5,
            rows: [
              {
                student_id: 's1',
                student_code: 'HS-GIA-1',
                full_name: 'Học sinh Giả Một',
                class_id: 'c1',
                class_code: 'LTOAN',
                attention: [{ code: 'VANG_LIEN_TIEP', text: 'Vắng 2 buổi liên tiếp' }],
              },
            ],
          }),
        }),
  );
  await loginStaff(page, 'gv.cs5');
  const block = page.getByRole('region', { name: 'Học sinh cần chú ý' });
  await expect(block).toContainText('Vắng 2 buổi liên tiếp');
  await expect(block.getByRole('link', { name: /Học sinh Giả Một/ })).toHaveAttribute(
    'href',
    '/gv/lop/c1/hoc-sinh/s1',
  );
  await expect(block.getByRole('link', { name: 'Xem tất cả (5)' })).toHaveAttribute(
    'href',
    '/gv/bao-cao?tab=hoc-sinh',
  );
  await expectAccessible(page);
});
