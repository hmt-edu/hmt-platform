// QT-14 Ngày nghỉ lễ (Cấu hình, Admin và Trưởng cơ sở, máy tính). Khung Soi UX 2 SOI2_CH06_danh_sach, SOI2_CH06_them: danh sách khuôn K03
// (tìm, lọc nhanh Tình trạng, Filters, phân trang ở máy chủ, mig 1062), mỗi dòng một lần thêm; Thêm khoảng ngày, nhiều cơ sở (mig 1054).
// Luật R-LOP-12: ngày nghỉ chung hoặc theo cơ sở; thêm sau khi đã sinh buổi thì XEM các buổi bị ảnh hưởng. Việc DỜ buổi làm ở màn buổi (không làm ở đây).
// Quyền: module HOLIDAY; ngày nghỉ chung chỉ Admin (DB kiểm, giao diện hiện lỗi của DB).
import { useMemo, useState } from 'react';
import { errorOf, useDb, useIntSetting } from '../../lib/db';
import { formatDate } from '../../lib/format';
import { useDebounced } from '../../lib/useDebounced';
import {
  isPlainObject,
  useListMemory,
  useRememberedListState,
  useRememberedSort,
} from '../../list/listMemory';
import { ListScreen } from '../../list/ListScreen';
import { useAccess } from '../../nav/AccessContext';
import { Button, IconButton } from '../../ui/Button';
import { Spinner, StateView } from '../../ui/Feedback';
import { Dialog, DropdownMenu } from '../../ui/Overlays';
import { FormDialog } from '../../ui/Dialogs';
import { Checkbox, Field, TextField } from '../../ui/Field';
import { DateInput } from '../../ui/Inputs';
import { LineTable } from '../../ui/LineTable';
import { Select } from '../../ui/Overlays';
import { PageFrame } from '../../ui/PageHeader';
import { useToast } from '../../ui/toastContext';
import { buildHolidayConfig } from './holidayConfig';
import { EMPTY_HOLIDAY_STATE, buildHolidayFilters, holidaySortParam } from './holidayFilters';
import {
  branchOptions,
  fromIso,
  groupDateLabel,
  groupOfRow,
  SESSION_STATUS_LABEL,
  toIso,
  type Holiday,
  type HolidayGroup,
  type HolidaySession,
} from './holidayLogic';
import {
  saveHoliday,
  saveHolidayRange,
  setHolidayActive,
  setHolidayBatchActive,
  useHolidayPage,
  useHolidaySessions,
  useRefreshHolidays,
} from './useHolidayData';

export function HolidayPage() {
  const access = useAccess();
  const supabase = useDb();
  const toast = useToast();
  const refresh = useRefreshHolidays();
  const pageSize = useIntSetting('list_page_size_default');
  const [state, setState] = useRememberedListState(EMPTY_HOLIDAY_STATE);
  const [sort, setSort] = useRememberedSort();
  const [paging, setPaging] = useListMemory('paging', { key: '', page: 0 }, isPlainObject);
  const debouncedSearch = useDebounced(state.search);
  const filters = useMemo(
    () => buildHolidayFilters({ ...state, search: debouncedSearch }),
    [state, debouncedSearch],
  );
  const sortParam = holidaySortParam(sort);
  const pagingKey = JSON.stringify([filters, sortParam]);
  const page = paging.key === pagingKey ? paging.page : 0;
  const setPage = (next: number) => setPaging({ key: pagingKey, page: next });
  const list = useHolidayPage(filters, sortParam, page * (pageSize ?? 0), pageSize);
  const rows = (list.data?.rows ?? []).map(groupOfRow);
  const total = list.data?.total ?? 0;
  // Sửa: chỉ dòng thêm lẻ (một ngày, một phạm vi). Thêm: hộp khoảng ngày, nhiều cơ sở (Soi UX 2, SOI2_CH06_them).
  const [editing, setEditing] = useState<Holiday | null>(null);
  const [adding, setAdding] = useState(false);
  const [viewing, setViewing] = useState<HolidayGroup | null>(null);
  const [busyId, setBusyId] = useState<string | null>(null);
  const canCreate = access.can('HOLIDAY', 'TAO');
  const canEdit = access.can('HOLIDAY', 'SUA');
  const branches = access.teachingBranches;
  // Soi UX Đào tạo dòng 98: bảng ghi tên cơ sở đầy đủ («CS5 …») như ô Áp dụng cho và thanh trên, không chỉ mã ngắn.
  const branchCode = (id: string) => {
    const b = branches.find((x) => x.id === id);
    return b ? `${b.code} ${b.name}` : id;
  };

  const toggle = async (g: HolidayGroup) => {
    setBusyId(g.key);
    try {
      if (g.batchId) await setHolidayBatchActive(supabase, g.batchId, !g.isActive);
      else if (g.single) await setHolidayActive(supabase, g.single.id, !g.isActive);
      await refresh();
      toast({ title: g.isActive ? 'Đã ngừng ngày nghỉ.' : 'Đã dùng lại ngày nghỉ.' });
    } catch (e) {
      toast({ title: errorOf(e).message, tone: 'danger' });
    } finally {
      setBusyId(null);
    }
  };

  // Soi UX Đào tạo dòng 92 (UX-E07): ba thao tác gom vào nút biểu tượng «…» mở menu, như Gói bán; không còn ba liên kết chữ cùng màu.
  const actions = (g: HolidayGroup) => (
    <DropdownMenu
      trigger={<IconButton icon="more" label={`Thao tác: ${g.name}`} loading={busyId === g.key} />}
      items={[
        { kind: 'action', label: 'Xem buổi bị ảnh hưởng', onSelect: () => setViewing(g) },
        ...(canEdit && g.single
          ? [{ kind: 'action' as const, label: 'Sửa', onSelect: () => setEditing(g.single) }]
          : []),
        ...(canEdit
          ? [
              {
                kind: 'action' as const,
                label: g.isActive ? 'Ngừng' : 'Dùng lại',
                onSelect: () => void toggle(g),
              },
            ]
          : []),
      ]}
    />
  );
  const config = buildHolidayConfig(access, branchCode, actions);

  // Bọc PageFrame như các màn Cấu hình khác (e2e khung-trang-cau-hinh: cùng lề, cùng mép phải).
  return (
    <PageFrame>
      <ListScreen
        config={config}
        state={state}
        onStateChange={setState}
        view="list"
        onViewChange={() => undefined}
        actions={
          canCreate
            ? [{ label: 'Thêm', icon: 'plus', primary: true, onClick: () => setAdding(true) }]
            : []
        }
        rows={rows}
        rowKey={(g) => g.key}
        rowLabel={(g) => g.name}
        sort={sort}
        onSortChange={setSort}
        loading={list.isPending || list.isPlaceholderData}
        error={list.isError ? errorOf(list.error).message : null}
        onRetry={() => void list.refetch()}
        onRefresh={() => void refresh()}
        pager={{
          from: total === 0 ? 0 : page * (pageSize ?? 0) + 1,
          to: page * (pageSize ?? 0) + rows.length,
          total,
          ...(page > 0 ? { onPrev: () => setPage(page - 1) } : {}),
          ...(page * (pageSize ?? 0) + rows.length < total
            ? { onNext: () => setPage(page + 1) }
            : {}),
        }}
        emptyMessage={{
          title: 'Chưa có ngày nghỉ nào',
          hint: 'Ngày nghỉ dùng để tính ngày kết thúc lớp. Thêm sau khi đã sinh buổi thì xem các buổi bị ảnh hưởng, rồi dời ở màn Buổi học.',
          // UX-I01: trống lần đầu có câu bước tiếp và nút việc kế; lọc không ra thì ListScreen tự hiện «Xoá bộ lọc» (soát trạng thái trống 25/12).
          action: canCreate
            ? { label: 'Thêm ngày nghỉ', onClick: () => setAdding(true) }
            : undefined,
        }}
      />
      {adding && (
        <AddHolidayDialog
          branches={branches}
          onClose={() => setAdding(false)}
          onSaved={async (message) => {
            setAdding(false);
            await refresh();
            toast({ title: message });
          }}
        />
      )}
      {editing && (
        <HolidayForm
          key={editing.id}
          holiday={editing}
          branches={branches}
          onClose={() => setEditing(null)}
          onSaved={async (message) => {
            setEditing(null);
            await refresh();
            toast({ title: message });
          }}
        />
      )}
      {viewing && <SessionsDialog group={viewing} onClose={() => setViewing(null)} />}
    </PageFrame>
  );
}

// Sửa một ngày thêm lẻ (save_holiday). Thêm mới dùng AddHolidayDialog.
function HolidayForm({
  holiday,
  branches,
  onClose,
  onSaved,
}: {
  holiday: Holiday;
  branches: { id: string; code: string; name: string }[];
  onClose: () => void;
  onSaved: (message: string) => Promise<void>;
}) {
  const supabase = useDb();
  const [date, setDate] = useState<Date | null>(fromIso(holiday.holiday_date));
  const [name, setName] = useState(holiday.name);
  const [branchId, setBranchId] = useState(holiday.branch_id ?? '');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  return (
    <FormDialog
      open
      onOpenChange={(open) => !open && onClose()}
      title="Sửa ngày nghỉ"
      confirmLabel="Lưu"
      canSubmit={date !== null && name.trim() !== ''}
      busy={busy}
      error={error}
      onSubmit={() => {
        if (!date) return;
        setBusy(true);
        setError(null);
        void saveHoliday(supabase, {
          id: holiday.id,
          date: toIso(date),
          name,
          branchId: branchId === '' ? null : branchId,
        })
          .then((r) =>
            onSaved(
              r.affected_sessions > 0
                ? `Đã lưu. Có ${r.affected_sessions} buổi chưa diễn ra trùng ngày này: bấm «Xem buổi bị ảnh hưởng».`
                : 'Đã lưu ngày nghỉ.',
            ),
          )
          .catch((e: unknown) => setError(errorOf(e).message))
          .finally(() => setBusy(false));
      }}
    >
      <div className="flex flex-col gap-3">
        <DateInput label="Ngày nghỉ" required value={date} onChange={setDate} />
        <TextField
          label="Tên ngày nghỉ"
          required
          value={name}
          onChange={(e) => setName(e.target.value)}
        />
        <Field label="Áp dụng cho" help="Không đổi được; ngừng ngày này rồi thêm ngày mới.">
          {(field) => (
            <Select
              id={field.id}
              label="Áp dụng cho"
              value={branchId}
              disabled
              onChange={setBranchId}
              options={[{ value: '', label: 'Mọi cơ sở' }, ...branchOptions(branches)]}
            />
          )}
        </Field>
      </div>
    </FormDialog>
  );
}

// Soi UX 2 (SOI2_CH06_them): thêm một lần cả khoảng ngày (Từ ngày–Đến ngày), «Mọi cơ sở» mặc định; bỏ chọn để chọn từng cơ sở (mig 1054).
function AddHolidayDialog({
  branches,
  onClose,
  onSaved,
}: {
  branches: { id: string; code: string; name: string }[];
  onClose: () => void;
  onSaved: (message: string) => Promise<void>;
}) {
  const supabase = useDb();
  const [from, setFrom] = useState<Date | null>(null);
  const [to, setTo] = useState<Date | null>(null);
  const [name, setName] = useState('');
  const [all, setAll] = useState(true);
  const [picked, setPicked] = useState<string[]>([]);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const toggle = (id: string, on: boolean) =>
    setPicked((p) => (on ? [...p, id] : p.filter((x) => x !== id)));
  return (
    <FormDialog
      open
      onOpenChange={(open) => !open && onClose()}
      title="Thêm ngày nghỉ"
      confirmLabel="Lưu"
      canSubmit={from !== null && name.trim() !== '' && (all || picked.length > 0)}
      busy={busy}
      error={error}
      onSubmit={() => {
        if (!from) return;
        setBusy(true);
        setError(null);
        void saveHolidayRange(supabase, {
          from: toIso(from),
          to: toIso(to ?? from),
          name,
          branchIds: all ? [] : picked,
        })
          .then((r) =>
            onSaved(
              r.affected_sessions > 0
                ? `Đã lưu. Có ${r.affected_sessions} buổi chưa diễn ra trùng các ngày này: bấm «Xem buổi bị ảnh hưởng».`
                : 'Đã lưu ngày nghỉ.',
            ),
          )
          .catch((e: unknown) => setError(errorOf(e).message))
          .finally(() => setBusy(false));
      }}
    >
      <div className="flex flex-col gap-3">
        <div className="grid gap-3 sm:grid-cols-2">
          <DateInput label="Từ ngày" required value={from} onChange={setFrom} />
          <DateInput
            label="Đến ngày"
            value={to}
            onChange={setTo}
            help="Để trống nếu nghỉ một ngày."
          />
        </div>
        <TextField label="Tên" required value={name} onChange={(e) => setName(e.target.value)} />
        <fieldset className="flex flex-col gap-1">
          <legend className="mb-1 text-body font-medium">Áp dụng cho</legend>
          <Checkbox label="Mọi cơ sở" checked={all} onChange={(e) => setAll(e.target.checked)} />
          <p className="text-caption text-fg-muted">Bỏ chọn «Mọi cơ sở» để chọn từng cơ sở</p>
          {!all &&
            branchOptions(branches).map((b) => (
              <Checkbox
                key={b.value}
                label={b.label}
                checked={picked.includes(b.value)}
                onChange={(e) => toggle(b.value, e.target.checked)}
              />
            ))}
        </fieldset>
      </div>
    </FormDialog>
  );
}

function SessionsDialog({ group, onClose }: { group: HolidayGroup; onClose: () => void }) {
  const sessions = useHolidaySessions(
    group.batchId ? { batchId: group.batchId } : { id: group.single?.id ?? group.key },
  );
  const access = useAccess();
  return (
    <Dialog
      open
      onOpenChange={(open) => !open && onClose()}
      title="Buổi bị ảnh hưởng"
      description={`${groupDateLabel(group, formatDate)} · ${group.name}`}
      wide
      footer={<Button onClick={onClose}>Đóng</Button>}
    >
      {sessions.isError ? (
        <StateView
          kind="error"
          title="Không tải được danh sách buổi"
          actions={<Button onClick={() => void sessions.refetch()}>Thử lại</Button>}
        >
          {errorOf(sessions.error).message}
        </StateView>
      ) : !sessions.data ? (
        <Spinner label="Đang tải buổi…" />
      ) : sessions.data.total === 0 ? (
        <p className="text-body">
          {group.from === group.to
            ? 'Không có buổi nào chưa diễn ra trùng ngày này.'
            : 'Không có buổi nào chưa diễn ra trùng các ngày này.'}
        </p>
      ) : (
        <>
          <p className="mb-2 text-body">
            <b>{sessions.data.total}</b> buổi chưa diễn ra trùng ngày nghỉ. Dời buổi ở màn Buổi học.
          </p>
          <LineTable
            wrap
            caption="Buổi bị ảnh hưởng"
            columns={[
              // Lần thêm nhiều ngày: ghi ngày của từng buổi.
              ...(group.from === group.to
                ? []
                : [
                    {
                      key: 'date',
                      header: 'Ngày',
                      width: 'w-28',
                      cell: (s: HolidaySession) => formatDate(s.session_date),
                    },
                  ]),
              { key: 'class', header: 'Lớp', cell: (s) => s.class_code },
              {
                key: 'branch',
                header: 'Cơ sở',
                cell: (s) => access.branchName(s.branch_code) ?? s.branch_code,
              },
              {
                key: 'time',
                header: 'Giờ',
                width: 'w-36',
                cell: (s) => `${s.start_time.slice(0, 5)}–${s.end_time.slice(0, 5)}`,
              },
              {
                key: 'status',
                header: 'Tình trạng',
                width: 'w-28',
                cell: (s) => SESSION_STATUS_LABEL[s.status_code] ?? s.status_code,
              },
            ]}
            rows={sessions.data.rows}
            rowKey={(s) => s.id}
          />
        </>
      )}
    </Dialog>
  );
}
