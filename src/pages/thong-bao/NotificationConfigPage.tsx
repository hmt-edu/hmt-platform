// CH-11 Cấu hình › Thông báo (Q-197, khung CH_thong_bao và CH_thong_bao_sua, Chat duyệt 13:41 25/12). Chỉ Quản trị thấy menu.
// Bảng mỗi loại thông báo một dòng: Loại, Đang bật, Vai nhận, Kêu, Tiếng, Bắt buộc, Sửa lần cuối; nút Sửa ghim phải (bảng rộng thì cuộn
// ngang, cột ghim có bóng mép khi còn cột khuất, như #1980). Hộp Sửa: Đang bật, Vai nhận (chỉ loại gửi theo vai), Kêu, Tiếng + Nghe thử,
// Bắt buộc (Chat 14:42 sửa được; «Bắt buộc» = vẫn kêu khi nhân viên tắt tiếng): bật Bắt buộc thì Đang bật tự bật và khoá.
import { useId, useState } from 'react';
import { errorOf, useDb } from '../../lib/db';
import { formatDate } from '../../lib/format';
import { useAccess } from '../../nav/AccessContext';
import { InfoTip } from '../../record/Detail';
import { Button } from '../../ui/Button';
import { Table, Tag } from '../../ui/Data';
import { FormDialog } from '../../ui/Dialogs';
import { StateView } from '../../ui/Feedback';
import { Checkbox } from '../../ui/Field';
import { Select } from '../../ui/Overlays';
import { PageFrame, PageHeader } from '../../ui/PageHeader';
import { QueryErrorView } from '../../ui/QueryErrorView';
import { Switch, SwitchControl } from '../../ui/Switch';
import { useToast } from '../../ui/toastContext';
import { chimePlayer } from '../../layout/notificationSound';
import {
  draftChanged,
  draftError,
  draftOf,
  recipientLabels,
  saveKindConfig,
  useNotificationKindConfigs,
  useNotificationOptions,
  useRefreshNotificationConfigs,
  type KindDraft,
  type NotificationKindConfig,
  type Option,
} from './notificationConfig';

const MANDATORY_HINT = 'Vẫn kêu khi nhân viên đang tắt tiếng';
/** Âm lượng của «Nghe thử» ở màn cấu hình (thang 0–100 của chimePlayer): Quản trị nghe tiếng, không theo âm lượng cá nhân. */
const PREVIEW_VOLUME = 60; // allow-number: âm lượng nghe thử, không phải số nghiệp vụ

export function NotificationConfigPage() {
  const access = useAccess();
  const query = useNotificationKindConfigs();
  const [editing, setEditing] = useState<NotificationKindConfig | null>(null);
  const canEdit = access.can('ADMIN', 'SUA');

  return (
    <PageFrame>
      <PageHeader title="Thông báo" description="Tiếng chỉ kêu khi trình duyệt đang mở HMT" />
      {query.isError ? (
        <QueryErrorView
          error={query.error}
          subject="cấu hình thông báo"
          onRetry={() => void query.refetch()}
        />
      ) : !query.isPending && query.data.length === 0 ? (
        <StateView kind="empty" title="Chưa có loại thông báo nào" headingLevel={2}>
          Loại thông báo do hệ thống khai báo.
        </StateView>
      ) : (
        <Table<NotificationKindConfig>
          caption="Cấu hình loại thông báo"
          rows={query.data ?? []}
          loading={query.isPending}
          rowKey={(c) => c.kind}
          rowLabel={(c) => c.name}
          empty={null}
          columns={[
            { key: 'name', header: 'Loại thông báo', primary: true, cell: (c) => c.name },
            {
              key: 'enabled',
              header: 'Đang bật',
              cell: (c) => (
                <SwitchControl readOnly checked={c.is_enabled} label={`Đang bật: ${c.name}`} />
              ),
            },
            {
              key: 'roles',
              header: 'Vai nhận',
              cell: (c) => (
                <span className="flex flex-wrap gap-1">
                  {recipientLabels(c).map((r) => (
                    <Tag key={r}>{r}</Tag>
                  ))}
                </span>
              ),
            },
            {
              key: 'sound',
              header: 'Kêu',
              cell: (c) => (
                <SwitchControl readOnly checked={c.play_sound} label={`Kêu: ${c.name}`} />
              ),
            },
            {
              key: 'tone',
              header: 'Tiếng',
              // Code E 17:21: không kêu thì ghi «–» như khung.
              cell: (c) => (c.play_sound ? c.sound_name : <span className="text-fg-muted">–</span>),
            },
            {
              key: 'mandatory',
              header: 'Bắt buộc',
              cell: (c) =>
                c.is_mandatory ? <Tag tone="warning">Có</Tag> : <Tag tone="neutral">Không</Tag>,
            },
            {
              key: 'updated',
              header: 'Sửa lần cuối',
              cell: (c) => (
                <span className="whitespace-nowrap">
                  {formatDate(c.updated_at)}
                  {c.updated_by_name ? ` · ${c.updated_by_name}` : ''}
                </span>
              ),
            },
            ...(canEdit
              ? [
                  {
                    key: 'actions',
                    header: '', // Khung để trống tiêu đề cột nút (Code E 17:21); nút có aria-label riêng.
                    pinnedEnd: true,
                    cell: (c: NotificationKindConfig) => (
                      <Button onClick={() => setEditing(c)} aria-label={`Sửa ${c.name}`}>
                        Sửa
                      </Button>
                    ),
                  },
                ]
              : []),
          ]}
        />
      )}
      {editing && <EditKindDialog config={editing} onClose={() => setEditing(null)} />}
    </PageFrame>
  );
}

function EditKindDialog({
  config,
  onClose,
}: {
  config: NotificationKindConfig;
  onClose: () => void;
}) {
  const supabase = useDb();
  const toast = useToast();
  const refresh = useRefreshNotificationConfigs();
  const options = useNotificationOptions();
  const [draft, setDraft] = useState<KindDraft>(() => draftOf(config));
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const invalid = draftError(config, draft);
  const set = (patch: Partial<KindDraft>) => setDraft((d) => ({ ...d, ...patch }));

  return (
    <FormDialog
      open
      onOpenChange={(open) => {
        if (!open && !busy) onClose();
      }}
      title={`Sửa loại thông báo · ${config.name}`}
      confirmLabel="Lưu"
      canSubmit={invalid === null && draftChanged(config, draft)}
      busy={busy}
      error={error ?? (draftChanged(config, draft) ? invalid : null)}
      onSubmit={() => {
        setBusy(true);
        setError(null);
        saveKindConfig(supabase, config.kind, draft)
          .then(async () => {
            await refresh();
            toast({ title: `Đã lưu cấu hình «${config.name}».` });
            onClose();
          })
          .catch((e: unknown) => setError(errorOf(e).message))
          .finally(() => setBusy(false));
      }}
    >
      <div className="flex flex-col">
        <Switch
          label="Đang bật"
          checked={draft.is_enabled}
          disabled={draft.is_mandatory}
          description={draft.is_mandatory ? 'Loại bắt buộc không tắt được.' : undefined}
          onChange={(v) => set({ is_enabled: v })}
        />
        <RolesField
          config={config}
          draft={draft}
          roles={options.data?.roles ?? []}
          onChange={(recipient_roles) => set({ recipient_roles })}
        />
        <Switch label="Kêu" checked={draft.play_sound} onChange={(v) => set({ play_sound: v })} />
        {draft.play_sound && (
          <SoundField
            value={draft.sound_code}
            sounds={options.data?.sounds ?? []}
            onChange={(sound_code) => set({ sound_code })}
          />
        )}
        <Switch
          label="Bắt buộc"
          checked={draft.is_mandatory}
          onChange={(v) =>
            set(v ? { is_mandatory: true, is_enabled: true } : { is_mandatory: false })
          }
          hint={<InfoTip text={MANDATORY_HINT} />}
        />
      </div>
    </FormDialog>
  );
}

/** Vai nhận: loại gửi theo vai chọn nhiều vai (hai cột); loại gửi đích danh chỉ ghi chữ cố định, không có ô chọn (Chat 13:41). */
function RolesField({
  config,
  draft,
  roles,
  onChange,
}: {
  config: NotificationKindConfig;
  draft: KindDraft;
  roles: Option[];
  onChange: (roles: string[]) => void;
}) {
  const legendId = useId();
  if (!config.roles_editable) {
    return (
      <div className="flex flex-col gap-1 py-2.5">
        <p className="font-medium text-fg">Vai nhận</p>
        <p className="text-fg-muted">{recipientLabels(config).join(', ')}</p>
      </div>
    );
  }
  const toggle = (code: string) =>
    onChange(
      draft.recipient_roles.includes(code)
        ? draft.recipient_roles.filter((r) => r !== code)
        : [...draft.recipient_roles, code],
    );
  return (
    <fieldset aria-labelledby={legendId} className="flex flex-col gap-1.5 py-2.5">
      <p id={legendId} className="font-medium text-fg">
        Vai nhận
      </p>
      <div className="grid grid-cols-1 gap-x-6 rounded-control border border-border p-3 sm:grid-cols-2">
        {roles.map((r) => (
          <Checkbox
            key={r.value}
            label={r.label}
            checked={draft.recipient_roles.includes(r.value)}
            onChange={() => toggle(r.value)}
          />
        ))}
      </div>
    </fieldset>
  );
}

function SoundField({
  value,
  sounds,
  onChange,
}: {
  value: string;
  sounds: Option[];
  onChange: (code: string) => void;
}) {
  const toast = useToast();
  async function preview() {
    const ok = await chimePlayer.unlock();
    if (!ok || chimePlayer.play(PREVIEW_VOLUME, value) === 'blocked') {
      toast({ tone: 'warning', title: 'Trình duyệt đang chặn tiếng. Bấm vào trang rồi thử lại.' });
    }
  }
  return (
    <div className="flex flex-col gap-1 pb-2.5">
      {/* Code E 17:21: tên ô đọc một lần, từ aria-label của Select; chữ thấy được ẩn khỏi trình đọc. */}
      <span aria-hidden className="text-caption font-semibold text-fg-label">
        Tiếng
      </span>
      <div className="flex gap-2">
        <Select
          label="Tiếng"
          value={value}
          onChange={onChange}
          options={sounds}
          className="flex-1"
        />
        <Button onClick={() => void preview()}>Nghe thử</Button>
      </div>
    </div>
  );
}
