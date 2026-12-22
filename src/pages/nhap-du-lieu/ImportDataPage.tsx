// QT-18 Nhập dữ liệu cũ (chỉ Admin): chọn loại nạp, tải file CSV, xem trước từng dòng, nạp thật, tải dòng lỗi.
// Dựng theo khung QT18_chon_loai (canvas dc47, Q-209): bảng đủ 8 loại theo thứ tự nạp; loại chưa có hàm nạp là "Sắp có", nút Nhập khoá.
// «Nạp cả bộ (file xlsx)» (KHO 3.6c, mig 816): nút ở đầu màn; lần nạp chưa xong hiện thẻ «Tiếp tục».
// «Xuất kiểm tra đối soát» đứng riêng (Chat 00:10 23/12): chọn cơ sở rồi xuất, không cần vừa nạp xong.
import { useQuery } from '@tanstack/react-query';
import { useState } from 'react';
import { useDb, useIntSetting } from '../../lib/db';
import { Button } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { Alert } from '../../ui/Feedback';
import { BundleImportDialog } from './BundleImportDialog';
import { ExportCheckDialog } from './exportCheckUi';
import { kindTitle, stoppedAt } from './bundleLogic';
import { importRunOrder, importRunsOpen, type OpenRun } from './useBundleImport';
import { downloadText } from '../lead/csv';
import { ImportDataDialog } from './ImportDataDialog';
import {
  IMPORT_KIND_ROWS,
  importLastText,
  missingPrerequisites,
  kindConfig,
  sampleCsvText,
  type ImportKindConfig,
} from './importKinds';
import { listImportLast } from './useImportData';
import { formatDateTime } from '../../lib/format';
import { PageFrame, PageHeader } from '../../ui/PageHeader';

export function ImportDataPage() {
  const [open, setOpen] = useState<ImportKindConfig | null>(null);
  const [bundle, setBundle] = useState<{ resume: OpenRun | null } | null>(null);
  const [exporting, setExporting] = useState(false);
  const supabase = useDb();
  const maxRows = useIntSetting('import_max_rows');
  const runs = useQuery({
    queryKey: ['import-runs-open'],
    queryFn: () => importRunsOpen(supabase),
  });
  const order = useQuery({
    queryKey: ['import-run-order'],
    queryFn: () => importRunOrder(supabase),
    staleTime: Infinity,
  });
  // QT-L5: lần nạp gần nhất của mỗi loại (một lần gọi).
  const last = useQuery({
    queryKey: ['import-last'],
    queryFn: () => listImportLast(supabase),
  });
  const lastByKind = new Map((last.data ?? []).map((l) => [l.kind, l]));
  const loadedKinds = last.isSuccess ? new Set(lastByKind.keys()) : null;
  return (
    <PageFrame>
      <PageHeader
        title="Nhập dữ liệu"
        description={
          <>
            Nạp dữ liệu từ hệ thống cũ theo từng loại, đúng thứ tự gợi ý: loại nào cần dữ liệu có
            trước thì nạp sau. Mỗi lần: chọn loại, tải file CSV, xem trước từng dòng (hợp lệ, trùng,
            lỗi), rồi nạp. Dòng đã có thì bỏ qua, không ghi đè, không tự gộp. Loại ghi{' '}
            <strong>Sắp có</strong> chưa nạp được.
          </>
        }
        actions={
          <>
            <Button icon="download" onClick={() => setExporting(true)}>
              Xuất kiểm tra đối soát
            </Button>
            <Button variant="primary" icon="upload" onClick={() => setBundle({ resume: null })}>
              Nạp cả bộ (file xlsx)
            </Button>
          </>
        }
      />
      {(runs.data ?? []).map((run) => {
        const at =
          order.data && maxRows !== null
            ? stoppedAt(run.totals, run.progress, order.data, maxRows)
            : null;
        return (
          <Alert key={run.id} tone="warning">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <span>
                Có một lần nạp chưa xong (file <b>{run.file_name}</b>
                {at && `, dừng ở ${kindTitle(at.kind)} lô ${at.batch}/${at.batches}`}).
              </span>
              <Button onClick={() => setBundle({ resume: run })}>Tiếp tục</Button>
            </div>
          </Alert>
        );
      })}
      <div className="overflow-x-auto rounded-control border border-border bg-surface">
        <table className="w-full text-left text-body" aria-label="Loại dữ liệu nạp">
          <thead className="bg-canvas text-caption text-fg-muted">
            <tr>
              <th className="px-3 py-2 font-semibold">Thứ tự</th>
              <th className="px-3 py-2 font-semibold">Loại nạp</th>
              <th className="px-3 py-2 font-semibold">Mô tả</th>
              <th className="px-3 py-2 font-semibold">Cần có trước</th>
              <th className="px-3 py-2 font-semibold">Trạng thái</th>
              <th className="px-3 py-2 font-semibold">Lần nạp gần nhất</th>
              <th className="px-3 py-2 font-semibold">
                <span className="sr-only">Thao tác</span>
              </th>
            </tr>
          </thead>
          <tbody>
            {IMPORT_KIND_ROWS.map((row, index) => {
              const config = row.kind ? kindConfig(row.kind) : null;
              return (
                <tr key={row.title} className="border-t border-border align-top">
                  <td className="px-3 py-3 text-fg-muted">{index + 1}</td>
                  <td className="px-3 py-3 font-semibold whitespace-nowrap">{row.title}</td>
                  <td className="px-3 py-3 text-fg-muted">{row.description}</td>
                  <td className="px-3 py-3 text-fg-muted">
                    {row.needs}
                    {/* QT-L5: loại cần nạp trước mà chưa nạp lần nào thì nêu ra (đang tải, lỗi: không kết luận). */}
                    {missingPrerequisites(row, loadedKinds).length > 0 && (
                      <span className="mt-1 block">
                        <Tag tone="warning">
                          Chưa nạp: {missingPrerequisites(row, loadedKinds).join(', ')}
                        </Tag>
                      </span>
                    )}
                  </td>
                  <td className="px-3 py-3 whitespace-nowrap">
                    {config ? 'Sẵn sàng' : <span className="text-fg-muted">Sắp có</span>}
                  </td>
                  <td className="px-3 py-3 whitespace-nowrap">
                    {row.kind && lastByKind.get(row.kind) ? (
                      <span className="flex flex-col">
                        <span className="tabular">
                          {formatDateTime(lastByKind.get(row.kind)?.at)}
                        </span>
                        <span className="text-caption text-fg-muted">
                          {importLastText(lastByKind.get(row.kind))}
                        </span>
                      </span>
                    ) : (
                      // Đang tải hoặc lỗi thì không ghi «Chưa nạp» (sai sự thật, Tester 21:47).
                      <span className="text-fg-muted">
                        {!row.kind
                          ? '—'
                          : last.isPending
                            ? 'Đang tải…'
                            : last.isError
                              ? 'Không tải được'
                              : importLastText(undefined)}
                      </span>
                    )}
                  </td>
                  <td className="px-3 py-3">
                    {/* Hai cột nút bề rộng cố định, căn mép trái: nhìn dọc xuống các dòng thẳng hàng. */}
                    <div className="grid w-52 grid-cols-1 gap-2 whitespace-nowrap xl:w-[24.5rem] xl:grid-cols-[10rem_14rem]">
                      {config ? (
                        <Button
                          fullWidth
                          variant="secondary"
                          icon="download"
                          aria-label={`Tải file mẫu ${row.title.toLowerCase()}`}
                          onClick={() =>
                            downloadText(
                              `mau-${config.kind.toLowerCase()}.csv`,
                              sampleCsvText(config),
                            )
                          }
                        >
                          Tải file mẫu
                        </Button>
                      ) : (
                        <span aria-hidden="true" className="hidden xl:block" />
                      )}
                      <Button
                        fullWidth
                        variant="primary"
                        icon="upload"
                        disabled={!config}
                        onClick={() => config && setOpen(config)}
                      >
                        Nhập {row.title.toLowerCase()}
                      </Button>
                    </div>
                  </td>
                </tr>
              );
            })}
          </tbody>
        </table>
      </div>
      {bundle && (
        <BundleImportDialog
          open
          resume={bundle.resume}
          onOpenChange={(next) => {
            if (!next) {
              setBundle(null);
              void runs.refetch();
            }
          }}
        />
      )}
      <ExportCheckDialog open={exporting} onOpenChange={setExporting} />
      {open && (
        <ImportDataDialog config={open} open onOpenChange={(next) => !next && setOpen(null)} />
      )}
    </PageFrame>
  );
}
