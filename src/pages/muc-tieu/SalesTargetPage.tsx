// CH-10 Cấu hình › Mục tiêu tháng (canvas «HMT Mục tiêu tháng»: MT01 nhập và sửa, MT02 tháng chưa nhập; Q-66, Q-89).
// Trưởng cơ sở nhập mục tiêu từng nhân viên Tuyển sinh, CSKH của cơ sở mình × 3 loại; Ban giám đốc, Admin chọn cơ sở ở góc trên.
// Một lần gọi đọc cả bảng (get_sales_targets); tổng cơ sở cộng ngay trên bản nháp; lưu một lần gọi save_sales_targets
// (DB kiểm quyền, kiểm số và ghi nhật ký). Cột «tháng trước đã đạt» chỉ để tham khảo.
import { useState } from 'react';
import { errorOf, useDb } from '../../lib/db';
import { formatDate, formatNumber, formatTime, parseMoney } from '../../lib/format';
import { vnDayBounds } from '../../lib/vnDay';
import { useAccess } from '../../nav/AccessContext';
import { Button, IconButton } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { UnsavedGuard } from '../../ui/Dialogs';
import { Alert, Spinner, StateView } from '../../ui/Feedback';
import { INPUT_CELL_CLASS } from '../../ui/Field';
import { LineTable, type LineColumn } from '../../ui/LineTable';
import { PageFrame, PageHeader } from '../../ui/PageHeader';
import { cn } from '../../ui/cn';
import { useToast } from '../../ui/toastContext';
import { SalesTargetHistoryDialog } from './SalesTargetHistoryDialog';
import {
  achievedTotals,
  addMonths,
  draftFromPrevious,
  draftFromSaved,
  draftTotals,
  emptyDraft,
  formatRate,
  monthEnded,
  monthLabel,
  monthStart,
  parseCount,
  parseRate,
  rowChanged,
  savePayload,
  type Draft,
  type SalesTargetData,
  type SalesTargetRow,
  type TargetKind,
} from './salesTargetLogic';
import { saveSalesTargets, useSalesTargets } from './useSalesTargets';

export function SalesTargetPage() {
  const access = useAccess();
  const today = vnDayBounds().dateKey;
  // Kịch bản bước 1: màn mở sẵn tháng kế tiếp.
  const [month, setMonth] = useState(() => addMonths(monthStart(today), 1));
  const branchId = access.branchFilter ?? access.defaultBranchId;
  const branch = access.teachingBranches.find((b) => b.id === branchId);
  const branchName = branch ? `${branch.code} · ${branch.name}` : '';
  const query = useSalesTargets(month, branchId);
  const [history, setHistory] = useState(false);

  return (
    <PageFrame>
      <PageHeader
        title="Mục tiêu tháng"
        actions={
          <Button icon="history" onClick={() => setHistory(true)} disabled={!branchId}>
            Lịch sử thay đổi
          </Button>
        }
      />
      {access.seesAllBranches && access.branchFilter === null && branch ? (
        <Alert tone="info">
          Đang xem {branchName}. Chọn cơ sở ở góc trên để nhập mục tiêu cho cơ sở khác.
        </Alert>
      ) : null}
      {query.isError ? (
        <StateView
          kind="error"
          title="Không tải được mục tiêu tháng"
          actions={<Button onClick={() => void query.refetch()}>Thử lại</Button>}
        >
          {errorOf(query.error).message}
        </StateView>
      ) : !query.data || !branchId ? (
        <Spinner label="Đang tải mục tiêu…" />
      ) : (
        <TargetBoard
          // Đổi tháng hoặc cơ sở thì dựng lại bản nháp từ số đã lưu.
          key={`${branchId}:${query.data.month}:${query.data.last_saved_at ?? ''}`}
          data={query.data}
          branchId={branchId}
          branchCode={branch?.code ?? ''}
          today={today}
          onMonth={setMonth}
          onSaved={() => void query.refetch()}
        />
      )}
      <SalesTargetHistoryDialog
        open={history}
        onOpenChange={setHistory}
        branchId={branchId}
        branchName={branchName}
      />
    </PageFrame>
  );
}

function TargetBoard({
  data,
  branchId,
  branchCode,
  today,
  onMonth,
  onSaved,
}: {
  data: SalesTargetData;
  branchId: string;
  branchCode: string;
  today: string;
  onMonth: (month: string) => void;
  onSaved: () => void;
}) {
  const supabase = useDb();
  const toast = useToast();
  const saved = draftFromSaved(data.rows);
  const [draft, setDraft] = useState<Draft>(saved);
  // Tháng chưa có mục tiêu: màn trống (MT02) cho tới khi chọn Chép hoặc Nhập từ đầu.
  const [editing, setEditing] = useState(data.has_targets);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  // Ô tỉ lệ gõ sai (rà soát 13:09): giữ chữ để người dùng sửa, khoá Lưu cho tới khi hết ô sai.
  const [badRates, setBadRates] = useState<ReadonlySet<string>>(new Set());
  const prevLabel = monthLabel(data.prev_month);
  const payload = savePayload(data.rows, draft);
  const dirty = payload.length > 0;
  const totals = draftTotals(draft, data.rows);
  const done = achievedTotals(data.rows);

  const setCell = (userId: string, kind: TargetKind, value: number | null) =>
    setDraft((d) => ({ ...d, [userId]: { ...d[userId]!, [kind]: value } }));

  const copyPrevious = () => {
    setDraft(draftFromPrevious(data.rows));
    setBadRates(new Set()); // ô được viết lại theo tháng trước
    setEditing(true);
  };

  const save = async () => {
    setBusy(true);
    setError(null);
    try {
      await saveSalesTargets(supabase, data.month, branchId, payload);
      toast({ title: `Đã lưu mục tiêu tháng ${monthLabel(data.month)} cho ${branchCode}` });
      onSaved();
    } catch (e) {
      setError(errorOf(e).message);
    } finally {
      setBusy(false);
    }
  };

  const monthBar = (
    <div className="flex flex-wrap items-center gap-3">
      <div className="inline-flex h-control items-center rounded-control border border-border bg-surface">
        <IconButton
          icon="chevronLeft"
          label="Tháng trước"
          disabled={dirty}
          onClick={() => onMonth(addMonths(data.month, -1))}
        />
        <b className="min-w-32 px-2 text-center text-body">Tháng {monthLabel(data.month)}</b>
        <IconButton
          icon="chevronRight"
          label="Tháng sau"
          disabled={dirty}
          onClick={() => onMonth(addMonths(data.month, 1))}
        />
      </div>
      {!editing ? (
        <Tag>Chưa nhập</Tag>
      ) : dirty ? (
        <Tag tone="warning">Có thay đổi chưa lưu</Tag>
      ) : null}
      {data.last_saved_at ? (
        <span className="text-caption text-fg-muted">
          Lưu lần cuối {formatDate(data.last_saved_at)} {formatTime(data.last_saved_at)}
          {data.last_saved_by ? ` bởi ${data.last_saved_by}` : ''}
        </span>
      ) : null}
      <span className="flex-1" />
      {editing && data.prev_has_targets ? (
        <Button onClick={copyPrevious}>Chép từ tháng trước</Button>
      ) : null}
    </div>
  );

  if (!editing) {
    return (
      <div className="flex flex-col gap-4">
        {monthBar}
        <StateView
          kind="empty"
          title={`Tháng ${monthLabel(data.month)} chưa có mục tiêu`}
          actions={
            <>
              {data.prev_has_targets ? (
                <Button variant="primary" onClick={copyPrevious}>
                  Chép từ tháng {prevLabel}
                </Button>
              ) : null}
              <Button
                variant={data.prev_has_targets ? 'secondary' : 'primary'}
                onClick={() => {
                  setDraft(emptyDraft(data.rows));
                  setEditing(true);
                }}
              >
                Nhập từ đầu
              </Button>
            </>
          }
        >
          Báo cáo sẽ không tính % đạt cho tháng này cho tới khi có mục tiêu. Chép từ tháng trước rồi
          chỉnh, hoặc nhập từ đầu.
        </StateView>
      </div>
    );
  }

  const money = (row: SalesTargetRow, kind: 'DS_MOI' | 'DS_TAI_TUC', label: string) => (
    <input
      aria-label={`${label} của ${row.name}`}
      inputMode="numeric"
      autoComplete="off"
      className={cn(INPUT_CELL_CLASS, 'tabular w-32 text-right')}
      value={draft[row.user_id]?.[kind] == null ? '' : formatNumber(draft[row.user_id]![kind]!)}
      onChange={(e) => setCell(row.user_id, kind, parseMoney(e.target.value))}
    />
  );

  const columns: LineColumn<SalesTargetRow>[] = [
    {
      key: 'name',
      header: 'Nhân viên',
      cell: (r) => (
        <div>
          <b>{r.name}</b>
          {r.role_name ? <div className="text-caption text-fg-muted">{r.role_name}</div> : null}
        </div>
      ),
    },
    {
      key: 'hs',
      header: 'HS mới',
      align: 'right',
      cell: (r) => (
        <input
          aria-label={`HS mới của ${r.name}`}
          inputMode="numeric"
          autoComplete="off"
          className={cn(INPUT_CELL_CLASS, 'tabular w-20 text-right')}
          value={draft[r.user_id]?.HS_MOI ?? ''}
          onChange={(e) => setCell(r.user_id, 'HS_MOI', parseCount(e.target.value))}
        />
      ),
    },
    {
      key: 'ds_moi',
      header: 'Doanh số mới (đ)',
      align: 'right',
      cell: (r) => money(r, 'DS_MOI', 'DS mới'),
    },
    {
      // Mig 1075 (BC-3, bản mẫu 24/12 anh duyệt): mục tiêu thứ tư, %, một chữ số lẻ.
      key: 'tl',
      header: 'Tỉ lệ tái tục (%)',
      align: 'right',
      cell: (r) => (
        <RateInput
          label={`Tỉ lệ tái tục của ${r.name}`}
          value={draft[r.user_id]?.TI_LE_TAI_TUC ?? null}
          onChange={(v) => setCell(r.user_id, 'TI_LE_TAI_TUC', v)}
          onValid={(ok) =>
            setBadRates((b) => {
              if (ok !== b.has(r.user_id)) return b;
              const n = new Set(b);
              if (ok) n.delete(r.user_id);
              else n.add(r.user_id);
              return n;
            })
          }
        />
      ),
    },
    {
      key: 'ds_tt',
      header: 'Doanh số tái tục (đ)',
      align: 'right',
      cell: (r) => money(r, 'DS_TAI_TUC', 'DS tái tục'),
    },
    {
      // Mig 1075: số em đến lượt tái tục tháng này, là trọng số của tỉ lệ cơ sở.
      key: 'due',
      header: `Em đến lượt T${Number(data.month.slice(5, 7))}`,
      align: 'right',
      cell: (r) => <span className="tabular">{formatNumber(r.renew?.due ?? 0)}</span>,
    },
    {
      key: 'done',
      header: `Tháng ${prevLabel} đã đạt`,
      align: 'right',
      cell: (r) => (
        <span className="tabular text-caption text-fg-muted">
          {achievedText(
            r.achieved.hs_moi,
            r.achieved.ds_moi,
            r.achieved.ti_le_tai_tuc ?? null,
            r.achieved.ds_tai_tuc,
          )}
        </span>
      ),
    },
  ];

  return (
    <div className="flex flex-col gap-4">
      <UnsavedGuard when={dirty} />
      {monthBar}
      {monthEnded(data.month, today) ? (
        <Alert tone="warning">Tháng đã kết thúc, sửa sẽ đổi % đạt trên báo cáo.</Alert>
      ) : null}
      <div className="grid gap-4 md:grid-cols-2 xl:grid-cols-4">
        <Kpi
          label="Học sinh mới · tổng cơ sở"
          value={formatNumber(totals.HS_MOI)}
          note={`Tháng ${prevLabel} đạt ${formatNumber(done.hs_moi)}`}
        />
        <Kpi
          label="Doanh số mới · tổng cơ sở"
          value={`${formatNumber(totals.DS_MOI)} đ`}
          note={`Tháng ${prevLabel} đạt ${formatNumber(done.ds_moi)} đ`}
        />
        <Kpi
          label="Tỉ lệ tái tục · cơ sở"
          value={totals.TI_LE_TAI_TUC === null ? '—' : `${formatRate(totals.TI_LE_TAI_TUC)}%`}
          note={`Tháng ${prevLabel} đạt ${done.ti_le_tai_tuc === null ? '—' : `${formatRate(done.ti_le_tai_tuc)}%`}`}
        />
        <Kpi
          label="Doanh số tái tục · tổng cơ sở"
          value={`${formatNumber(totals.DS_TAI_TUC)} đ`}
          note={`Tháng ${prevLabel} đạt ${formatNumber(done.ds_tai_tuc)} đ`}
        />
      </div>
      <section className="flex flex-col rounded-box border border-border bg-surface">
        <LineTable
          caption={`Mục tiêu tháng ${monthLabel(data.month)} theo nhân viên`}
          columns={columns}
          rows={data.rows}
          rowKey={(r) => r.user_id}
          rowLabel={(r) => r.name}
          rowClassName={(r) => (rowChanged(r, draft) ? 'bg-brand-50' : undefined)}
          empty={
            <p className="p-4 text-body text-fg-muted">
              Cơ sở chưa có nhân viên Tuyển sinh hay Chăm sóc khách hàng đang làm.
            </p>
          }
          foot={{
            name: 'Tổng cơ sở (tự cộng)',
            hs: <span className="tabular">{formatNumber(totals.HS_MOI)}</span>,
            ds_moi: <span className="tabular">{formatNumber(totals.DS_MOI)}</span>,
            tl: (
              <span className="tabular">
                {totals.TI_LE_TAI_TUC === null ? '—' : `${formatRate(totals.TI_LE_TAI_TUC)}%`}
              </span>
            ),
            due: (
              <span className="tabular">
                {formatNumber(data.rows.reduce((n, r) => n + (r.renew?.due ?? 0), 0))}
              </span>
            ),
            ds_tt: <span className="tabular">{formatNumber(totals.DS_TAI_TUC)}</span>,
            done: (
              <span className="tabular text-caption text-fg-muted">
                {achievedText(done.hs_moi, done.ds_moi, done.ti_le_tai_tuc, done.ds_tai_tuc)}
              </span>
            ),
          }}
        />
        {badRates.size > 0 ? (
          <div className="px-4 pt-3">
            <Alert tone="danger">{RATE_INVALID_TEXT}</Alert>
          </div>
        ) : null}
        {error ? (
          <div className="px-4 pt-3">
            <Alert tone="danger">{error}</Alert>
          </div>
        ) : null}
        <div className="flex flex-wrap items-center justify-end gap-3 border-t border-border px-4 py-3">
          <span className="mr-auto text-caption text-fg-muted">
            Ô để trống tính là 0. Tỉ lệ tái tục của cơ sở tính theo số em đến lượt của từng người,
            không cộng phần trăm. Mục tiêu dùng cho Báo cáo Khối Kinh doanh (% đạt, vạch tiến độ).
          </span>
          <Button
            disabled={(!dirty && data.has_targets) || busy}
            onClick={() => {
              setDraft(saved);
              setBadRates(new Set());
              setError(null);
              // Tháng chưa từng lưu: huỷ thì về màn trống (MT02).
              if (!data.has_targets) setEditing(false);
            }}
          >
            Huỷ thay đổi
          </Button>
          <Button
            variant="primary"
            loading={busy}
            disabled={!dirty || badRates.size > 0}
            onClick={() => void save()}
          >
            Lưu mục tiêu
          </Button>
        </div>
      </section>
      <p className="text-caption text-fg-muted">
        Danh sách gồm nhân viên Tuyển sinh và Chăm sóc khách hàng đang làm ở {branchCode}. Nhân viên
        mới vào trong tháng tự thêm dòng. Trưởng cơ sở chỉ nhập cho cơ sở mình; Ban giám đốc chọn cơ
        sở ở góc trên.
      </p>
    </div>
  );
}

function achievedText(hs: number, dsMoi: number, rate: number | null, dsTt: number): string {
  const rateText = rate === null ? '—' : `${formatRate(rate)}%`;
  return `${formatNumber(hs)} HS · ${formatNumber(dsMoi)} · ${rateText} · ${formatNumber(dsTt)}`;
}

/** Câu báo khi có ô tỉ lệ gõ sai. */
const RATE_INVALID_TEXT =
  'Ô Tỉ lệ tái tục gõ sai: nhập số từ 0 đến 100, tối đa một chữ số lẻ (ví dụ 85 hoặc 85,5).';

/**
 * Ô nhập tỉ lệ %: giữ chữ đang gõ. Chữ hợp lệ thì báo phần nghìn lên bản nháp; chữ sai thì viền đỏ, báo sai lên trang
 * (không cắt bớt, không ghi vào bản nháp). Rời ô khi chữ hợp lệ thì viết lại cho gọn.
 */
function RateInput({
  label,
  value,
  onChange,
  onValid,
}: {
  label: string;
  value: number | null;
  onChange: (perMille: number | null) => void;
  onValid: (ok: boolean) => void;
}) {
  const [text, setText] = useState(value === null ? '' : formatRate(value));
  const [seen, setSeen] = useState(value);
  const parsed = parseRate(text);
  // Bản nháp đổi từ ngoài (Chép từ tháng trước, Huỷ thay đổi): viết lại chữ theo số mới.
  if (value !== seen) {
    setSeen(value);
    if (!parsed.ok || value !== parsed.value) setText(value === null ? '' : formatRate(value));
  }
  return (
    <input
      aria-label={label}
      aria-invalid={parsed.ok ? undefined : true}
      inputMode="decimal"
      autoComplete="off"
      className={cn(INPUT_CELL_CLASS, 'tabular w-20 text-right')}
      value={text}
      onChange={(e) => {
        const r = parseRate(e.target.value);
        setText(e.target.value);
        onValid(r.ok);
        if (r.ok) onChange(r.value);
      }}
      onBlur={() => {
        if (parsed.ok) setText(value === null ? '' : formatRate(value));
      }}
    />
  );
}

function Kpi({ label, value, note }: { label: string; value: string; note: string }) {
  return (
    <div className="rounded-box border border-border bg-surface px-4 py-3">
      <span className="text-caption text-fg-muted">{label}</span>
      <b className="tabular block font-display text-h2">{value}</b>
      <small className="text-caption text-fg-muted">{note}</small>
    </div>
  );
}
