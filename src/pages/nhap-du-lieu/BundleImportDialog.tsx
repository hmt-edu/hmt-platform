// QT-18 «Nạp cả bộ» (KHO 3.6c, anh chốt 08/12 23:49: không chờ Design, dựng theo khuôn hộp nhiều bước K4b của QT-18).
// Một file xlsx nhiều tab, nạp theo thứ tự cố định của máy chủ, cắt lô theo import_max_rows. Dòng sai không chặn: đánh dấu Lỗi,
// dòng phụ thuộc Hoãn. Đóng trang giữa chừng thì lần sau chọn lại đúng file, máy chủ trả lần nạp dở và nạp nốt từ lô đã dừng.
// Bốn bước: Chọn file → Xem trước (chưa ghi gì) → Đang nạp → Kết quả (đối soát với tab DOI_SOAT, tải danh sách cần sửa).
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { useMemo, useRef, useState, type DragEvent } from 'react';
import { errorOf, useDb, useIntSetting } from '../../lib/db';
import { Button } from '../../ui/Button';
import { StepDialog } from '../../ui/Dialogs';
import { Alert, Spinner } from '../../ui/Feedback';
import { Icon } from '../../ui/icons';
import { cn } from '../../ui/cn';
import { downloadText } from '../lead/csv';
import {
  batchCount,
  batchOffsets,
  bundleTotals,
  kindTitle,
  previewOfTab,
  planBundle,
  problemsCsv,
  type BundlePlan,
  type TabPreview,
} from './bundleLogic';
import {
  LineTable,
  PreviewTable,
  ProgressList,
  ReconcileBlock,
  ReportTable,
  TabListTable,
  type PreviewFilter,
} from './BundleImportParts';
import { passwordsCsv, type ImportResult } from './importFile';
import {
  importBatch,
  importExportCheckAll,
  importReconcile,
  importRunFinish,
  importRunOpen,
  importRunOrder,
  importRunProblems,
  logExportCheck,
  newExportSalt,
  previewBatch,
  type OpenRun,
  type RunReport,
} from './useBundleImport';

const STEPS = ['Chọn file', 'Xem trước', 'Đang nạp', 'Kết quả'];
const PAGE_SIZE = 50;

export function BundleImportDialog(props: {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  /** Lần nạp dở bấm «Tiếp tục» từ trang: nhắc chọn lại đúng file. */
  resume: OpenRun | null;
}) {
  return props.open ? <BundleForm {...props} /> : null;
}

function BundleForm({
  open,
  onOpenChange,
  resume,
}: {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  resume: OpenRun | null;
}) {
  const supabase = useDb();
  const queryClient = useQueryClient();
  const maxRows = useIntSetting('import_max_rows');
  const pageMax = useIntSetting('list_page_size_max');
  const order = useQuery({
    queryKey: ['import-run-order'],
    queryFn: () => importRunOrder(supabase),
    staleTime: Infinity,
  });
  const [step, setStep] = useState(0);
  const [file, setFile] = useState<{ name: string; plan: BundlePlan } | null>(null);
  const [fileError, setFileError] = useState<string | null>(null);
  const [reading, setReading] = useState(false);
  const [dragging, setDragging] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [checking, setChecking] = useState<string | null>(null);
  const [previews, setPreviews] = useState<TabPreview[] | null>(null);
  const [filter, setFilter] = useState<PreviewFilter>(null);
  const [page, setPage] = useState(1);
  const [run, setRun] = useState<{ id: string; resumed: boolean } | null>(null);
  const [done, setDone] = useState<Record<string, number>>({});
  const [current, setCurrent] = useState<{ kind: string; batch: number } | null>(null);
  const [report, setReport] = useState<RunReport | null>(null);
  const [passwords, setPasswords] = useState<{ username: string; password: string }[]>([]);
  const [passwordsSaved, setPasswordsSaved] = useState(false);
  const [downloading, setDownloading] = useState(false);
  const input = useRef<HTMLInputElement>(null);

  const plan = file?.plan ?? null;
  const blocked = plan !== null && plan.tabs.some((t) => t.missing.length > 0);

  async function readFile(picked: File | undefined) {
    if (!picked) return;
    setFileError(null);
    setReading(true);
    try {
      if (!/\.xlsx$/i.test(picked.name))
        throw new Error('Chỉ nhận file Excel .xlsx (một file nhiều tab).');
      // Bộ đọc xlsx chỉ tải khi Admin chọn file (tải lười); thứ tự tab lấy từ máy chủ, chưa có thì chờ.
      const [{ readXlsx }, runOrder] = await Promise.all([
        import('./xlsxRead'),
        order.data ??
          queryClient.fetchQuery({
            queryKey: ['import-run-order'],
            queryFn: () => importRunOrder(supabase),
          }),
      ]);
      const sheets = await readXlsx(await picked.arrayBuffer()).catch(() => {
        throw new Error(
          'File không đọc được. Mở file trong Excel, lưu lại dạng .xlsx rồi chọn lại.',
        );
      });
      const next = planBundle(sheets, runOrder);
      if (next.tabs.length === 0)
        throw new Error('File không có tab nào nhận ra được (ví dụ 01_PHUHUYNH, 02_HOCSINH).');
      setFile({ name: picked.name, plan: next });
      setPreviews(null);
    } catch (e) {
      setFile(null);
      setFileError(e instanceof Error ? e.message : 'Không đọc được file.');
    } finally {
      setReading(false);
    }
  }

  function onDrop(event: DragEvent<HTMLLabelElement>) {
    event.preventDefault();
    setDragging(false);
    void readFile(event.dataTransfer.files[0]);
  }

  /** Bước 2: xem trước từng tab, cắt lô như lúc nạp; không ghi gì. */
  async function runPreview() {
    if (!file || maxRows === null) return;
    setBusy(true);
    setError(null);
    setFilter(null);
    setPage(1);
    try {
      const out: TabPreview[] = [];
      for (const tab of file.plan.tabs) {
        setChecking(tab.title);
        const parts: ImportResult[] = [];
        for (const offset of batchOffsets(tab.rows.length, 0, maxRows))
          parts.push(
            await previewBatch(
              supabase,
              tab.kind,
              tab.rows.slice(offset, offset + maxRows),
              file.name,
            ),
          );
        out.push(previewOfTab(file.plan, tab.kind, parts));
      }
      setPreviews(out);
    } catch (e) {
      setError(errorOf(e).message);
    } finally {
      setChecking(null);
      setBusy(false);
    }
  }

  /** Bước 3: mở (hoặc tiếp tục) lần nạp, nạp từng lô theo thứ tự, rồi đối soát và đóng lần nạp. */
  async function runImport() {
    if (!file || maxRows === null) return;
    setBusy(true);
    setError(null);
    try {
      const opened = await importRunOpen(supabase, file.name, bundleTotals(file.plan));
      setRun({ id: opened.id, resumed: opened.resumed });
      const doneNow: Record<string, number> = {};
      for (const tab of file.plan.tabs) doneNow[tab.kind] = opened.progress[tab.kind]?.done ?? 0;
      setDone({ ...doneNow });
      for (const tab of file.plan.tabs) {
        for (const offset of batchOffsets(tab.rows.length, doneNow[tab.kind] ?? 0, maxRows)) {
          setCurrent({ kind: tab.kind, batch: Math.floor(offset / maxRows) + 1 });
          const rows = tab.rows.slice(offset, offset + maxRows);
          const result = await importBatch(supabase, opened.id, tab.kind, offset, rows, file.name);
          if (result.passwords?.length) setPasswords((p) => [...p, ...(result.passwords ?? [])]);
          doneNow[tab.kind] = result.progress.done;
          setDone({ ...doneNow });
        }
      }
      setCurrent(null);
      if (file.plan.reconcile) await importReconcile(supabase, file.plan.reconcile, opened.id);
      setReport(await importRunFinish(supabase, opened.id));
      setStep(3);
      void queryClient.invalidateQueries({ queryKey: ['import-runs-open'] });
    } catch (e) {
      setError(errorOf(e).message);
    } finally {
      setBusy(false);
    }
  }

  async function downloadProblems() {
    if (!file || !run || pageMax === null) return;
    setDownloading(true);
    setError(null);
    try {
      const rows = await importRunProblems(supabase, run.id, pageMax);
      downloadText(
        `can-sua-${file.name.replace(/\.xlsx$/i, '')}.csv`,
        problemsCsv(file.plan, rows),
      );
    } catch (e) {
      setError(errorOf(e).message);
    } finally {
      setDownloading(false);
    }
  }

  const filtered = useMemo(() => {
    if (!previews || !filter) return [];
    return (previews.find((p) => p.kind === filter.kind)?.lines ?? []).filter((r) =>
      filter.status === 'CHO' ? r.waiting : !r.waiting && r.status === filter.status,
    );
  }, [previews, filter]);

  const problems = report ? report.tabs.reduce((a, t) => a + t.errors + t.deferred, 0) : 0;
  const passwordsPending = passwords.length > 0 && !passwordsSaved;
  const canNext =
    step === 0
      ? plan !== null && !blocked && maxRows !== null && !reading
      : step === 1
        ? previews !== null && !busy
        : step === 2
          ? !busy && error !== null
          : !passwordsPending;

  return (
    <StepDialog
      open={open}
      onOpenChange={onOpenChange}
      title="Nạp cả bộ (file xlsx)"
      steps={STEPS}
      step={step}
      onStepChange={(next) => {
        setError(null);
        if (step === 0 && next === 1) {
          setStep(1);
          void runPreview();
          return;
        }
        if (step === 1 && next === 2) {
          setStep(2);
          void runImport();
          return;
        }
        // Bước Đang nạp: nút chính là «Thử lại» khi lô vừa rồi lỗi (máy chủ nạp tiếp từ lô đã dừng).
        if (step === 2 && next === 3) {
          void runImport();
          return;
        }
        if (step === 1 && next === 0) setPreviews(null);
        setStep(next);
      }}
      canNext={canNext}
      onFinish={() => onOpenChange(false)}
      finishLabel="Xong"
      nextLabel={step === 0 ? 'Xem trước' : step === 1 ? 'Nạp tất cả' : 'Thử lại'}
      backLabel={step === 1 ? 'Đổi file' : 'Quay lại'}
      hideBack={step >= 2}
      hideCancel={step === 3}
      locked={passwordsPending}
      busy={busy}
    >
      {step === 0 && (
        <div className="flex flex-col gap-2">
          {resume && (
            <Alert tone="info">
              Chọn lại đúng file <b>{resume.file_name}</b> để nạp nốt lần nạp chưa xong.
            </Alert>
          )}
          <label
            htmlFor="bundle-import-file"
            onDragOver={(e) => {
              e.preventDefault();
              setDragging(true);
            }}
            onDragLeave={() => setDragging(false)}
            onDrop={onDrop}
            className={cn(
              'flex min-h-[140px] cursor-pointer flex-col items-center justify-center gap-1 rounded-control border border-dashed border-border-strong bg-canvas px-3 py-6 text-center',
              dragging && 'bg-hover',
            )}
          >
            <Icon name="upload" size={24} />
            <span>
              Kéo file xlsx vào đây, hoặc <span className="text-link underline">chọn file</span>
            </span>
            {file && (
              <span className="text-caption text-fg-muted">
                {file.name}
                {file.plan.branches.length > 0 && ` · Cơ sở: ${file.plan.branches.join(', ')}`}
              </span>
            )}
          </label>
          <input
            ref={input}
            id="bundle-import-file"
            type="file"
            accept=".xlsx,application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
            aria-label="Chọn file xlsx"
            className="sr-only"
            onChange={(e) => {
              void readFile(e.target.files?.[0]);
              e.target.value = '';
            }}
          />
          {reading && <Spinner label="Đang đọc file…" />}
          {fileError && <Alert tone="danger">{fileError}</Alert>}
          {plan && <TabListTable plan={plan} />}
          {blocked && (
            <Alert tone="danger">Có tab thiếu cột bắt buộc. Sửa file rồi chọn lại.</Alert>
          )}
        </div>
      )}

      {step === 1 && (
        <div className="flex flex-col gap-3">
          {checking && <Spinner label={`Đang kiểm tab ${checking}…`} />}
          {previews && (
            <>
              <PreviewTable
                previews={previews}
                filter={filter}
                onFilter={(f) => {
                  setFilter(f);
                  setPage(1);
                }}
              />
              <p className="text-caption text-fg-muted">
                Chưa ghi gì ở bước này. Bấm số để xem các dòng.
              </p>
              {previews.some((p) => p.waiting > 0) && (
                <Alert tone="info">
                  «Chờ tab trước»: dòng cần dữ liệu của tab đứng trước trong file (người phụ trách,
                  phụ huynh, học sinh, lớp…); bước này chưa ghi gì nên chưa thấy, lúc nạp tất cả tab
                  trước vào trước rồi mới kiểm dòng này, nên không tính vào Lỗi, Hoãn.
                </Alert>
              )}
              {filter && (
                <LineTable lines={filtered} page={page} pageSize={PAGE_SIZE} onPage={setPage} />
              )}
            </>
          )}
          {error && <Alert tone="danger">{error}</Alert>}
        </div>
      )}

      {step === 2 && plan && maxRows !== null && (
        <div className="flex flex-col gap-3">
          {run?.resumed && (
            <Alert tone="info">Tiếp tục lần nạp chưa xong: nạp nốt từ lô đã dừng.</Alert>
          )}
          <ProgressList plan={plan} done={done} current={current} maxRows={maxRows} />
          {current && (
            <Spinner
              label={`${kindTitle(current.kind)} · lô ${current.batch}/${batchCount(plan.tabs.find((t) => t.kind === current.kind)?.rows.length ?? 0, maxRows)}`}
            />
          )}
          <p className="text-caption text-fg-muted">
            Có thể đóng trang, lần sau bấm Tiếp tục để nạp nốt.
          </p>
          <PasswordsNotice
            passwords={passwords}
            saved={passwordsSaved}
            onSaved={() => setPasswordsSaved(true)}
          />
          {error && <Alert tone="danger">{error}</Alert>}
        </div>
      )}

      {step === 3 && report && (
        <div className="flex flex-col gap-3">
          <ReportTable report={report} />
          <PasswordsNotice
            passwords={passwords}
            saved={passwordsSaved}
            onSaved={() => setPasswordsSaved(true)}
          />
          {problems > 0 && (
            <>
              <Alert tone="warning">
                Cơ sở chưa nên dùng chính thức cho tới khi danh sách cần sửa còn 0 dòng hoặc Admin
                duyệt phần còn lại.
              </Alert>
              <div>
                <Button
                  icon="download"
                  loading={downloading}
                  onClick={() => void downloadProblems()}
                >
                  Tải danh sách cần sửa ({problems})
                </Button>
              </div>
            </>
          )}
          <ReconcileBlock report={report} />
          <ReconcileTools
            report={report}
            branches={plan?.branches ?? []}
            onDownloadReconcile={() =>
              downloadText(
                `doi-soat-${file?.name.replace(/\.xlsx$/i, '') ?? report.id}.json`,
                JSON.stringify(report.reconcile, null, 2),
                'application/json;charset=utf-8',
              )
            }
            onExport={async (salt) => {
              const result = await importExportCheckAll(supabase, plan?.branches ?? [], salt);
              await logExportCheck(supabase, plan?.branches ?? [], result.rowCount);
              downloadText(
                `kiem-tra-doi-soat-${(plan?.branches ?? []).join('-').toLowerCase()}.json`,
                JSON.stringify(result, null, 2),
                'application/json;charset=utf-8',
              );
            }}
          />
          {error && <Alert tone="danger">{error}</Alert>}
        </div>
      )}
    </StepDialog>
  );
}

/**
 * Đối soát sau nạp (Admin): tải JSON kết quả đối soát của lượt nạp vừa rồi, và «Xuất kiểm tra đối soát» (mig 870) với muối ngẫu nhiên.
 * Muối chỉ giữ trong bộ nhớ, hiện MỘT lần để người kiểm dùng lại khi đối chiếu; không lưu, không vào file, không vào nhật ký xuất.
 */
function ReconcileTools({
  report,
  branches,
  onDownloadReconcile,
  onExport,
}: {
  report: RunReport;
  branches: string[];
  onDownloadReconcile: () => void;
  onExport: (salt: string) => Promise<void>;
}) {
  const [salt, setSalt] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState<string | null>(null);
  async function run() {
    const fresh = newExportSalt();
    setBusy(true);
    setErr(null);
    setSalt(null);
    try {
      await onExport(fresh);
      setSalt(fresh);
    } catch (e) {
      setErr(errorOf(e).message);
    } finally {
      setBusy(false);
    }
  }
  return (
    <section className="flex flex-col gap-2" aria-label="Kiểm tra chéo sau nạp">
      <b>Kiểm tra chéo sau nạp</b>
      <div className="flex flex-wrap gap-2">
        {report.reconcile && (
          <Button icon="download" onClick={onDownloadReconcile}>
            Tải JSON đối soát
          </Button>
        )}
        <Button
          icon="download"
          loading={busy}
          disabled={branches.length === 0}
          onClick={() => void run()}
        >
          Xuất kiểm tra đối soát
        </Button>
      </div>
      {branches.length === 0 && (
        <span className="text-caption text-fg-muted">
          File không có cột co_so nên chưa biết xuất cho cơ sở nào.
        </span>
      )}
      {err && <Alert tone="danger">{err}</Alert>}
      {salt && (
        <Alert tone="warning">
          Muối của lần xuất này (chỉ hiện <b>một lần</b>, không lưu ở đâu, không nằm trong file):{' '}
          <code className="font-mono">{salt}</code>. Ghi lại ngay để người kiểm dùng khi đối chiếu.
          <div className="mt-2">
            <Button onClick={() => setSalt(null)}>Đã ghi lại, ẩn muối</Button>
          </div>
        </Alert>
      )}
    </section>
  );
}

/** Mật khẩu tạm của tab Người dùng chỉ hiện một lần (như nạp từng loại): chưa tải thì chưa đóng được hộp. */
function PasswordsNotice({
  passwords,
  saved,
  onSaved,
}: {
  passwords: { username: string; password: string }[];
  saved: boolean;
  onSaved: () => void;
}) {
  if (passwords.length === 0) return null;
  return (
    <Alert tone="warning">
      Mật khẩu tạm của {passwords.length} tài khoản chỉ hiện <b>một lần</b>, không lưu ở đâu. Tải
      file ngay để giao từng người; người dùng phải đổi mật khẩu ở lần đăng nhập đầu. Chưa tải thì
      chưa đóng được hộp này.
      <div className="mt-2">
        <Button
          icon="download"
          onClick={() => {
            downloadText('mat-khau-tam.csv', passwordsCsv(passwords));
            onSaved();
          }}
        >
          Tải file mật khẩu tạm
        </Button>
        {saved && <span className="ml-2 text-caption">Đã tải.</span>}
      </div>
    </Alert>
  );
}
