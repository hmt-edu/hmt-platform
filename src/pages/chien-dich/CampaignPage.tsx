// CH-08 Chiến dịch marketing, Tuyển sinh › Chiến dịch (Soi UX 2, khung SOI2_TS08_danh_sach, SOI2_TS08_sua, SOI2_TS08_da_ngung):
// khuôn danh sách chung (K03). MỌI vai trò vào được cổng CRM đều xem và Tạo (anh Trường chốt 19/11, R-CRM-11); Sửa, Ngừng và Dùng lại:
// Admin hoặc người tạo (nút chỉ hiện khi được; DB kiểm lại). Tìm, lọc, phân trang ở máy chủ (list_campaigns).
import { useMemo, useState } from 'react';
import { useRememberedListState } from '../../list/listMemory';
import { ListScreen } from '../../list/ListScreen';
import { errorOf, useDb, useIntSetting } from '../../lib/db';
import { useDebounced } from '../../lib/useDebounced';
import { vnDayBounds } from '../../lib/vnDay';
import { Button } from '../../ui/Button';
import { FormDialog } from '../../ui/Dialogs';
import { TextField } from '../../ui/Field';
import { DateInput } from '../../ui/Inputs';
import { useToast } from '../../ui/toastContext';
import { buildCampaignConfig, EMPTY_CAMPAIGN_STATE } from './campaignConfig';
import { campaignFilters, fromIsoDate, toIsoDate, type CampaignRow } from './campaignLogic';
import {
  createCampaign,
  setCampaignActive,
  updateCampaign,
  useCampaigns,
  useRefreshCampaigns,
} from './useCampaignData';

export function CampaignPage() {
  const supabase = useDb();
  const toast = useToast();
  const refresh = useRefreshCampaigns();
  const pageSize = useIntSetting('list_page_size_default');
  const [state, setState] = useRememberedListState(EMPTY_CAMPAIGN_STATE);
  const [paging, setPaging] = useState({ key: '', page: 0 });
  const [creating, setCreating] = useState(false);
  const [editing, setEditing] = useState<CampaignRow | null>(null);
  const [busyId, setBusyId] = useState<string | null>(null);
  const debounced = useDebounced(state.search);
  const filters = useMemo(
    () => campaignFilters(debounced, state.quick.status?.[0] ?? ''),
    [debounced, state.quick.status],
  );
  const filterKey = JSON.stringify(filters);
  const page = paging.key === filterKey ? paging.page : 0;
  const size = pageSize ?? 0;
  const list = useCampaigns(filters, page * size, pageSize);
  const today = vnDayBounds().dateKey;

  const undoStop = async (c: CampaignRow) => {
    try {
      await setCampaignActive(supabase, c.id, true);
      await refresh();
      toast({ title: 'Đã dùng lại chiến dịch.' });
    } catch (e) {
      toast({ title: errorOf(e).message, tone: 'danger' });
    }
  };

  const toggle = async (c: CampaignRow) => {
    setBusyId(c.id);
    try {
      await setCampaignActive(supabase, c.id, !c.is_active);
      await refresh();
      // Khung SOI2_TS08_da_ngung: Ngừng có Hoàn tác ngay trên toast (dùng lại như nút «Dùng lại»).
      toast(
        c.is_active
          ? {
              title: 'Đã ngừng chiến dịch.',
              action: { label: 'Hoàn tác', onClick: () => void undoStop(c) },
            }
          : { title: 'Đã dùng lại chiến dịch.' },
      );
    } catch (e) {
      toast({ title: errorOf(e).message, tone: 'danger' });
    } finally {
      setBusyId(null);
    }
  };

  const config = buildCampaignConfig({
    today,
    onEdit: setEditing,
    rowAction: (c) =>
      c.can_toggle ? (
        <Button variant="text" loading={busyId === c.id} onClick={() => void toggle(c)}>
          {c.is_active ? 'Ngừng' : 'Dùng lại'}
        </Button>
      ) : null,
  });

  const rows = list.data?.rows ?? [];
  const total = list.data?.total ?? 0;
  const filtered = Object.keys(filters).length > 0;
  return (
    <>
      <ListScreen
        config={config}
        state={state}
        onStateChange={setState}
        view="list"
        onViewChange={() => undefined}
        rows={rows}
        rowKey={(c) => c.id}
        rowLabel={(c) => c.name}
        loading={list.isPending || list.isPlaceholderData}
        error={list.isError ? errorOf(list.error).message : null}
        onRetry={() => void list.refetch()}
        onRefresh={() => void refresh()}
        actions={[{ label: 'Tạo', icon: 'plus', primary: true, onClick: () => setCreating(true) }]}
        pager={{
          from: total === 0 ? 0 : page * size + 1,
          to: page * size + rows.length,
          total,
          ...(page > 0 ? { onPrev: () => setPaging({ key: filterKey, page: page - 1 }) } : {}),
          ...(page * size + rows.length < total
            ? { onNext: () => setPaging({ key: filterKey, page: page + 1 }) }
            : {}),
        }}
        sort={null}
        onSortChange={() => undefined}
        emptyMessage={
          filtered
            ? { title: 'Không có chiến dịch nào khớp bộ lọc', hint: 'Đổi bộ lọc để xem tiếp.' }
            : {
                title: 'Chưa có chiến dịch nào',
                hint: 'Bấm Tạo chiến dịch để thêm chiến dịch đầu tiên.',
                // UX-I01: trống lần đầu có câu bước tiếp và nút việc kế; lọc không ra thì ListScreen tự hiện «Xoá bộ lọc» (soát trạng thái trống 25/12).
                action: { label: 'Tạo chiến dịch', onClick: () => setCreating(true) },
              }
        }
      />
      {editing && (
        <CampaignForm
          initial={editing}
          onClose={() => setEditing(null)}
          onDone={async () => {
            setEditing(null);
            await refresh();
            toast({ title: 'Đã lưu chiến dịch.' });
          }}
        />
      )}
      {creating && (
        <CampaignForm
          onClose={() => setCreating(false)}
          onDone={async () => {
            setCreating(false);
            setPaging({ key: filterKey, page: 0 });
            await refresh();
            toast({ title: 'Đã tạo chiến dịch.' });
          }}
        />
      )}
    </>
  );
}

/** Hộp Tạo chiến dịch; có `initial` thì là hộp Sửa chiến dịch (tên và ngày, mig 1051). */
function CampaignForm({
  initial,
  onClose,
  onDone,
}: {
  initial?: CampaignRow | undefined;
  onClose: () => void;
  onDone: () => Promise<void>;
}) {
  const supabase = useDb();
  const [name, setName] = useState(initial?.name ?? '');
  const [from, setFrom] = useState<Date | null>(() => fromIsoDate(initial?.starts_on ?? null));
  const [to, setTo] = useState<Date | null>(() => fromIsoDate(initial?.ends_on ?? null));
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  return (
    <FormDialog
      open
      onOpenChange={(open) => !open && onClose()}
      title={initial ? 'Sửa chiến dịch' : 'Tạo chiến dịch'}
      confirmLabel={initial ? 'Lưu' : 'Tạo'}
      canSubmit={name.trim() !== '' && !(from && to && to < from)}
      busy={busy}
      error={error}
      onSubmit={() => {
        setBusy(true);
        setError(null);
        const input = {
          name,
          startsOn: from ? toIsoDate(from) : null,
          endsOn: to ? toIsoDate(to) : null,
        };
        void (
          initial ? updateCampaign(supabase, initial.id, input) : createCampaign(supabase, input)
        )
          .then(() => onDone())
          .catch((e: unknown) => setError(errorOf(e).message))
          .finally(() => setBusy(false));
      }}
    >
      <div className="flex flex-col gap-3">
        <TextField
          label="Tên chiến dịch"
          required
          value={name}
          onChange={(e) => setName(e.target.value)}
        />
        <DateInput label="Ngày bắt đầu" value={from} onChange={setFrom} />
        <DateInput label="Ngày kết thúc" value={to} onChange={setTo} />
        {from && to && to < from && (
          <p className="text-caption text-on-danger-subtle">
            Ngày kết thúc phải từ ngày bắt đầu trở đi.
          </p>
        )}
      </div>
    </FormDialog>
  );
}
