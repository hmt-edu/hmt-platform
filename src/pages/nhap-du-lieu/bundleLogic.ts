// Logic thuần của «Nạp cả bộ» (QT-18, KHO 3.6c): nhận tab của file xlsx, cắt lô, gộp kết quả xem trước, chữ tiến độ, đối soát.
// Thứ tự tab và mọi luật nạp ở máy chủ (app.import_run_order, mig 816); ở đây chỉ dựng dữ liệu gửi đi và chữ hiển thị.
import { toCsv } from '../lead/csv';
import type { CsvTable } from '../lead/importCsv';
import { buildRows, explainLine, type ImportLine, type ImportResult } from './importFile';
import { kindConfig, type ImportKind } from './importKinds';
import type { XlsxSheet } from './xlsxRead';

/** Tên tab trong file (bỏ số thứ tự đầu, gạch dưới, chữ hoa) → loại nạp. File mẫu: 00_NGUOIDUNG, 01_PHUHUYNH, … */
const TAB_KIND: Record<string, ImportKind> = {
  NGUOIDUNG: 'NGUOI_DUNG',
  LOP: 'LOP',
  PHUHUYNH: 'PHU_HUYNH',
  HOCSINH: 'HOC_SINH',
  GHIDANH: 'GHI_DANH',
  SODU: 'SO_DU',
  COHOI: 'CO_HOI',
  PHIEUTEST: 'PHIEU_TEST',
};
const RECONCILE_TAB = 'DOISOAT';

export function tabKey(sheetName: string): string {
  return sheetName
    .trim()
    .toUpperCase()
    .replace(/^\d+_?/, '')
    .replace(/[^A-Z]/g, '');
}

export type BundleTab = {
  kind: ImportKind;
  title: string;
  sheetName: string;
  table: CsvTable;
  rows: Record<string, string | number>[];
  /** Cột bắt buộc thiếu: tab không nạp được, phải sửa file. */
  missing: string[];
};

export type BundlePlan = {
  /** Tab nhận được, đúng thứ tự nạp của máy chủ. */
  tabs: BundleTab[];
  /** Tab không nhận ra hoặc trùng loại: bỏ qua. */
  skipped: string[];
  /** Dòng của tab Đối soát (co_so, chi_so, gia_tri, don_vi); không có tab thì null. */
  reconcile: Record<string, string>[] | null;
  /** Mã cơ sở xuất hiện trong file (cột co_so). */
  branches: string[];
};

export function planBundle(sheets: XlsxSheet[], order: string[]): BundlePlan {
  const byKind = new Map<ImportKind, XlsxSheet>();
  const skipped: string[] = [];
  let reconcileSheet: XlsxSheet | null = null;
  for (const sheet of sheets) {
    const key = tabKey(sheet.name);
    const kind = TAB_KIND[key];
    if (key === RECONCILE_TAB && !reconcileSheet) reconcileSheet = sheet;
    else if (kind && order.includes(kind) && !byKind.has(kind)) byKind.set(kind, sheet);
    else skipped.push(sheet.name);
  }
  const tabs: BundleTab[] = [];
  for (const kind of order) {
    const sheet = byKind.get(kind as ImportKind);
    if (!sheet) continue;
    const config = kindConfig(kind as ImportKind);
    const built = buildRows(sheet.table, config);
    tabs.push({
      kind: config.kind,
      title: config.title,
      sheetName: sheet.name,
      table: sheet.table,
      rows: built.rows,
      missing: built.missing,
    });
  }
  const reconcile = reconcileSheet ? sheetObjects(reconcileSheet.table) : null;
  const branches = new Set<string>();
  for (const sheet of [...byKind.values(), ...(reconcileSheet ? [reconcileSheet] : [])]) {
    const col = sheet.table.header.map((h) => h.trim().toLowerCase()).indexOf('co_so');
    if (col < 0) continue;
    for (const r of sheet.table.rows) {
      const code = (r[col] ?? '').trim().toUpperCase();
      if (code) branches.add(code);
    }
  }
  return { tabs, skipped, reconcile, branches: [...branches].sort() };
}

function sheetObjects(table: CsvTable): Record<string, string>[] {
  const names = table.header.map((h) => h.trim().toLowerCase());
  return table.rows.map((cells) => {
    const out: Record<string, string> = {};
    names.forEach((n, i) => {
      if (n) out[n] = (cells[i] ?? '').trim();
    });
    return out;
  });
}

/** Số dòng mỗi tab gửi máy chủ khi mở lần nạp (tab không có thì máy chủ coi là 0). */
export function bundleTotals(plan: BundlePlan): Record<string, number> {
  return Object.fromEntries(plan.tabs.map((t) => [t.kind, t.rows.length]));
}

/** Vị trí đầu các lô của một tab, mỗi lô tối đa maxRows dòng, bắt đầu từ dòng đã xong. */
export function batchOffsets(total: number, done: number, maxRows: number): number[] {
  const out: number[] = [];
  for (let offset = done; offset < total; offset += Math.max(maxRows, 1)) out.push(offset);
  return out;
}

export function batchCount(total: number, maxRows: number): number {
  return total === 0 ? 0 : Math.ceil(total / Math.max(maxRows, 1));
}

/** Gộp kết quả các lô xem trước của một tab thành một kết quả. */
export function mergeResults(kind: string, parts: ImportResult[]): ImportResult {
  const rows: ImportLine[] = parts.flatMap((p) => p.rows);
  return {
    mode: 'XEM_TRUOC',
    kind,
    total: parts.reduce((a, p) => a + p.total, 0),
    imported: parts.reduce((a, p) => a + p.imported, 0),
    duplicates: parts.reduce((a, p) => a + p.duplicates, 0),
    errors: parts.reduce((a, p) => a + p.errors, 0),
    deferred: parts.reduce((a, p) => a + (p.deferred ?? 0), 0),
    rows,
  };
}

export type TabProgress = {
  done: number;
  imported: number;
  duplicates: number;
  errors: number;
  deferred: number;
};
export type RunProgress = Record<string, TabProgress | undefined>;

/** Tab đang dở đầu tiên theo thứ tự, kèm lô đang tới («Ghi danh lô 2/5»); hết dở thì null. */
export function stoppedAt(
  totals: Record<string, number>,
  progress: RunProgress,
  order: string[],
  maxRows: number,
): { kind: string; batch: number; batches: number } | null {
  for (const kind of order) {
    const total = totals[kind] ?? 0;
    const done = progress[kind]?.done ?? 0;
    if (done < total)
      return {
        kind,
        batch: Math.floor(done / Math.max(maxRows, 1)) + 1,
        batches: batchCount(total, maxRows),
      };
  }
  return null;
}

export function kindTitle(kind: string): string {
  try {
    return kindConfig(kind as ImportKind).title;
  } catch {
    return kind;
  }
}

/** Chỉ số đối soát (khuôn tab DOI_SOAT, docs/nghiep-vu/nap-du-lieu.md) → tên hiển thị và tab chứa dòng gây chênh. */
const METRICS: Record<string, { label: string; tabs: ImportKind[] }> = {
  so_phu_huynh: { label: 'Số phụ huynh', tabs: ['PHU_HUYNH'] },
  so_hoc_sinh: { label: 'Số học sinh', tabs: ['HOC_SINH'] },
  so_lop: { label: 'Số lớp', tabs: ['LOP'] },
  so_ghi_danh_dang_hoc: { label: 'Ghi danh đang học', tabs: ['GHI_DANH'] },
  tong_gio_con_lai: { label: 'Tổng giờ còn lại', tabs: ['GHI_DANH', 'SO_DU'] },
  tong_cong_no_dong: { label: 'Tổng công nợ', tabs: ['SO_DU'] },
  tong_thu_thua_dong: { label: 'Tổng thu thừa', tabs: ['SO_DU'] },
  so_co_hoi: { label: 'Số cơ hội', tabs: ['CO_HOI'] },
  so_phieu_test: { label: 'Số phiếu test', tabs: ['PHIEU_TEST'] },
};

export function metricInfo(metric: string): { label: string; tabs: ImportKind[] } {
  const known = METRICS[metric];
  if (known) return known;
  const stage = /^so_co_hoi_(L\d)$/.exec(metric)?.[1];
  if (stage) return { label: `Số cơ hội ${stage}`, tabs: ['CO_HOI'] };
  return { label: metric, tabs: [] };
}

export type ReconcileRow = {
  co_so: string;
  chi_so: string;
  don_vi: string;
  file: number | null;
  system: number | null;
  diff: number | null;
  result: 'KHOP' | 'LECH' | 'SAI';
};

export type ProblemRow = {
  kind: string;
  row: number;
  status: 'LOI' | 'HOAN';
  error_code: string | null;
  column: string | null;
  message: string | null;
};

/**
 * «Danh sách cần sửa» của lần nạp: mỗi dòng Lỗi, Hoãn kèm tab, số dòng, kết quả, lý do, rồi nguyên các ô của dòng đó trong file gốc
 * (cột là hợp các cột của mọi tab có dòng sai). Chỉ dùng file đang mở trong trình duyệt của Admin; không gửi đi đâu.
 */
export function problemsCsv(plan: BundlePlan, problems: ProblemRow[]): string {
  const tabOf = new Map(plan.tabs.map((t) => [t.kind as string, t]));
  const columns: string[] = [];
  for (const kind of new Set(problems.map((p) => p.kind))) {
    for (const h of tabOf.get(kind)?.table.header ?? []) {
      const name = h.trim().toLowerCase();
      if (name && !columns.includes(name)) columns.push(name);
    }
  }
  const lines = problems.map((p) => {
    const tab = tabOf.get(p.kind);
    const out: Record<string, string | number> = {
      tab: tab?.sheetName ?? p.kind,
      dong: p.row,
      ket_qua: p.status === 'LOI' ? 'Lỗi' : 'Hoãn',
      ly_do: explainLine({ message: p.message, column: p.column }),
    };
    if (tab) {
      const names = tab.table.header.map((h) => h.trim().toLowerCase());
      const cells = tab.table.rows[tab.table.lineNumbers.indexOf(p.row)] ?? [];
      names.forEach((n, i) => {
        if (n) out[n] = cells[i] ?? '';
      });
    }
    return out;
  });
  return toCsv(lines, [
    { key: 'tab', label: 'tab' },
    { key: 'dong', label: 'dong' },
    { key: 'ket_qua', label: 'ket_qua' },
    { key: 'ly_do', label: 'ly_do' },
    ...columns.map((c) => ({ key: c, label: c })),
  ]);
}
