// GV-05 Điểm danh (cổng giáo viên). Dữ liệu giả dựng bằng gv-diem-danh-seed.ts. Điện thoại và máy tính cùng một luồng.
import { expect, test } from '@playwright/test';
import { PASSWORD, expectAccessible, isPhone, loginStaff, pickOption } from './helpers';
import type { Page } from '@playwright/test';
import {
  markAsAssistant,
  seedAttendance,
  seedEmptySession,
  type AttendanceSeed,
} from './gv-diem-danh-seed';
import { donBuoiCuCuaBai, nguoiDayBai } from './nguoi-day-bai';

test.skip(!PASSWORD, 'Cần SEED_PASSWORD.');
test.describe.configure({ mode: 'serial' });

let seed: AttendanceSeed;
// eslint-disable-next-line no-empty-pattern
test.beforeAll(async ({}, testInfo) => {
  await donBuoiCuCuaBai();
  seed = await seedAttendance(testInfo.project.name);
});

const open = (id: string) => `/gv/buoi/${id}/diem-danh`;

// Đăng nhập giáo viên và chờ vào xong cổng rồi mới mở địa chỉ khác (mở sớm thì phiên chưa kịp lưu, bị đưa về trang đăng nhập).
async function enterTeacher(page: Page, sessionId: string) {
  await loginStaff(page, nguoiDayBai('gv'));
  await expect(page).toHaveURL(/\/gv$/);
  await page.goto(open(sessionId));
}

test('GV-05: Cả lớp có mặt thì tự lưu ngay; tải lại vẫn còn (Chat 09/12 00:45)', async ({
  page,
}, testInfo) => {
  await enterTeacher(page, seed.chot);
  await expect(page.getByRole('heading', { level: 1, name: 'Điểm danh' })).toBeVisible();
  // C-27-27: điện thoại, trang có thanh «Lưu» dính đáy thì đệm cuối trang đủ cho thanh và thanh điều hướng.
  if (testInfo.project.name === 'dien-thoai')
    await expect(page.getByRole('main')).toHaveCSS('padding-bottom', '144px');
  await expect(page.getByText('Đã điểm danh 0/3')).toBeVisible();
  // Artifact S05 (Ra soát 03:48 15/12): chưa đủ cả lớp thì «Tiếp theo» khoá, không phải liên kết.
  await expect(page.getByRole('button', { name: 'Tiếp theo: Ghi nội dung buổi' })).toHaveAttribute(
    'aria-disabled',
    'true',
  );
  await expect(page.getByRole('link', { name: 'Tiếp theo: Ghi nội dung buổi' })).toHaveCount(0);
  // Artifact 18ef (Chat 10:10 18/12): chân có «Lưu nháp», không «Quay lại».
  await expect(page.getByRole('button', { name: 'Lưu nháp' })).toBeVisible();
  await expect(page.getByRole('link', { name: /Quay lại/ })).toHaveCount(0);
  await expectAccessible(page);
  await page.getByRole('button', { name: /Tick nhanh: có mặt cả lớp/ }).click();
  await page.getByRole('alertdialog').getByRole('button', { name: 'Đồng ý' }).click();
  await expect(page.getByText('Đã điểm danh 3/3')).toBeVisible();
  await expect(page.getByRole('button', { name: 'Lưu điểm danh' })).toHaveCount(0);
  await expect(page.getByTitle(/^Đã lưu \d{2}:\d{2}$/)).toBeVisible();
  await page.reload();
  await expect(page.getByText('Đã điểm danh 3/3')).toBeVisible();
  // RS-511 L11: thanh nút bám đáy khung dù danh sách ngắn, ở cả màn rộng.
  if (isPhone(page)) return;
  const next = page.getByRole('link', { name: 'Tiếp theo: Ghi nội dung buổi' });
  for (const width of [1440, 1800, 2150]) {
    await page.setViewportSize({ width, height: 900 });
    const box = (await next.boundingBox())!;
    expect(900 - (box.y + box.height), `${width}: đáy`).toBeLessThanOrEqual(16);
  }
});

test('GV-05: đổi em đã chấm nhận xét sang Vắng thì hỏi trước; chọn giữ thì không đổi', async ({
  page,
}) => {
  await enterTeacher(page, seed.chot);
  const group = page.getByRole('radiogroup', { name: `Trạng thái của ${seed.names[0]}` });
  await group.getByRole('radio', { name: 'Vắng có phép' }).click();
  const title = `Đổi ${seed.names[0]} sang Vắng có phép?`;
  const dialog = page.getByRole('alertdialog', { name: title });
  await expect(dialog).toContainText('Điểm danh hiện tại');
  await expect(dialog).toContainText('không tính vào báo cáo và điểm trung bình');
  await dialog.getByRole('button', { name: /^Giữ (Có mặt|Đi muộn)$/ }).click();
  await expect(group.getByRole('radio', { name: 'Vắng có phép' })).not.toBeChecked();
  await group.getByRole('radio', { name: 'Vắng có phép' }).click();
  await page
    .getByRole('alertdialog', { name: title })
    .getByRole('button', { name: 'Đổi sang Vắng có phép' })
    .click();
  await expect(group.getByRole('radio', { name: 'Vắng có phép' })).toBeChecked();
  // Em chưa có điểm đổi sang Vắng thì không hỏi.
  const other = page.getByRole('radiogroup', { name: `Trạng thái của ${seed.names[1]}` });
  await other.getByRole('radio', { name: 'Vắng không phép' }).click();
  await expect(other.getByRole('radio', { name: 'Vắng không phép' })).toBeChecked();
  await expect(page.getByRole('alertdialog')).toHaveCount(0);
});

test('GV-05: tự lưu: bấm trạng thái là lưu, rời màn không hỏi lại', async ({ page }) => {
  await enterTeacher(page, seed.chot);
  await page
    .getByRole('radiogroup', { name: `Trạng thái của ${seed.names[2]}` })
    .getByRole('radio', { name: 'Đi muộn' })
    .click();
  await expect(page.getByTitle(/^Đã lưu \d{2}:\d{2}$/)).toBeVisible();
  const menu = isPhone(page) ? 'Thanh điều hướng Cổng giáo viên' : 'Menu Cổng giáo viên';
  await page
    .getByRole('navigation', { name: menu })
    .getByRole('link', { name: /^Lịch dạy/ })
    .click();
  await expect(page.getByRole('alertdialog')).toHaveCount(0);
  await expect(page).not.toHaveURL(new RegExp(`${seed.chot}/diem-danh$`));
});

test('GV-05: hai người cùng sửa một ô thì hỏi Giữ của tôi hoặc Lấy của người kia (R-GV-09)', async ({
  page,
}) => {
  await enterTeacher(page, seed.chot);
  const group = page.getByRole('radiogroup', { name: `Trạng thái của ${seed.names[2]}` });
  // Trợ giảng vừa sửa ô này (giả bằng cơ sở dữ liệu) trong lúc giáo viên đang mở màn; giáo viên bấm thì tự lưu và vướng.
  // Chờ màn tải xong bảng điểm danh rồi mới giả trợ giảng sửa: tải sau lúc sửa thì màn đã thấy bản mới, không còn xung đột.
  await expect(group.getByRole('radio', { name: 'Đi muộn' })).toBeChecked();
  // Khác giá trị đang có (Đi muộn, bài trước đã tự lưu) thì mới là người khác vừa sửa.
  await markAsAssistant(seed.chot, seed.names[2], 'CO_MAT');
  await group.getByRole('radio', { name: 'Vắng không phép' }).click();
  const dialog = page.getByRole('dialog', { name: /^Có ô vừa được .* sửa$/ });
  await expect(dialog).toBeVisible();
  await expect(dialog).toContainText(seed.names[2]);
  await dialog.getByRole('button', { name: 'Giữ của tôi' }).click();
  await expect(dialog).toBeHidden();
  await page.reload();
  await expect(
    page
      .getByRole('radiogroup', { name: `Trạng thái của ${seed.names[2]}` })
      .getByRole('radio', { name: 'Vắng không phép' }),
  ).toBeChecked();
});

test('GV-05: chọn lý do vắng là lưu; «Khác» cần ghi chú; về Có mặt thì bỏ lý do, giữ ghi chú (R-DD-08)', async ({
  page,
}) => {
  const name = seed.names[1];
  await enterTeacher(page, seed.chot);
  const status = page.getByRole('radiogroup', { name: `Trạng thái của ${name}` });
  const reason = page.getByRole('combobox', { name: `Lý do của ${name}` });
  const note = page.getByLabel(`Ghi chú của ${name}`);
  await status.getByRole('radio', { name: 'Vắng có phép' }).click();
  // Chờ máy chủ ghi xong rồi mới tải lại: tải lại sớm thì huỷ mất lần lưu.
  const saved = page.waitForResponse((r) => r.url().includes('/rpc/set_attendance_teacher_note'));
  await pickOption(page, reason, 'Ốm');
  expect((await saved).ok()).toBe(true);
  await expect(note).toBeVisible();
  await page.reload();
  await expect(reason).toContainText('Ốm');

  await pickOption(page, reason, 'Khác');
  await expect(page.getByText('Cần ghi chú để lưu lý do này')).toBeVisible();
  await note.fill('Đi thi đấu');
  await expect(page.getByText('Cần ghi chú để lưu lý do này')).toHaveCount(0);
  const both = page.waitForResponse((r) => r.url().includes('/rpc/set_attendance_teacher_note'));
  await note.blur();
  expect((await both).ok()).toBe(true);
  await page.reload();
  await expect(reason).toContainText('Khác');
  await expect(note).toHaveValue('Đi thi đấu');
  await expectAccessible(page);

  await status.getByRole('radio', { name: 'Có mặt' }).click();
  await expect(reason).toHaveCount(0);
  await expect(page.getByTitle(/^Đã lưu \d{2}:\d{2}$/)).toBeVisible();
  await status.getByRole('radio', { name: 'Vắng có phép' }).click();
  await expect(reason).toContainText('Chọn lý do');
  await expect(note).toHaveValue('Đi thi đấu');
});

test('GV-05: buổi chưa chốt lịch; buổi của người khác không xem được', async ({ page }) => {
  await enterTeacher(page, seed.nhap);
  await expect(page.getByText('Buổi chưa chốt lịch.')).toBeVisible();
  await expect(page.getByText('Chưa có danh sách để điểm danh')).toBeVisible();
  await page.goto(open(seed.khac));
  await expect(page.getByText('Bạn không xem được buổi này')).toBeVisible();
  await expect(page.getByRole('link', { name: 'Về Trang chủ' })).toBeVisible();
});

test('GV-05: buổi đã chốt lịch mà lớp chưa có học sinh ghi danh thì báo, ẩn Tick nhanh, khoá Tiếp theo; S07, S09 cùng khuôn (anh Trường 09:14, Chat 10:26 15/12)', async ({
  page,
}) => {
  const empty = await seedEmptySession(seed.chot);
  await enterTeacher(page, empty);
  await expect(page.getByRole('heading', { name: 'Lớp chưa có học sinh ghi danh' })).toBeVisible();
  await expect(page.getByText('Liên hệ Vận hành để thêm học sinh vào lớp.')).toBeVisible();
  // Chat 12:18: không còn bốn ô «0 / 0 học sinh».
  await expect(page.getByText(/\/ 0 học sinh/)).toHaveCount(0);
  await expect(page.getByRole('button', { name: /^Tick nhanh/ })).toHaveCount(0);
  const next = page.getByRole('button', { name: 'Tiếp theo: Ghi nội dung buổi' });
  await expect(next).toHaveAttribute('aria-disabled', 'true');
  await expect(next).toHaveAttribute('title', 'Lớp chưa có học sinh ghi danh');
  await expect(page.getByRole('link', { name: 'Tiếp theo: Ghi nội dung buổi' })).toHaveCount(0);
  await expectAccessible(page);
  // Chat 10:26: Nhận xét (S07) và Chấm BTVN (S09) cùng khuôn, khoá «Đánh dấu đã xong»; S09 không còn chip «Đã chấm 0/0» xanh;
  // không còn nút chuyển em trên điện thoại.
  for (const step of ['cham-nhan-xet', 'cham-btvn']) {
    await page.goto(`/gv/buoi/${empty}/${step}`);
    await expect(
      page.getByRole('heading', { name: 'Lớp chưa có học sinh ghi danh' }),
    ).toBeVisible();
    await expect(page.getByRole('button', { name: 'Đánh dấu đã xong' })).toHaveAttribute(
      'aria-disabled',
      'true',
    );
    await expect(page.getByText(/^Đã chấm 0\/0$/)).toHaveCount(0);
    await expect(page.getByRole('button', { name: /Em trước|Em sau/ })).toHaveCount(0);
    if (step === 'cham-nhan-xet') {
      // Chat 18:12: S07 «Xuất báo cáo lớp» (menu ⌄ ở chân theo artifact) khoá như «Đánh dấu đã xong», ghi câu báo HMT_BUOI_KHONG_CO_HOC_SINH.
      await page.getByRole('button', { name: 'Thêm thao tác' }).click();
      const report = page.getByRole('menuitem', { name: /Xuất báo cáo lớp/ });
      await expect(report).toHaveAttribute('aria-disabled', 'true');
      await expect(report).toContainText(
        'Buổi không có học sinh nào nên không có báo cáo lớp để xuất.',
      );
      await page.keyboard.press('Escape');
      // Chat 23:22: «Kiểm và hoàn tất» khoá cùng khuôn (chỉ hiện khi buổi Đã chốt và đã hết giờ).
      const finish = page.getByRole('button', { name: 'Kiểm và hoàn tất' });
      if ((await finish.count()) > 0) {
        await expect(finish).toHaveAttribute('aria-disabled', 'true');
        await expect(finish).toHaveAttribute(
          'title',
          'Buổi không có học sinh nào nên không có báo cáo lớp để xuất.',
        );
      }
    }
  }
});

test('GV-05: buổi đã chốt mà mọi em bị loại vì hết giờ thì nói có chuyện gì, vì sao kèm số em, giờ làm gì; khoá Tiếp theo (Chat 09:48, mig 884)', async ({
  page,
}) => {
  const empty = await seedEmptySession(seed.chot, true);
  await enterTeacher(page, empty);
  await expect(
    page.getByRole('heading', { name: 'Không có học sinh nào điểm danh được cho buổi này' }),
  ).toBeVisible();
  await expect(page.getByText('3 học sinh đã hết giờ học.')).toBeVisible();
  await expect(
    page.getByText('Buổi này cần Vận hành xử lý: huỷ buổi và xếp học lại. Liên hệ Vận hành cơ sở.'),
  ).toBeVisible();
  await expect(page.getByText('Lớp chưa có học sinh ghi danh')).toHaveCount(0);
  await expect(page.getByRole('button', { name: /^Tick nhanh/ })).toHaveCount(0);
  const next = page.getByRole('button', { name: 'Tiếp theo: Ghi nội dung buổi' });
  await expect(next).toHaveAttribute('aria-disabled', 'true');
  await expect(next).toHaveAttribute('title', 'Không có học sinh nào điểm danh được cho buổi này');
  await expectAccessible(page);
  // Chat 10:26: Nhận xét (S07) và Chấm BTVN (S09) cùng khuôn và cùng số em bị loại, khoá «Đánh dấu đã xong».
  for (const step of ['cham-nhan-xet', 'cham-btvn']) {
    await page.goto(`/gv/buoi/${empty}/${step}`);
    await expect(
      page.getByRole('heading', { name: 'Không có học sinh nào điểm danh được cho buổi này' }),
    ).toBeVisible();
    await expect(page.getByText('3 học sinh đã hết giờ học.')).toBeVisible();
    await expect(page.getByRole('button', { name: 'Đánh dấu đã xong' })).toHaveAttribute(
      'aria-disabled',
      'true',
    );
    await expect(page.getByText(/^Đã chấm 0\/0$/)).toHaveCount(0);
  }
});
