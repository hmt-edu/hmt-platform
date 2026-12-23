// @ts-nocheck
// D-30-08: ảnh các màn cho demo 01/12 trên bản thử nghiệm, tài khoản giả. CHỈ XEM: chỉ mở trang và bấm vào một dòng của danh sách, không bấm nút ghi dữ liệu.
// Chạy: set -a; . ~/VanPhongAI/hmt-ca/.staging-test.env; set +a; node scripts/huong-dan/demo-01-12.mjs
// Ra HD_OUT (mặc định ~/VanPhongAI/hmt-ca/ANH-HUONG-DAN/d-30-08, ngoài repo): <vai>-<màn>.png và bao-cao.json (số dòng, đoạn chữ đầu của mỗi màn).
import { mkdirSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { chromium } from '@playwright/test';

const APP = (process.env.STAGING_URL ?? '').replace(/\/$/, '');
const PW = process.env.STAGING_PASSWORD ?? '';
const SB_URL = process.env.HD_SUPABASE_URL ?? '';
const SB_KEY = process.env.HD_SUPABASE_KEY ?? '';
const OUT = process.env.HD_OUT ?? join(homedir(), 'VanPhongAI/hmt-ca/ANH-HUONG-DAN/d-30-08');
if (!APP.startsWith('https://') || /prod/i.test(APP) || !PW || !SB_URL || !SB_KEY) {
  console.error(
    'Thiếu STAGING_URL (https, bản thử nghiệm), STAGING_PASSWORD, HD_SUPABASE_URL, HD_SUPABASE_KEY.',
  );
  process.exit(1);
}

// Tài khoản thử cùng vai với tài khoản tập của buổi demo (tài khoản tập có mật khẩu riêng, không dùng ở đây). Vận hành đang tạm dùng quyền CSKH.
const VAI = { cskh: 'cskh.cs5', 'van-hanh': 'cskh.cs5', 'dao-tao': 'truongcs.cs5' };
// [tên ảnh, đường dẫn danh sách, đầu đường dẫn bản ghi cần mở (nếu có)]
const MAN = {
  cskh: [
    ['diem-danh', '/crm/diem-danh'],
    ['buoi-hoc', '/crm/buoi-hoc'],
    ['hoc-sinh', '/crm/hoc-sinh', '/crm/hoc-sinh/'],
    ['phu-huynh', '/crm/phu-huynh', '/crm/phu-huynh/'],
    ['ticket', '/crm/ticket', '/crm/ticket/'],
  ],
  'van-hanh': [
    ['buoi-hoc', '/crm/buoi-hoc', '/crm/buoi-hoc/'],
    ['diem-danh', '/crm/diem-danh'],
    ['ticket', '/crm/ticket'],
  ],
  'dao-tao': [
    ['buoi-hoc', '/crm/buoi-hoc'],
    ['buoi-chua-done', '/crm/buoi-chua-done'],
    ['diem-danh', '/crm/diem-danh'],
    ['hoc-sinh', '/crm/hoc-sinh', '/crm/hoc-sinh/'],
    ['ticket', '/crm/ticket'],
  ],
};

const TIM = { 'hoc-sinh': 'HS000009', 'phu-huynh': '0996000101' };

async function phien(account) {
  const r = await fetch(`${SB_URL}/auth/v1/token?grant_type=password`, {
    method: 'POST',
    headers: { apikey: SB_KEY, 'content-type': 'application/json' },
    body: JSON.stringify({ email: `${account}@thu.hoamatoan.invalid`, password: PW }),
  });
  if (!r.ok) throw new Error(`Đăng nhập API ${account}: ${r.status}`);
  return [
    `sb-${new URL(SB_URL).hostname.split('.')[0]}-auth-token`,
    JSON.stringify(await r.json()),
  ];
}

mkdirSync(OUT, { recursive: true });
const baoCao = [];
async function chup(page, ten) {
  await page.waitForTimeout(4500);
  await page.screenshot({ path: join(OUT, `${ten}.png`), fullPage: true });
  const chu = await page
    .locator('main')
    .innerText()
    .catch(() => '');
  const dong = await page.locator('main tbody tr').count();
  baoCao.push({
    ten,
    url: new URL(page.url()).pathname,
    dong,
    chu: chu.replace(/\s+/g, ' ').slice(0, 700),
  });
  console.log('✔', ten, `(${dong} dòng)`);
}

const browser = await chromium.launch();
try {
  for (const [vai, tk] of Object.entries(VAI)) {
    let khoa;
    try {
      khoa = await phien(tk);
    } catch (e) {
      console.log('✘', e.message);
      baoCao.push({ ten: vai, loi: e.message });
      continue;
    }
    const ctx = await browser.newContext({ viewport: { width: 1440, height: 900 } });
    await ctx.addInitScript(([k, v]) => localStorage.setItem(k, v), khoa);
    const page = await ctx.newPage();
    for (const [man, duong, banGhi] of MAN[vai]) {
      await page.goto(APP + duong);
      await chup(page, `${vai}-${man}`);
      if (man === 'diem-danh') {
        // Cửa sổ 1440 phải cuộn ngang mới thấy các cột sau «Vận hành»: chụp thêm ảnh rộng.
        await page.setViewportSize({ width: 1920, height: 900 });
        await chup(page, `${vai}-${man}-rong`);
        await page.setViewportSize({ width: 1440, height: 900 });
      }
      if (man === 'buoi-hoc') {
        // Cột «Nhãn», «Báo cáo lớp» không nằm trong cột mặc định: bật ở nút «Cột» (chỉ đổi hiển thị trên trình duyệt này).
        await page.getByRole('button', { name: 'Cột' }).click();
        for (const cot of ['Nhãn', 'Báo cáo lớp'])
          await page.getByLabel(cot, { exact: true }).check();
        await page.keyboard.press('Escape');
        await chup(page, `${vai}-${man}-co-cot-nhan`);
      }
      if (!banGhi) continue;
      // Mở em (và phụ huynh) giả ở CS5 có buổi học hôm nay, không lấy dòng đầu bất kỳ.
      if (TIM[man]) {
        await page.locator('main input[placeholder^="Tìm"]').first().fill(TIM[man]);
        await page.waitForTimeout(3000);
      }
      // Trang bản ghi cuộn bên trong khung nên dùng cửa sổ cao để ảnh đủ nội dung. Danh sách ticket không có liên kết: bấm vào dòng.
      const link = page.locator(`main a[href^="${banGhi}"]:not([href$="/moi"])`).first();
      const dich =
        (await link.count()) > 0 ? link : page.locator('main tbody tr td:nth-child(2)').first();
      if ((await dich.count()) === 0) {
        baoCao.push({ ten: `${vai}-${man}-ban-ghi`, loi: 'Danh sách không có dòng để mở' });
        continue;
      }
      await dich.click();
      await page.setViewportSize({ width: 1440, height: 1800 });
      await chup(page, `${vai}-${man}-ban-ghi`);
      await page.setViewportSize({ width: 1440, height: 900 });
    }
    await ctx.close();
  }
} finally {
  await browser.close();
  writeFileSync(join(OUT, 'bao-cao.json'), JSON.stringify(baoCao, null, 1));
}
