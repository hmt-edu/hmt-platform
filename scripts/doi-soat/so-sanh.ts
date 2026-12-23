// Chạy trên máy anh (Agent Migrate gọi): node scripts/doi-soat/so-sanh.ts --truy-vet <xlsx|csv> [--tab TRUY_VET]
//   --co-hoi <json> --phieu-test <json> muối đọc từ biến môi trường HMT_DOI_SOAT_SALT (cùng chuỗi đã dùng khi gọi app.import_export_check; không nhận qua dòng lệnh để khỏi lưu vào lịch sử shell) [--ra <thư mục>]
// JSON kết quả hàm: mảng dòng, hoặc {rows:[…]}, hoặc mảng các trang {rows:[…]}. In ra CHỈ số lượng; bảng lệch ghi file CSV (không SĐT, tên).
import { readFileSync, mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { docBangFile } from './doc-bang.ts';
import { doiSoat, dongKhongSo, gomDong, lechRaCsv, tomTat } from './doi-soat.ts';

function arg(name: string): string | undefined {
  const i = process.argv.indexOf(name);
  return i >= 0 ? process.argv[i + 1] : undefined;
}

function docJson(path: string | undefined): Record<string, unknown>[] {
  if (!path) return [];
  return gomDong(JSON.parse(readFileSync(path, 'utf8')) as unknown);
}

const truyVetPath = arg('--truy-vet');
const salt = process.env.HMT_DOI_SOAT_SALT;
if (!truyVetPath || !salt) {
  console.error(
    'Thiếu --truy-vet hoặc biến môi trường HMT_DOI_SOAT_SALT. Xem đầu file so-sanh.ts.',
  );
  process.exit(2);
}
const { lech, khongSo } = doiSoat({
  truyVet: docBangFile(truyVetPath, arg('--tab') ?? 'TRUY_VET'),
  coHoi: docJson(arg('--co-hoi')),
  phieuTest: docJson(arg('--phieu-test')),
  salt,
});
const ra = arg('--ra') ?? '.';
mkdirSync(ra, { recursive: true });
const file = join(ra, 'BANG_LECH.csv');
writeFileSync(file, lechRaCsv(lech), 'utf8');
console.log(
  JSON.stringify(
    { tong_lech: lech.length, theo_loai: tomTat(lech), file, khong_so: dongKhongSo(khongSo) },
    null,
    2,
  ),
);
process.exit(lech.length === 0 ? 0 : 1);
