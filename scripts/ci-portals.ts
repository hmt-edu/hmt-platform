// Chia Playwright theo cổng (L-14, anh Trường 19/12): job `e2e-crm`, `e2e-gv`, `e2e-hoc` và `e2e-chung`.
//   - Bài thuộc nhóm nào: `specGroup` (theo tên tệp).
//   - PR đụng cổng nào: `blockingPortals` (theo tệp đổi VÀ đồ thị import, vì có cổng dùng lại mã của cổng khác).
// Job của cổng PR đụng tới bắt buộc xanh; job cổng khác vẫn chạy, chỉ cảnh báo. Không chắc thì chặn đủ cả ba cổng.
//   node scripts/ci-portals.ts <crm|gv|hoc|chung>   → in đường dẫn các bài của nhóm (tham số cho `playwright test`).
import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs';
import { dirname, join, posix } from 'node:path';

export const PORTALS = ['crm', 'gv', 'hoc'] as const;
export type Portal = (typeof PORTALS)[number];
export type Group = Portal | 'chung';

/** Bài đi qua nhiều cổng hoặc thử phần dùng chung (đăng nhập, khuôn danh sách, hệ thiết kế): job `e2e-chung`, luôn chặn. */
export const SHARED_SPECS = [
  'auth',
  'ban-ghi',
  'ban-moi-tep-cu',
  'buoi-a',
  'buoi-g1-giu-cho-gio',
  'buoi-hoc-thu',
  'chung-12-chuong-thong-bao',
  'chup-anh',
  'dang-nhap-thiet-ke',
  'danh-sach',
  'duong-di-hoc-sinh',
  'he-thiet-ke',
  'nen-dong',
  'sap-het-gio',
  'smoke',
  'so-sanh-dang-nhap',
  't4-duong-hoc-sinh-moi',
  'yeu-cau-buoi',
];

export function specGroup(fileName: string): Group {
  const name = fileName.replace(/\.spec\.ts$/, '');
  if (SHARED_SPECS.includes(name)) return 'chung';
  if (name.startsWith('gv-')) return 'gv';
  if (name.startsWith('hoc-') || name === 'cong-phu-huynh') return 'hoc';
  return 'crm';
}

/** Cổng của một tệp theo chỗ đặt; null = phần dùng chung. */
export function ownPortal(file: string): Portal | null {
  if (/^src\/layout\/(TeacherShell|Gv|teacher)/.test(file)) return 'gv';
  if (/^src\/layout\/Crm/.test(file)) return 'crm';
  const dir = /^src\/pages\/([^/]+)\//.exec(file)?.[1];
  if (!dir || ['common', 'auth', 'dev'].includes(dir)) return null;
  if (dir === 'gv') return 'gv';
  if (dir === 'hoc' || dir === 'ph') return 'hoc';
  return 'crm';
}

// Tệp gom mọi cổng (bảng đường dẫn, nạp sẵn): tính cả vào thì tệp nào cũng «dùng chung».
const AGGREGATORS = [
  'src/app/routes.tsx',
  'src/app/lazyScreen.tsx',
  'src/pages/auth/prefetchAfterLogin.ts',
];

/** Đồ thị ngược: tệp → các tệp trong src/ đang import nó. */
export function readImporters(root = '.'): Map<string, string[]> {
  const importers = new Map<string, string[]>();
  const walk = (dir: string): string[] =>
    readdirSync(join(root, dir), { withFileTypes: true }).flatMap((e) =>
      e.isDirectory() ? walk(`${dir}/${e.name}`) : [`${dir}/${e.name}`],
    );
  for (const file of walk('src')) {
    if (!/\.tsx?$/.test(file) || /\.test\.tsx?$/.test(file) || AGGREGATORS.includes(file)) continue;
    const source = readFileSync(join(root, file), 'utf8');
    for (const m of source.matchAll(/(?:\bfrom\s*|\bimport\s*\(?\s*)'(\.{1,2}\/[^']+)'/g)) {
      const base = posix.join(dirname(file), m[1] ?? '');
      const target = ['', '.ts', '.tsx', '/index.ts', '/index.tsx']
        .map((end) => base + end)
        .find((p) => existsSync(join(root, p)) && statSync(join(root, p)).isFile());
      if (target) importers.set(target, [...(importers.get(target) ?? []), file]);
    }
  }
  return importers;
}

function portalsOfFile(file: string, importers: () => Map<string, string[]>): readonly Portal[] {
  // Tài liệu, thiết kế, pgTAP: không đổi kết quả Playwright.
  if (/^(deploy|docs|design|supabase\/tests)\/|\.md$|^src\/.*\.test\.tsx?$/.test(file)) return [];
  const spec = /^e2e\/([^/]+\.spec\.ts)$/.exec(file)?.[1];
  if (spec) {
    const group = specGroup(spec);
    return group === 'chung' ? PORTALS : [group];
  }
  // Phần dùng chung, migration, seed, cấu hình, công cụ, tệp lạ: chặn đủ.
  if (!ownPortal(file)) return PORTALS;
  const found = new Set<Portal>();
  const seen = new Set<string>();
  const queue = [file];
  for (let next = queue.pop(); next !== undefined; next = queue.pop()) {
    if (seen.has(next)) continue;
    seen.add(next);
    const own = ownPortal(next);
    if (own) found.add(own);
    queue.push(...(importers().get(next) ?? []));
  }
  return [...found];
}

/** Các cổng mà job Playwright bắt buộc xanh. Không có danh sách tệp: đủ cả ba. */
export function blockingPortals(files: string[], graph?: Map<string, string[]>): Portal[] {
  if (files.length === 0) return [...PORTALS];
  // Đọc cả cây src/ mất thời gian: chỉ đọc khi có tệp thuộc riêng một cổng.
  let cache = graph;
  const importers = () => (cache ??= readImporters());
  const all = new Set(files.flatMap((f) => portalsOfFile(f, importers)));
  return PORTALS.filter((p) => all.has(p));
}

export function specsOfGroup(group: Group, dir = 'e2e'): string[] {
  return readdirSync(dir)
    .filter((f) => f.endsWith('.spec.ts') && specGroup(f) === group)
    .sort()
    .map((f) => `${dir}/${f}`);
}

function main() {
  const group = process.argv[2] as Group;
  const specs = [...PORTALS, 'chung'].includes(group) ? specsOfGroup(group) : [];
  if (specs.length === 0) {
    console.error(`Không có bài Playwright cho nhóm «${group}».`);
    process.exit(1);
  }
  console.log(specs.join('\n'));
}

if (import.meta.url === `file://${process.argv[1] ?? ''}`) main();
