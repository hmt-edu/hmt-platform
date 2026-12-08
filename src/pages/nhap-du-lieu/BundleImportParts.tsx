// Các khối hiển thị của «Nạp cả bộ» (QT-18): bảng tab của file, bảng xem trước theo tab, tiến độ nạp, kết quả và đối soát.
// Dòng chỉ hiện số dòng, chữ cái đầu tên, kết quả, lý do: không họ tên, không SĐT, không mã cũ.
import { Pagination, Tag } from '../../ui/Data';
import { Icon } from '../../ui/icons';
import { cn } from '../../ui/cn';
import { formatMoney, formatNumber } from '../../lib/format';
import {
  batchCount,
  kindTitle,
  metricInfo,
  type BundlePlan,
  type PreviewLine,
  type ReconcileRow,
  type TabPreview,
} from './bundleLogic';
import { explainLine, type ImportRowStatus } from './importFile';
import type { RunReport } from './useBundleImport';

const STATUS_TEXT: Record<ImportRowStatus, string> = {
  HOP_LE: 'Hợp lệ',
  TRUNG: 'Trùng',
  LOI: 'Lỗi',
  HOAN: 'Hoãn',
};
const STATUS_TONE = { HOP_LE: 'success', TRUNG: 'warning', LOI: 'danger', HOAN: 'info' } as const;
const th = 'px-3 py-2 font-semibold';
const td = 'px-3 py-1.5';

/** Khung 1: các tab của file theo đúng thứ tự nạp; tab không nhận ra ghi «Bỏ qua». */
export function TabListTable({ plan }: { plan: BundlePlan }) {
  return (
    <div className="overflow-auto rounded-control border border-border">
      <table className="w-full text-body" aria-label="Các tab của file">
        <thead className="bg-surface-subtle text-left text-caption text-fg-label">
          <tr>
            <th className={cn(th, 'text-right')}>Thứ tự</th>
            <th className={th}>Tab</th>
            <th className={th}>Loại</th>
            <th className={cn(th, 'text-right')}>Số dòng</th>
            <th className={th}>Tình trạng</th>
          </tr>
        </thead>
        <tbody>
          {plan.tabs.map((t, i) => (
            <tr key={t.kind} className="border-t border-border">
              <td className={cn(td, 'text-right tabular text-fg-muted')}>{i + 1}</td>
              <td className={cn(td, 'font-mono')}>{t.sheetName}</td>
              <td className={td}>{t.title}</td>
              <td className={cn(td, 'text-right tabular')}>{t.rows.length}</td>
              <td className={td}>
                {t.missing.length === 0 ? (
                  <Tag tone="success">Nhận</Tag>
                ) : (
                  <span className="text-on-danger-subtle">Thiếu cột: {t.missing.join(', ')}</span>
                )}
              </td>
            </tr>
          ))}
          {plan.skipped.map((name) => (
            <tr key={name} className="border-t border-border text-fg-muted">
              <td className={cn(td, 'text-right')}>—</td>
              <td className={cn(td, 'font-mono')}>{name}</td>
              <td className={td}>—</td>
              <td className={cn(td, 'text-right')}>—</td>
              <td className={td}>Bỏ qua</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

/** «CHO»: dòng Lỗi/Hoãn chỉ vì tab trước trong file chưa nạp (bước Xem trước chưa ghi gì). */
export type PreviewFilter = { kind: string; status: ImportRowStatus | 'CHO' } | null;

/** Khung 2: Hợp lệ · Trùng (bỏ qua) · Lỗi · Hoãn theo tab; bấm số để lọc danh sách dòng bên dưới. */
export function PreviewTable({
  previews,
  filter,
  onFilter,
}: {
  previews: TabPreview[];
  filter: PreviewFilter;
  onFilter: (f: PreviewFilter) => void;
}) {
  const cols: {
    status: ImportRowStatus | 'CHO';
    label: string;
    count: (p: TabPreview) => number;
  }[] = [
    { status: 'HOP_LE', label: 'Hợp lệ', count: (p) => p.result.imported },
    { status: 'TRUNG', label: 'Trùng (bỏ qua)', count: (p) => p.result.duplicates },
    { status: 'LOI', label: 'Lỗi', count: (p) => p.result.errors },
    { status: 'HOAN', label: 'Hoãn', count: (p) => p.result.deferred ?? 0 },
    { status: 'CHO', label: 'Chờ tab trước', count: (p) => p.waiting },
  ];
  return (
    <div className="overflow-auto rounded-control border border-border">
      <table className="w-full text-body" aria-label="Xem trước theo tab">
        <thead className="bg-surface-subtle text-left text-caption text-fg-label">
          <tr>
            <th className={th}>Tab</th>
            {cols.map((c) => (
              <th key={c.status} className={cn(th, 'text-right')}>
                {c.label}
              </th>
            ))}
          </tr>
        </thead>
        <tbody>
          {previews.map((preview) => {
            const kind = preview.kind;
            return (
              <tr key={kind} className="border-t border-border">
                <td className={td}>{kindTitle(kind)}</td>
                {cols.map((c) => {
                  const n = c.count(preview);
                  const on = filter?.kind === kind && filter.status === c.status;
                  return (
                    <td key={c.status} className={cn(td, 'text-right')}>
                      {n === 0 ? (
                        <span className="tabular text-fg-muted">0</span>
                      ) : (
                        <button
                          type="button"
                          aria-pressed={on}
                          aria-label={`${kindTitle(kind)}: ${n} dòng ${c.label.toLowerCase()}`}
                          onClick={() => onFilter(on ? null : { kind, status: c.status })}
                          className={cn(
                            'focus-ring tabular rounded-control px-1.5 text-link underline',
                            on && 'bg-hover font-semibold',
                          )}
                        >
                          {n}
                        </button>
                      )}
                    </td>
                  );
                })}
              </tr>
            );
          })}
        </tbody>
      </table>
    </div>
  );
}

/** Danh sách dòng của ô đang lọc: số dòng, chữ cái đầu tên, kết quả, lý do. */
export function LineTable({
  lines,
  page,
  pageSize,
  onPage,
}: {
  lines: PreviewLine[];
  page: number;
  pageSize: number;
  onPage: (p: number) => void;
}) {
  const shown = lines.slice((page - 1) * pageSize, page * pageSize);
  return (
    <>
      <div className="max-h-[360px] overflow-auto rounded-control border border-border">
        <table className="w-full text-body" aria-label="Các dòng">
          <thead className="sticky top-0 bg-surface-subtle text-left text-caption text-fg-label">
            <tr>
              <th className={cn(th, 'text-right')}>Dòng</th>
              <th className={th}>Chữ cái đầu tên</th>
              <th className={th}>Kết quả</th>
              <th className={th}>Lý do</th>
            </tr>
          </thead>
          <tbody>
            {shown.map((r) => (
              <tr key={r.row} className="border-t border-border align-top">
                <td className={cn(td, 'text-right tabular text-fg-muted')}>{r.row}</td>
                <td className={td}>
                  {r.initial ? `${r.initial}.` : <span className="text-fg-muted">—</span>}
                </td>
                <td className={td}>
                  {r.waiting ? (
                    <Tag tone="info">Chờ tab trước</Tag>
                  ) : (
                    <Tag tone={STATUS_TONE[r.status]}>{STATUS_TEXT[r.status]}</Tag>
                  )}
                </td>
                <td className={cn(td, 'text-fg-muted')}>{explainLine(r) || '—'}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      <Pagination page={page} pageSize={pageSize} total={lines.length} onPageChange={onPage} />
    </>
  );
}

/** Khung 3: tiến độ theo tab và theo lô; tab xong có dấu tích. */
export function ProgressList({
  plan,
  done,
  current,
  maxRows,
}: {
  plan: BundlePlan;
  done: Record<string, number>;
  current: { kind: string; batch: number } | null;
  maxRows: number;
}) {
  return (
    <ul className="flex flex-col gap-1.5" aria-label="Tiến độ nạp">
      {plan.tabs.map((t) => {
        const total = t.rows.length;
        const finished = (done[t.kind] ?? 0) >= total;
        const on = current?.kind === t.kind;
        return (
          <li key={t.kind} className={cn('flex items-center gap-2', on && 'font-semibold')}>
            {finished ? (
              <Icon name="checkMark" size={16} />
            ) : (
              <span className="inline-block w-4" aria-hidden />
            )}
            <span>{t.title}</span>
            <span className="text-caption text-fg-muted tabular">
              {finished
                ? `${total} dòng · xong`
                : on
                  ? `lô ${current.batch}/${batchCount(total, maxRows)}`
                  : `${done[t.kind] ?? 0}/${total} dòng`}
            </span>
          </li>
        );
      })}
    </ul>
  );
}

/** Khung 5: tổng theo tab sau khi nạp. */
export function ReportTable({ report }: { report: RunReport }) {
  return (
    <div className="overflow-auto rounded-control border border-border">
      <table className="w-full text-body" aria-label="Kết quả theo tab">
        <thead className="bg-surface-subtle text-left text-caption text-fg-label">
          <tr>
            <th className={th}>Tab</th>
            <th className={cn(th, 'text-right')}>Số dòng</th>
            <th className={cn(th, 'text-right')}>Đã nạp</th>
            <th className={cn(th, 'text-right')}>Trùng</th>
            <th className={cn(th, 'text-right')}>Lỗi</th>
            <th className={cn(th, 'text-right')}>Hoãn</th>
          </tr>
        </thead>
        <tbody>
          {report.tabs
            .filter((t) => t.total > 0)
            .map((t) => (
              <tr key={t.kind} className="border-t border-border tabular">
                <td className={td}>{kindTitle(t.kind)}</td>
                <td className={cn(td, 'text-right')}>{t.total}</td>
                <td className={cn(td, 'text-right')}>{t.imported}</td>
                <td className={cn(td, 'text-right')}>{t.duplicates}</td>
                <td className={cn(td, 'text-right')}>{t.errors}</td>
                <td className={cn(td, 'text-right')}>{t.deferred}</td>
              </tr>
            ))}
        </tbody>
      </table>
    </div>
  );
}

function amount(value: number | null, unit: string): string {
  if (value === null) return '—';
  return unit === 'dong' ? formatMoney(value) : formatNumber(value);
}

const RESULT = {
  KHOP: { text: 'Khớp', tone: 'success' },
  LECH: { text: 'Lệch', tone: 'danger' },
  SAI: { text: 'Dòng đối soát sai', tone: 'warning' },
} as const;

/** Khung 5: đối soát số trong file với số đã vào hệ thống, theo từng cơ sở. Lệch thì chỉ tab có dòng Lỗi, Hoãn. */
export function ReconcileBlock({ report }: { report: RunReport }) {
  const rec = report.reconcile;
  if (!rec) return null;
  const problemsOf = (kind: string): number => {
    const t = report.tabs.find((x) => x.kind === kind);
    return t ? t.errors + t.deferred : 0;
  };
  const branches = [...new Set(rec.rows.map((r) => r.co_so))];
  return (
    <section className="flex flex-col gap-2" aria-label="Đối soát">
      <b>Đối soát</b>
      {branches.map((b) => (
        <div key={b} className="overflow-auto rounded-control border border-border">
          <table className="w-full text-body" aria-label={`Đối soát ${b}`}>
            <caption className="px-3 py-2 text-left font-semibold">{b}</caption>
            <thead className="bg-surface-subtle text-left text-caption text-fg-label">
              <tr>
                <th className={th}>Chỉ số</th>
                <th className={cn(th, 'text-right')}>Số trong file</th>
                <th className={cn(th, 'text-right')}>Số đã nạp</th>
                <th className={cn(th, 'text-right')}>Chênh lệch</th>
                <th className={th}>Kết quả</th>
              </tr>
            </thead>
            <tbody>
              {rec.rows
                .filter((r) => r.co_so === b)
                .map((r: ReconcileRow) => {
                  const info = metricInfo(r.chi_so);
                  const where = info.tabs.filter((k) => problemsOf(k) > 0);
                  return (
                    <tr key={r.chi_so} className="border-t border-border align-top">
                      <td className={td}>{info.label}</td>
                      <td className={cn(td, 'text-right tabular')}>{amount(r.file, r.don_vi)}</td>
                      <td className={cn(td, 'text-right tabular')}>{amount(r.system, r.don_vi)}</td>
                      <td className={cn(td, 'text-right tabular')}>{amount(r.diff, r.don_vi)}</td>
                      <td className={td}>
                        <Tag tone={RESULT[r.result].tone}>{RESULT[r.result].text}</Tag>
                        {r.result === 'LECH' && where.length > 0 && (
                          <div className="mt-1 text-caption text-fg-muted">
                            Phần chênh ở dòng Lỗi, Hoãn của tab{' '}
                            {where.map((k) => `${kindTitle(k)} (${problemsOf(k)} dòng)`).join(', ')}
                            .
                          </div>
                        )}
                      </td>
                    </tr>
                  );
                })}
            </tbody>
          </table>
        </div>
      ))}
    </section>
  );
}
