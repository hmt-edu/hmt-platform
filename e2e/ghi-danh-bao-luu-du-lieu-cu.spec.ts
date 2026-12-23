// Mig 1012 (Tester 06:13, Chat 06:16): ghi danh Bảo lưu theo dữ liệu cũ (mig 990) mở hồ sơ được sau khi người dùng không còn đọc thẳng cột
// mã cũ (legacy_ref). Trước đây giao diện lọc thẳng `legacy_ref is not null` trên app.enrollment; nay hỏi app.enrollment_legacy_hold_from.
// Máy tính (màn Đào tạo chỉ có bản máy tính). Dữ liệu giả dựng bằng ghi-danh-seed.ts; mã cũ, ngày giả.
import { expect, test } from '@playwright/test';
import pg from 'pg';
import { PASSWORD, enterAs } from './helpers';
import { DB_URL } from './bao-gia-seed';
import { seedGhiDanh, type GhiDanhSeed } from './ghi-danh-seed';

test.skip(!PASSWORD || !DB_URL, 'Cần SEED_PASSWORD và DB_URL (dựng ghi danh giả).');
// eslint-disable-next-line no-empty-pattern
test.beforeEach(({}, testInfo) => {
  test.skip(testInfo.project.name === 'dien-thoai', 'Màn Đào tạo chỉ có bản máy tính.');
});

let seed: GhiDanhSeed;
// eslint-disable-next-line no-empty-pattern
test.beforeAll(async ({}, testInfo) => {
  seed = await seedGhiDanh(testInfo.project.name);
  // Ghi danh Chờ xếp lớp của bộ giả đổi thành Bảo lưu theo dữ liệu cũ: có mã cũ, ngày bắt đầu cũ, chưa có bản ghi bảo lưu.
  const db = new pg.Client({ connectionString: DB_URL });
  await db.connect();
  try {
    await db.query('begin');
    await db.query(`select set_config('hmt.migration', 'on', true)`);
    await db.query(
      `update app.enrollment set status_code = 'BAO_LUU', legacy_ref = $2, legacy_hold_from = date '2026-11-02' where id = $1::uuid`,
      [seed.waiting.id, `E2E-${seed.tag}|Em gia|2014-01-01#DAI`],
    );
    await db.query('commit');
  } finally {
    await db.end();
  }
});

test('GD-02: mở hồ sơ ghi danh Bảo lưu dữ liệu cũ, thấy ngày bắt đầu cũ (không lỗi đọc mã cũ)', async ({
  page,
}) => {
  await enterAs(page, 'cskh.cs5');
  await page.goto(`/crm/ghi-danh/${seed.waiting.id}`);
  await expect(
    page.getByRole('heading', { level: 1, name: new RegExp(`^${seed.waiting.code} · `) }),
  ).toBeVisible();
  await expect(
    page
      .getByText('Bảo lưu (dữ liệu cũ) từ 02/11/2026 · chưa có ngày học lại', { exact: false })
      .first(),
  ).toBeVisible();
});
