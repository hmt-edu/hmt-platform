// GV2-07 Báo cáo của tôi (cổng giáo viên, thay GV-16 Giờ dạy của tôi). Dữ liệu giả dựng bằng gv-diem-danh-seed.ts: buổi Đã chốt hôm nay của giáo viên riêng của bài được đặt Done kèm dấu Trễ hạn 2,5 giờ
// (sửa thẳng cột, chỉ để dựng dữ liệu). Chạy cả máy tính và iPhone. Chỉ buổi của chính mình (R-GV-08).
import { expect, test } from '@playwright/test';
import pg from 'pg';
import { DB_URL } from './bao-gia-seed';
import { PASSWORD, expectAccessible, isPhone, loginStaff, pickOption } from './helpers';
import { seedAttendance, type AttendanceSeed } from './gv-diem-danh-seed';
import { donBuoiCuCuaBai, nguoiDayBai } from './nguoi-day-bai';

test.skip(!PASSWORD, 'Cần SEED_PASSWORD.');
test.describe.configure({ mode: 'serial' });

let seed: AttendanceSeed;
// eslint-disable-next-line no-empty-pattern
test.beforeAll(async ({}, testInfo) => {
  await donBuoiCuCuaBai();
  seed = await seedAttendance(testInfo.project.name);
  const db = new pg.Client({ connectionString: DB_URL });
  await db.connect();
  try {
    await db.query(
      `update app.class_session set status_code = 'DONE', completion_stamped_at = now(), completion_late = true, completion_late_hours = 2.5
        where id = $1`,
      [seed.chot],
    );
  } finally {
    await db.end();
  }
});

test('GV2-07: Báo cáo năm tab; buổi Hoàn thành trễ 2,5 giờ hiện ở Đúng hạn; đổi tháng; mở từ menu «Báo cáo»', async ({
  page,
}) => {
  await loginStaff(page, nguoiDayBai('gv'));
  await expect(page).toHaveURL(/\/gv$/);
  const menu = isPhone(page) ? 'Thanh điều hướng Cổng giáo viên' : 'Menu Cổng giáo viên';
  await page.getByRole('navigation', { name: menu }).getByRole('link', { name: 'Báo cáo' }).click();
  await expect(page).toHaveURL(/\/gv\/bao-cao$/);
  await expect(page.getByRole('heading', { level: 1, name: 'Báo cáo' })).toBeVisible();
  for (const name of ['Xuất Excel', 'Xuất PDF'])
    await expect(page.getByRole('button', { name, exact: true })).toBeVisible();
  await expect(page.getByText(/^Dữ liệu đến /)).toBeVisible();
  const tabs = page.getByRole('tablist', { name: 'Báo cáo' });
  for (const name of ['Giờ dạy', 'Đúng hạn', 'Lớp học', 'Học sinh', 'Xuất báo cáo'])
    await expect(tabs.getByRole('tab', { name, exact: true })).toBeVisible();
  // Giờ dạy: giờ tính lương chỉ từ buổi Done, bảng theo lớp.
  const hours = page.getByRole('region', { name: 'Tóm tắt giờ dạy' });
  await expect(hours.getByText('Giờ dạy tính lương (Hoàn thành)', { exact: true })).toBeVisible();
  await expect(
    page.getByRole('region', { name: 'Giờ dạy theo lớp (buổi Hoàn thành)' }),
  ).toBeVisible();
  await expect(page.getByText(/thù lao và tiền không hiển thị cho giáo viên/)).toBeVisible();
  await expectAccessible(page);
  // Đúng hạn: buổi trễ 2,5 giờ nằm ở bảng buổi trễ, có link mở buổi.
  await tabs.getByRole('tab', { name: 'Đúng hạn', exact: true }).click();
  await expect(page).toHaveURL(/tab=dung-han/);
  await expect(page.getByRole('region', { name: 'Đúng hạn theo từng khâu' })).toBeVisible();
  const late = page.getByRole('region', { name: 'Buổi trễ hạn trong tháng' });
  await expect(late.getByText('Trễ 2 giờ 30').first()).toBeVisible();
  await expect(late.locator(`a[href="/gv/buoi/${seed.chot}"]`)).toBeVisible();
  await expectAccessible(page);
  // Lớp học, Học sinh, Xuất báo cáo mở được, không lỗi.
  await tabs.getByRole('tab', { name: 'Lớp học', exact: true }).click();
  await expect(page.getByRole('region', { name: 'Kết quả theo lớp' })).toBeVisible();
  await tabs.getByRole('tab', { name: 'Học sinh', exact: true }).click();
  await expect(page.getByText(/Ngưỡng «cần chú ý»/)).toBeVisible();
  await tabs.getByRole('tab', { name: 'Xuất báo cáo', exact: true }).click();
  await expect(
    page.getByRole('region', { name: 'Tóm tắt xuất báo cáo' }).getByText('Báo cáo lớp đã xuất'),
  ).toBeVisible();
  await expect(page.getByText(/gửi PH|Xuất PH/)).toHaveCount(0);
  await expectAccessible(page);
  // Đổi tháng: nhãn tháng đổi, Tháng này quay lại đúng tháng cũ.
  const month = page.getByRole('combobox', { name: 'Tháng', exact: true });
  const before = (await month.textContent()) ?? '';
  const [m, y] = before.replace('Tháng ', '').split('/').map(Number);
  const prev = new Date(Date.UTC(y ?? 0, (m ?? 1) - 2, 1));
  const prevText = `Tháng ${String(prev.getUTCMonth() + 1).padStart(2, '0')}/${prev.getUTCFullYear()}`;
  await pickOption(page, month, prevText);
  await expect(month).not.toHaveText(before);
  await pickOption(page, month, before);
  await expect(month).toHaveText(before);
});

test('B-30-36: tab Lớp học có thẻ «Lớp cần chú ý» với câu ngưỡng từ tham số; máy tính và điện thoại cùng chữ', async ({
  page,
}) => {
  await loginStaff(page, nguoiDayBai('gv'));
  // loginStaff chỉ gửi form: chờ vào cổng rồi mới mở trang, kẻo goto cắt ngang lúc đang đăng nhập.
  await expect(page).toHaveURL(/\/gv$/);
  await page.goto('/gv/bao-cao?tab=lop-hoc');
  await expect(page.getByRole('region', { name: 'Kết quả theo lớp' })).toBeVisible();
  const tile = page.getByRole('region', { name: 'Lớp cần chú ý' });
  await expect(tile).toBeVisible();
  // Ngưỡng do máy chủ trả (QT-09), không kiểm số cụ thể để Admin đổi tham số không làm hỏng bài.
  await expect(
    tile.getByText(
      /^Lớp có chuyên cần dưới [\d,]+% hoặc làm BTVN dưới [\d,]+% trong tháng\. Ngưỡng do Admin đặt\.$/,
    ),
  ).toBeVisible();
  // Có lớp thì liệt kê lớp kèm lý do; không có thì câu rỗng rõ ràng.
  const count = Number(await tile.locator('p.text-h3').textContent());
  if (count === 0) await expect(tile.getByText('Không có lớp nào dưới ngưỡng.')).toBeVisible();
  else await expect(tile.getByRole('listitem')).toHaveCount(count);
  // R-GV-13: không có SĐT, phụ huynh, tiền.
  await expect(tile.getByText(/phụ huynh|SĐT|₫/i)).toHaveCount(0);
  await expectAccessible(page);
});
