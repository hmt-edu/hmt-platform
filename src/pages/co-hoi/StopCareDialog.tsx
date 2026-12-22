// Hộp «Dừng chăm sóc» (TS-08, mig 895; anh chốt Q-46, Q-47 ngày 18/12/2026). Canvas chưa có khung riêng: dựng theo khuôn hộp chuyển giai đoạn
// TS-09 (FormDialog: dòng báo, ô chọn lý do, ghi chú), Chat cho phép 22:52 18/12. Lý do hai cấp Nhóm → Lý do, điền sẵn theo nhóm con hiện tại,
// sửa được. Hàm cơ sở dữ liệu kiểm lại mọi luật; hộp chỉ hiện chỗ chặn và những gì sẽ huỷ kèm (app.opportunity_care_info, một lần gọi).
import { useState } from 'react';
import { errorOf } from '../../lib/db';
import { FormDialog } from '../../ui/Dialogs';
import { Alert } from '../../ui/Feedback';
import { Field, TextAreaField } from '../../ui/Field';
import { Select } from '../../ui/Overlays';
import type { LeadCatalogs } from '../lead/useCatalogs';
import { willCancelLines, type OppCareInfo } from './oppCare';

const GROUP = 'OPP_STOP_REASON_GROUP';
const REASON = 'OPP_STOP_REASON';

type Props = {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  /** "CO000124 · Anh Phạm Văn Tú · đang ở L5 Đồng ý tham gia test". */
  subtitle: string;
  care: OppCareInfo;
  catalogs: LeadCatalogs;
  onSubmit: (data: { reason: string; note: string | null }) => Promise<void>;
};

/** Mỗi lần mở là một biểu mẫu mới (điền sẵn lại theo nhóm con hiện tại). */
export function StopCareDialog(props: Props) {
  return props.open ? <StopCareForm {...props} /> : null;
}

function StopCareForm({ onOpenChange, subtitle, care, catalogs, onSubmit }: Props) {
  const [group, setGroup] = useState(care.suggestion?.group_code ?? '');
  const [reason, setReason] = useState(care.suggestion?.reason_code ?? '');
  const [note, setNote] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const groupOptions = catalogs.options(GROUP);
  const reasonOptions = catalogs.childrenOf(REASON, GROUP, group);
  const needsNote = catalogs.requiresNote(REASON, reason);
  const cancelLines = willCancelLines(care.will_cancel);
  const canSubmit = care.blocker === null && reason !== '' && (!needsNote || note.trim() !== '');

  async function submit() {
    if (!canSubmit) return;
    setBusy(true);
    setError(null);
    try {
      await onSubmit({ reason, note: note.trim() === '' ? null : note.trim() });
      onOpenChange(false);
    } catch (e) {
      setError(errorOf(e).message);
    } finally {
      setBusy(false);
    }
  }

  return (
    <FormDialog
      open
      onOpenChange={onOpenChange}
      title="Dừng chăm sóc"
      subtitle={subtitle}
      confirmLabel="Dừng chăm sóc"
      tone="danger"
      canSubmit={canSubmit}
      busy={busy}
      error={error}
      onSubmit={() => void submit()}
    >
      <div className="flex flex-col gap-4">
        {care.blocker ? (
          <Alert tone="danger">{care.blocker.message}</Alert>
        ) : (
          <>
            {care.sheet_order_warning && (
              <Alert tone="warning">Cơ hội này đã chốt đơn trên Sheet cũ.</Alert>
            )}
            {cancelLines.length > 0 && (
              <Alert tone="warning" title="Dừng chăm sóc sẽ huỷ kèm:">
                <ul className="list-disc pl-5">
                  {cancelLines.map((line) => (
                    <li key={line}>{line}</li>
                  ))}
                </ul>
              </Alert>
            )}
          </>
        )}
        <Field label="Nhóm lý do" required>
          {(field) => (
            <Select
              id={field.id}
              label="Nhóm lý do"
              value={group}
              onChange={(v) => {
                setGroup(v);
                setReason('');
              }}
              options={groupOptions}
              placeholder="Chọn nhóm lý do…"
              className="w-full"
            />
          )}
        </Field>
        <Field label="Lý do dừng chăm sóc" required>
          {(field) => (
            <Select
              id={field.id}
              label="Lý do dừng chăm sóc"
              value={reason}
              onChange={setReason}
              options={reasonOptions}
              placeholder={group === '' ? 'Chọn nhóm lý do trước' : 'Chọn lý do…'}
              className="w-full"
            />
          )}
        </Field>
        <TextAreaField
          label="Ghi chú"
          required={needsNote}
          value={note}
          onChange={(e) => setNote(e.target.value)}
        />
        <p className="text-caption text-fg-muted">
          Giai đoạn giữ nguyên. Sau khi dừng, trang cơ hội có nút «Chăm sóc lại» để mở lại; những gì
          đã huỷ kèm không tự mở lại.
        </p>
      </div>
    </FormDialog>
  );
}
