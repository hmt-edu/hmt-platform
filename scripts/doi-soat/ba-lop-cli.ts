// Chạy trên máy anh (Agent Migrate gọi), sau khi nạp lên staging:
//   node scripts/doi-soat/ba-lop-cli.ts --doi-soat <json kết quả app.import_reconcile> --truy-vet <xlsx|csv> [--tab TRUY_VET]
//     --co-hoi <json> [--phieu-test <json>] [--mau 20] [--ra <thư mục>]
//   muối đọc từ biến môi trường HMT_DOI_SOAT_SALT (cùng chuỗi đã dùng khi gọi app.import_export_check; không nhận qua dòng lệnh).
// In bảng chữ ba lớp (không SĐT, tên), ghi BA_LOP.txt vào thư mục --ra. Thoát 0 khi đạt, 1 khi lệch, 2 khi thiếu tham số.
import { readFileSync, mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { baLop, datBaLop, docKetQuaReconcile, inBaLop } from './ba-lop.ts';
import { docBangFile } from './doc-bang.ts';
import { gomDong } from './doi-soat.ts';

function arg(name: string): string | undefined {
  const i = process.argv.indexOf(name);
  return i >= 0 ? process.argv[i + 1] : undefined;
}
function docJson(path: string | undefined): unknown {
  return path ? (JSON.parse(readFileSync(path, 'utf8')) as unknown) : [];
}

const salt = process.env.HMT_DOI_SOAT_SALT;
const truyVetPath = arg('--truy-vet');
if (!salt || !truyVetPath) {
  console.error(
    'Thiếu --truy-vet hoặc biến môi trường HMT_DOI_SOAT_SALT. Xem đầu file ba-lop-cli.ts.',
  );
  process.exit(2);
}
const kq = baLop(
  {
    truyVet: docBangFile(truyVetPath, arg('--tab') ?? 'TRUY_VET'),
    coHoi: gomDong(docJson(arg('--co-hoi'))),
    phieuTest: gomDong(docJson(arg('--phieu-test'))),
    salt,
  },
  docKetQuaReconcile(docJson(arg('--doi-soat'))),
  Number(arg('--mau')) > 0 ? Number(arg('--mau')) : undefined,
);
const chu = inBaLop(kq);
const ra = arg('--ra');
if (ra) {
  mkdirSync(ra, { recursive: true });
  writeFileSync(join(ra, 'BA_LOP.txt'), chu, 'utf8');
}
process.stdout.write(chu);
process.exit(datBaLop(kq) ? 0 : 1);
