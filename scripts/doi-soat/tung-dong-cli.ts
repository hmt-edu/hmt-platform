// Đối soát TỪNG DÒNG (16.7, mig 935). Chạy trên máy người kiểm sau khi nạp lên staging:
//   node scripts/doi-soat/tung-dong-cli.ts --nap <NAP_*.xlsx> --db <file xuất kiểm tra .json> --co-so CS5
//     [--loai phu_huynh,hoc_sinh,lop,ghi_danh,so_du,co_hoi,doanh_so] [--co-hoi <xlsx|csv cơ hội>] [--doanh-so <xlsx|csv doanh số lịch sử>] [--ra <thư mục>]
//   --db là file «Xuất kiểm tra đối soát» tải ở màn Nhập dữ liệu (có phần TUNG_DONG).
//   Muối đọc từ biến môi trường HMT_DOI_SOAT_SALT (chuỗi hiện một lần khi xuất; không nhận qua dòng lệnh).
// Ghi TUNG_DONG_<co_so>.csv (ma_cu_bam, loai, ket_qua, truong_lech, truong_chua_so, truong_khong_so) vào --ra; in số đếm theo loại.
// Không in, không ghi giá trị gốc hay mã cũ. Thoát 0 khi khớp hết, 1 khi có lệch/thiếu/thừa, 2 khi thiếu tham số.
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { docBangFile } from './doc-bang.ts';
import {
  ghepTenPhuHuynh,
  KHONG_SO,
  LOAI_DOI_SOAT,
  soTungDong,
  TAB_NAP,
  thanhCsv,
  type DongDb,
  type DongKetQua,
  type LoaiDoiSoat,
} from './tung-dong.ts';

function arg(name: string): string | undefined {
  const i = process.argv.indexOf(name);
  return i >= 0 ? process.argv[i + 1] : undefined;
}

const muoi = process.env.HMT_DOI_SOAT_SALT;
const nap = arg('--nap');
const dbPath = arg('--db');
const coSo = arg('--co-so')?.toUpperCase();
const ra = arg('--ra') ?? '.';
const loaiChon = (arg('--loai')?.split(',') ?? LOAI_DOI_SOAT) as LoaiDoiSoat[];

if (!muoi || !dbPath || !coSo || (!nap && !arg('--co-hoi') && !arg('--doanh-so'))) {
  console.error('Thiếu tham số: --nap, --db, --co-so và biến HMT_DOI_SOAT_SALT.');
  process.exit(2);
}

type FileXuat = {
  branches?: Record<
    string,
    {
      TUNG_DONG?: Record<string, DongDb[]>;
      TUNG_DONG_LOI?: string;
      // Mig 985: số bản ghi KHÔNG có mã cũ theo bảng (app.legacy_rows_without_ref); sau dọn + nạp phải bằng 0.
      KHONG_MA_CU?: Record<string, number>;
    }
  >;
};
const xuat = JSON.parse(readFileSync(dbPath, 'utf8')) as FileXuat;
const phan = xuat.branches?.[coSo];
if (!phan?.TUNG_DONG) {
  console.error(
    `File xuất không có phần TUNG_DONG của ${coSo}${phan?.TUNG_DONG_LOI ? ` (lỗi ${phan.TUNG_DONG_LOI})` : ''}.`,
  );
  process.exit(2);
}

const tatCa: DongKetQua[] = [];
for (const loai of loaiChon) {
  if (!LOAI_DOI_SOAT.includes(loai)) continue;
  // Cơ hội và doanh số lịch sử có thể là tệp riêng (đọc tab đầu); không có thì lấy tab trong file nạp.
  const tepRieng =
    loai === 'co_hoi' ? arg('--co-hoi') : loai === 'doanh_so' ? arg('--doanh-so') : undefined;
  // Doanh số lịch sử thường là tệp riêng: không truyền --doanh-so và không chọn rõ trong --loai thì bỏ qua (file nạp thường không có tab).
  if (loai === 'doanh_so' && !tepRieng && !arg('--loai')?.split(',').includes('doanh_so')) continue;
  const nguon = tepRieng ?? nap;
  if (!nguon) continue;
  let dong = docBangFile(nguon, tepRieng ? undefined : TAB_NAP[loai]);
  if (loai === 'hoc_sinh' && nap) dong = ghepTenPhuHuynh(dong, docBangFile(nap, '01_PHUHUYNH'));
  const kq = soTungDong(loai, dong, phan.TUNG_DONG[loai] ?? [], muoi, coSo);
  tatCa.push(...kq);
  const dem = (k: string) => kq.filter((r) => r.ket_qua === k).length;
  const demTruong = (lay: (r: DongKetQua) => string[]) => {
    const m = new Map<string, number>();
    for (const r of kq) for (const t of lay(r)) m.set(t, (m.get(t) ?? 0) + 1);
    return [...m].map(([t, n]) => `${t} ${n}`).join(', ');
  };
  const lech = demTruong((r) => r.truong_lech);
  const chuaSo = demTruong((r) => r.truong_chua_so);
  console.log(
    `${coSo} ${loai}: KHỚP ${dem('KHỚP')} · LỆCH ${dem('LỆCH')} · CHƯA SO ĐƯỢC ${dem('CHƯA SO ĐƯỢC')}` +
      ` · THIẾU ${dem('THIẾU TRÊN STAGING')} · THỪA ${dem('THỪA TRÊN STAGING')}` +
      (lech ? ` · trường lệch: ${lech}` : '') +
      (chuaSo ? ` · chưa so được: ${chuaSo}` : '') +
      (KHONG_SO[loai].length
        ? ` · không so: ${KHONG_SO[loai].join(', ')} (file nạp không có cột)`
        : ''),
  );
}
// Chiều ngược ngoài mã cũ (mig 985): bản ghi trên staging không thuộc file nạp nào.
const khongMa = Object.entries(phan.KHONG_MA_CU ?? {});
const conKhongMa = khongMa.filter(([, n]) => n > 0);
console.log(
  phan.KHONG_MA_CU
    ? `${coSo} không có mã cũ: ${khongMa.map(([b, n]) => `${b} ${n}`).join(', ')}` +
        (conKhongMa.length ? ' · CÓ BẢN GHI NGOÀI FILE NẠP' : ' · đủ 0')
    : `${coSo} không có mã cũ: file xuất chưa có phần KHONG_MA_CU (xuất lại sau mig 985)`,
);
mkdirSync(ra, { recursive: true });
writeFileSync(join(ra, `TUNG_DONG_${coSo}.csv`), thanhCsv(tatCa));
process.exit(tatCa.every((r) => r.ket_qua === 'KHỚP') && conKhongMa.length === 0 ? 0 : 1);
