// QT-18 «Nạp cả bộ» (KHO 3.6c, mig 816): một file xlsx nhiều tab GIẢ, nạp theo thứ tự cố định, dòng sai không chặn, đối soát.
// Không có tab Người dùng (Edge Function import-users không chạy ở môi trường kiểm thử).
import { readFileSync } from 'node:fs';
import { expect, test } from '@playwright/test';
import pg from 'pg';
import { DB_URL } from './bao-gia-seed';
import { DOMAIN, PASSWORD, enterAsAdmin, expectAccessible } from './helpers';
import { fakeXlsx } from './xlsx-gia';

test.skip(!PASSWORD, 'Cần SEED_PASSWORD.');
test.describe.configure({ mode: 'serial' });

// eslint-disable-next-line no-empty-pattern
test.beforeEach(({}, testInfo) => {
  test.skip(testInfo.project.name === 'dien-thoai', 'Màn Quản trị chỉ có bản máy tính.');
});

const stamp = Date.now().toString().slice(-7);

async function sql(text: string, params: unknown[] = []): Promise<void> {
  const db = new pg.Client({ connectionString: DB_URL });
  await db.connect();
  try {
    await db.query(text, params);
  } finally {
    await db.end();
  }
}

// Nạp Ghi danh cần phân hệ Vận hành lớp bật ở cơ sở (như bài nhap-du-lieu.spec.ts).
const enableClassOps = () =>
  sql(`insert into app.feature_flag (module_code, branch_id, enabled)
       select 'VAN_HANH_LOP', id, true from app.branch where code = 'CS5'
       on conflict (module_code, branch_id) do update set enabled = true`);

const file = () =>
  fakeXlsx([
    { name: '0_DOC_TRUOC', rows: [['Dữ liệu giả']] },
    {
      name: '04_GHIDANH',
      rows: [
        [
          'hoc_sinh_ma_cu',
          'ma_lop_cu',
          'tinh_trang_moi',
          'ngay_vao_lop',
          'thoi_luong_buoi',
          'gio_du_kien',
          'gio_da_hoc',
          'gio_con_lai',
          'hoc_phi_con_du_dong',
        ],
        // Cột bắt buộc từ #1220: một dòng 0, một dòng số dương (cả hai Hoãn vì học sinh không có trong file).
        [
          `HSKHONGCO${stamp}`,
          `LOPKHONGCO${stamp}`,
          'Đang học',
          '2026-11-17',
          '2.5',
          '50',
          '20',
          '30',
          '0',
        ],
        [
          `HSKHONGCO${stamp}B`,
          `LOPKHONGCO${stamp}`,
          'Đang học',
          '2026-11-17',
          '2.5',
          '50',
          '20',
          '30',
          '1500000',
        ],
      ],
    },
    {
      name: '01_PHUHUYNH',
      rows: [
        ['ma_cu', 'ho_ten', 'sdt', 'sdt_2', 'ho_ten_2', 'dia_chi', 'co_so'],
        [`CABO${stamp}A`, 'Chị Cả Bộ Một', `08${stamp}1`, '', '', '', 'CS5'],
        [`CABO${stamp}B`, 'Chị Cả Bộ Hai', `08${stamp}2`, '', '', '', 'CS5'],
        [`CABO${stamp}C`, 'Chị Cả Bộ Ba', `08${stamp}2`, '', '', '', 'CS5'],
        [`CABO${stamp}D`, 'Chị Cả Bộ Bốn', '081', '', '', '', 'CS5'],
      ],
    },
    {
      name: 'DOI_SOAT',
      rows: [
        ['co_so', 'chi_so', 'gia_tri', 'don_vi'],
        ['CS5', 'so_phu_huynh', '2', 'ban_ghi'],
        ['CS5', 'so_hoc_sinh', '1', 'gio'],
      ],
    },
  ]);

test('Nạp cả bộ: tab theo thứ tự nạp, xem trước theo tab, nạp tất cả, kết quả, đối soát, tải danh sách cần sửa', async ({
  page,
}) => {
  await enableClassOps();
  await enterAsAdmin(page, 'quantri.cs5');
  await page.goto('/crm/quan-tri/nhap-du-lieu');
  await page.getByRole('button', { name: 'Nạp cả bộ (file xlsx)' }).click();
  const dialog = page.getByRole('dialog', { name: 'Nạp cả bộ (file xlsx)' });
  await expect(dialog.getByRole('list', { name: 'Các bước' }).getByRole('listitem')).toHaveText([
    /Chọn file/,
    /Xem trước/,
    /Đang nạp/,
    /Kết quả/,
  ]);
  await expect(dialog.getByRole('button', { name: 'Xem trước' })).toBeDisabled();
  // File không phải xlsx bị từ chối.
  await dialog.getByLabel('Chọn file xlsx').setInputFiles({
    name: 'ca-bo.csv',
    mimeType: 'text/csv',
    buffer: Buffer.from('a,b', 'utf8'),
  });
  await expect(dialog.getByText('Chỉ nhận file Excel .xlsx (một file nhiều tab).')).toBeVisible();

  const name = `ca-bo-${stamp}.xlsx`;
  await dialog.getByLabel('Chọn file xlsx').setInputFiles({
    name,
    mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    buffer: file(),
  });
  await expect(dialog.getByText(`${name} · Cơ sở: CS5`)).toBeVisible();
  // Tab theo đúng thứ tự nạp (Phụ huynh trước Ghi danh dù trong file đứng sau); tab lạ ghi Bỏ qua.
  const tabs = dialog.getByRole('table', { name: 'Các tab của file' });
  await expect(tabs.getByRole('row').nth(1)).toContainText('01_PHUHUYNH');
  await expect(tabs.getByRole('row').nth(1)).toContainText('Nhận');
  await expect(tabs.getByRole('row').nth(2)).toContainText('04_GHIDANH');
  await expect(tabs.getByRole('row', { name: /0_DOC_TRUOC/ })).toContainText('Bỏ qua');
  await expectAccessible(page);

  await dialog.getByRole('button', { name: 'Xem trước' }).click();
  const preview = dialog.getByRole('table', { name: 'Xem trước theo tab' });
  await expect(preview.getByRole('row', { name: /Phụ huynh/ })).toBeVisible({ timeout: 20_000 });
  await expect(dialog.getByRole('button', { name: 'Phụ huynh: 2 dòng hợp lệ' })).toBeVisible();
  await expect(dialog.getByRole('button', { name: 'Phụ huynh: 1 dòng lỗi' })).toBeVisible();
  await expect(dialog.getByRole('button', { name: 'Ghi danh: 2 dòng hoãn' })).toBeVisible();
  await dialog.getByRole('button', { name: 'Phụ huynh: 1 dòng lỗi' }).click();
  await expect(dialog.getByRole('table', { name: 'Các dòng' }).getByRole('row')).toHaveCount(2);
  // Không in họ tên, SĐT, mã cũ.
  await expect(dialog.getByText('Chị Cả Bộ')).toHaveCount(0);
  await expect(dialog.getByText(`CABO${stamp}`)).toHaveCount(0);
  await expect(dialog.getByText(`08${stamp}`)).toHaveCount(0);
  await expect(dialog.getByRole('button', { name: 'Đổi file' })).toBeVisible();

  await dialog.getByRole('button', { name: 'Nạp tất cả' }).click();
  const report = dialog.getByRole('table', { name: 'Kết quả theo tab' });
  await expect(report).toBeVisible({ timeout: 30_000 });
  await expect(report.getByRole('row', { name: /Phụ huynh/ })).toContainText('4');
  await expect(dialog.getByText(/Cơ sở chưa nên dùng chính thức/)).toBeVisible();
  const rec = dialog.getByRole('table', { name: 'Đối soát CS5' });
  await expect(rec.getByRole('row', { name: /Số phụ huynh/ })).toBeVisible();
  await expect(rec.getByRole('row', { name: /Số học sinh/ })).toContainText('Dòng đối soát sai');

  const download = page.waitForEvent('download');
  await dialog.getByRole('button', { name: 'Tải danh sách cần sửa (3)' }).click();
  const text = readFileSync(await (await download).path(), 'utf8');
  expect(text).toContain('tab,dong,ket_qua,ly_do');
  expect(text).toContain(`01_PHUHUYNH,5,Lỗi`);
  expect(text).toContain('04_GHIDANH,2,Hoãn');
  expect(text).toContain('04_GHIDANH,3,Hoãn');
  await dialog.getByRole('button', { name: 'Xong' }).click();
  // Lần nạp đã đóng: không còn thẻ «lần nạp chưa xong» của file này.
  await expect(page.getByText(name)).toHaveCount(0);
});

test('Lần nạp dở: thẻ «Tiếp tục» ghi file và chỗ dừng, bấm thì nhắc chọn lại đúng file', async ({
  page,
}) => {
  const name = `dang-do-${stamp}.xlsx`;
  await sql(
    `insert into app.import_run (importer_id, file_name, totals, progress)
     values ((select id from auth.users where email = $1), $2,
             '{"PHU_HUYNH": 3, "GHI_DANH": 7}'::jsonb, '{"PHU_HUYNH": {"done": 3}}'::jsonb)`,
    [`quantri.cs5@${DOMAIN}`, name],
  );
  try {
    await enterAsAdmin(page, 'quantri.cs5');
    await page.goto('/crm/quan-tri/nhap-du-lieu');
    const card = page.getByText(`Có một lần nạp chưa xong (file ${name}`);
    await expect(card).toContainText('dừng ở Ghi danh lô 1/');
    await page
      .getByRole('status')
      .filter({ hasText: name })
      .getByRole('button', { name: 'Tiếp tục' })
      .click();
    const dialog = page.getByRole('dialog', { name: 'Nạp cả bộ (file xlsx)' });
    await expect(dialog.getByText(`Chọn lại đúng file ${name} để nạp nốt`)).toBeVisible();
  } finally {
    await sql(
      `update app.import_run set status = 'XONG', finished_at = now() where file_name = $1`,
      [name],
    );
  }
});
