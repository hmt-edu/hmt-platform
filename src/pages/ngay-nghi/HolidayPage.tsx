// QT-14 Ngày nghỉ lễ (bản đồ màn hình: Cấu hình · K10, Admin và Trưởng cơ sở, máy tính). Bảng ngày nghỉ theo năm: Thêm, Sửa, Ngừng/Dùng lại, Xem buổi bị ảnh hưởng.
// Không có khung canvas riêng cho QT-14 (BAN-DO-VIEC: «Thiếu khung canvas»): dựng từ khuôn K10 và các thành phần dùng chung, chữ từ bản đồ màn hình.
// Luật R-LOP-12: ngày nghỉ chung hoặc theo cơ sở; thêm sau khi đã sinh buổi thì XEM các buổi bị ảnh hưởng. Việc DỜ buổi làm ở màn buổi (không làm ở đây).
// Quyền: module HOLIDAY; ngày nghỉ chung chỉ Admin (DB kiểm, giao diện hiện lỗi của DB).
import { useState } from 'react';
import { errorOf, useDb } from '../../lib/db';
import { formatDate } from '../../lib/format';
import { useAccess } from '../../nav/AccessContext';
import { Button } from '../../ui/Button';
import { Tag } from '../../ui/Data';
import { Spinner, StateView } from '../../ui/Feedback';
import { Dialog } from '../../ui/Overlays';
import { FormDialog } from '../../ui/Dialogs';
import { Checkbox, Field, TextField } from '../../ui/Field';
import { DateInput } from '../../ui/Inputs';
import { LineTable, type LineColumn } from '../../ui/LineTable';
import { Select } from '../../ui/Overlays';
import { useToast } from '../../ui/toastContext';
import {
  branchOptions,
  fromIso,
  groupDateLabel,
  groupHolidays,
  groupScopeLabel,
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
  useHolidays,
  useHolidaySessions,
  useRefreshHolidays,
} from './useHolidayData';
import { PageFrame, PageHeader } from '../../ui/PageHeader';

export function HolidayPage() {
  const access = useAccess();
  const supabase = useDb();
  const toast = useToast();
  const refresh = useRefreshHolidays();
  const thisYear = new Date().getFullYear();
  const [year, setYear] = useState(thisYear);
  const holidays = useHolidays(year);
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

  // Soi UX 2 (SOI2_CH06_danh_sach): cột Ngày nghỉ (một ngày hoặc từ–đến), Tên, Áp dụng cho, Tình trạng.
  const columns: LineColumn<HolidayGroup>[] = [
    {
      key: 'date',
      header: 'Ngày nghỉ',
      width: 'w-56',
      cell: (g) => <b className="whitespace-nowrap">{groupDateLabel(g, formatDate)}</b>,
    },
    { key: 'name', header: 'Tên', width: 'min-w-48', cell: (g) => g.name },
    {
      key: 'scope',
      header: 'Áp dụng cho',
      width: 'w-56',
      cell: (g) => groupScopeLabel(g, branchCode),
    },
    {
      key: 'status',
      header: 'Tình trạng',
      width: 'w-32',
      cell: (g) => (
        <Tag tone={g.isActive ? 'success' : 'neutral'}>{g.isActive ? 'Đang dùng' : 'Ngừng'}</Tag>
      ),
    },
    {
      key: 'actions',
      header: 'Thao tác',
      headerSrOnly: 'Thao tác',
      cell: (g) => (
        <div className="flex flex-col items-start gap-1 whitespace-nowrap xl:flex-row">
          <Button variant="text" onClick={() => setViewing(g)}>
            Xem buổi bị ảnh hưởng
          </Button>
          {canEdit && (
            <>
              {g.single && (
                <Button variant="text" onClick={() => setEditing(g.single)}>
                  Sửa
                </Button>
              )}
              <Button variant="text" loading={busyId === g.key} onClick={() => void toggle(g)}>
                {g.isActive ? 'Ngừng' : 'Dùng lại'}
              </Button>
            </>
          )}
        </div>
      ),
    },
  ];

  return (
    <PageFrame>
      <PageHeader
        title="Ngày nghỉ lễ"
        description="Ngày nghỉ dùng để tính ngày kết thúc lớp. Thêm ngày nghỉ sau khi đã sinh buổi thì xem các buổi bị ảnh hưởng, rồi dời ở màn Buổi học."
        actions={
          <>
            <Select
              label="Năm"
              value={String(year)}
              onChange={(v) => setYear(Number(v))}
              options={[thisYear - 1, thisYear, thisYear + 1, thisYear + 2].map((y) => ({
                value: String(y),
                label: `Năm ${y}`,
              }))}
            />
            {canCreate && (
              <Button variant="primary" icon="plus" onClick={() => setAdding(true)}>
                Thêm
              </Button>
            )}
          </>
        }
      />
      <section
        aria-label="Danh sách ngày nghỉ"
        className="min-w-0 rounded-box border border-border bg-surface"
      >
        {holidays.isError ? (
          <div className="p-4">
            <StateView
              kind="error"
              title="Không tải được ngày nghỉ"
              actions={<Button onClick={() => void holidays.refetch()}>Thử lại</Button>}
            >
              {errorOf(holidays.error).message}
            </StateView>
          </div>
        ) : holidays.data ? (
          <LineTable
            wrap
            caption={`Ngày nghỉ năm ${year}`}
            columns={columns}
            rows={groupHolidays(holidays.data)}
            rowKey={(g) => g.key}
            rowLabel={(g) => g.name}
            empty={<p className="p-4 text-body text-fg-muted">Năm {year} chưa có ngày nghỉ nào.</p>}
          />
        ) : (
          <div className="p-4">
            <Spinner label="Đang tải ngày nghỉ…" />
          </div>
        )}
      </section>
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
