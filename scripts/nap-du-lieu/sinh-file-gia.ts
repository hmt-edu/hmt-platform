#!/usr/bin/env node
// Sinh hai file xlsx GIẢ cỡ một cơ sở để diễn tập «Nạp cả bộ» (KHO 3.9): bản SẠCH và bản BẨN.
// Chạy: node scripts/nap-du-lieu/sinh-file-gia.ts [--lan 1] [--co-so CS5] [--ra docs/van-hanh/mau]
// Hướng dẫn dùng: docs/van-hanh/dien-tap-nap-du-lieu-gia.md. Không có dữ liệu thật.
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import {
  buildClean,
  buildDirty,
  DEFAULT_OPTIONS,
  expectedSystem,
  reconcile,
  reconcileSheet,
  TAB_NAMES,
  toSheets,
  type Options,
} from './du-lieu-gia.ts';
import { buildXlsx, type Sheet } from './xlsx-viet.ts';

function arg(name: string): string | undefined {
  const i = process.argv.indexOf(name);
  return i >= 0 ? process.argv[i + 1] : undefined;
}

const opts: Options = {
  ...DEFAULT_OPTIONS,
  lan: Number(arg('--lan') ?? DEFAULT_OPTIONS.lan),
  coSo: (arg('--co-so') ?? DEFAULT_OPTIONS.coSo).toUpperCase(),
};
const outDir = arg('--ra') ?? 'docs/van-hanh/mau';

function docTruoc(ban: 'SẠCH' | 'BẨN'): Sheet {
  const lines = [
    `FILE GIẢ DIỄN TẬP NẠP DỮ LIỆU · ${opts.coSo} · lần ${opts.lan} · bản ${ban} (toàn bộ là DỮ LIỆU GIẢ)`,
    `Tên dạng «HD${opts.lan} …», SĐT dải 0900${opts.lan}xxxxx, email @example.test. Không có dữ liệu thật.`,
    'Sinh bằng scripts/nap-du-lieu/sinh-file-gia.ts. Hướng dẫn: docs/van-hanh/dien-tap-nap-du-lieu-gia.md.',
    'Khuôn cột theo hàm nạp sau migration 811–817. Thứ tự nạp: 00_NGUOIDUNG, 03_LOP, 01_PHUHUYNH, 02_HOCSINH, 04_GHIDANH, 09_SODU, 05_COHOI, 06_PHIEUTEST. 07, 08 chỉ đối chiếu.',
    'Tiền bằng ĐỒNG. Ngày yyyy-mm-dd. Cột ngay_chot để trống: hệ thống lấy tham số opening_balance_date của cơ sở.',
    'Trước khi nạp: cơ sở đã bật Vận hành lớp; đặt opening_balance_date của cơ sở; tham số khung chương trình bắt buộc đang TẮT.',
    ban === 'SẠCH'
      ? 'Bản SẠCH: nạp đúng thứ tự phải ra 0 Lỗi, 0 Hoãn; tab DOI_SOAT khớp hết NẾU cơ sở chưa có dữ liệu nạp cũ (đối soát cộng dồn mọi bản ghi có mã cũ của cơ sở).'
      : 'Bản BẨN: bản sạch + dòng lỗi cố ý ở cuối mỗi tab (mỗi dòng một lỗi) và dòng phụ thuộc ra Hoãn. Tab KET_QUA_DU_KIEN ghi kết quả từng dòng bẩn và số đối soát dự kiến. Dùng lần diễn tập KHÁC bản sạch (--lan khác) để không ra Trùng hàng loạt.',
  ];
  return { name: '0_DOC_TRUOC', rows: lines.map((l) => [l]) };
}

const clean = buildClean(opts);
const dirty = buildDirty(clean, opts);
const fileRecon = reconcile(dirty.data, opts.coSo);
const sysRecon = expectedSystem(clean, dirty, opts.coSo);

const ketQua: Sheet = {
  name: 'KET_QUA_DU_KIEN',
  rows: [
    ['Tab', 'Dòng trong tab (dòng 1 là tên cột)', 'Kết quả hàm nạp phải báo', 'Mã lỗi', 'Ghi chú'],
    ...dirty.expects.map((e) => [
      TAB_NAMES[e.tab],
      e.excelRow,
      e.ket_qua,
      e.ma_loi || null,
      e.ghi_chu,
    ]),
    [],
    ['DOI_SOAT dự kiến sau khi nạp bản bẩn (cơ sở chưa có dữ liệu nạp cũ)'],
    [
      'chi_so',
      'Số trong tab DOI_SOAT (file)',
      'Số hệ thống dự kiến',
      'Kết quả',
      'Chênh (hệ thống − file)',
    ],
    ...fileRecon.map((f) => {
      const s = sysRecon.find((x) => x.chi_so === f.chi_so)?.gia_tri ?? 0;
      const diff = Math.round((s - f.gia_tri) * 100) / 100;
      const ok = f.don_vi === 'gio' ? Math.abs(diff) <= 0.01 : diff === 0;
      return [f.chi_so, f.gia_tri, s, ok ? 'KHOP' : 'LECH', ok ? null : diff];
    }),
  ],
};

mkdirSync(outDir, { recursive: true });
const base = `HMT5_DIEN_TAP_${opts.coSo}_LAN${opts.lan}`;
const sach = join(outDir, `${base}_SACH.xlsx`);
const ban = join(outDir, `${base}_BAN.xlsx`);
writeFileSync(
  sach,
  buildXlsx([docTruoc('SẠCH'), ...toSheets(clean), reconcileSheet(reconcile(clean, opts.coSo))]),
);
writeFileSync(
  ban,
  buildXlsx([docTruoc('BẨN'), ...toSheets(dirty.data), reconcileSheet(fileRecon), ketQua]),
);

const count = (k: keyof typeof clean): number => clean[k].length;
console.log(`Đã ghi ${sach}`);
console.log(`Đã ghi ${ban} (${dirty.expects.length} dòng bẩn)`);
console.log(
  `Bản sạch: ${count('nguoiDung')} người dùng, ${count('lop')} lớp, ${count('phuHuynh')} PH, ${count('hocSinh')} HS, ` +
    `${count('ghiDanh')} ghi danh, ${count('soDu')} số dư, ${count('coHoi')} cơ hội, ${count('phieuTest')} phiếu test.`,
);
