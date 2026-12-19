// Hộp «Tái khai thác» hàng loạt (TS-07; mig 896, Q-48, kế hoạch 7.4 mục C6). Khuôn K4 ③ FormDialog, ô chọn như hộp Assign.
// Người phụ trách chung KHÔNG bắt buộc: để trống thì máy chủ giữ người cũ nếu còn hoạt động, không thì người bấm. Chỉ người có quyền
// Giao việc thấy ô này (hàm list_assignable_staff và renew_opportunities kiểm lại).
import { useState } from 'react';
import { errorOf } from '../../lib/db';
import { selectedSummary } from '../../features/assign/assignText';
import { useAssignableStaff } from '../../features/assign/useAssignableStaff';
import { useAccess } from '../../nav/AccessContext';
import { FormDialog } from '../../ui/Dialogs';
import { Field } from '../../ui/Field';
import { Select } from '../../ui/Overlays';
import { renewBranchOptions } from './oppCare';

/** Mục «Giữ người phụ trách cũ» trong ô chọn (Radix Select không nhận giá trị rỗng). */
const KEEP = '__keep__';

type Props = {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  codes: string[];
  /** Mã cơ sở của các cơ hội đã chọn. */
  branchCodes: string[];
  canAssign: boolean;
  /** Ném lỗi (HmtError) thì hộp hiện câu lỗi. `ownerId` null: máy chủ tự chọn theo C6. */
  onRenew: (ownerId: string | null) => Promise<void>;
};

/** Mỗi lần mở là một biểu mẫu mới. */
export function RenewDialog(props: Props) {
  return props.open ? <RenewForm {...props} /> : null;
}

function RenewForm({ onOpenChange, codes, branchCodes, canAssign, onRenew }: Props) {
  const access = useAccess();
  const branchOptions = renewBranchOptions(access.teachingBranches, branchCodes);
  const [branchId, setBranchId] = useState(
    branchOptions.length === 1 ? (branchOptions[0]?.value ?? '') : '',
  );
  const [owner, setOwner] = useState(KEEP);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const loadStaff = canAssign && branchId !== '';
  const staff = useAssignableStaff('OPPORTUNITY', branchId || null, loadStaff);
  const staffOptions = (staff.data ?? []).map((s) => ({
    value: s.id,
    label:
      s.role_names.length > 0 ? `${s.display_name} · ${s.role_names.join(', ')}` : s.display_name,
  }));

  async function submit() {
    setBusy(true);
    setError(null);
    try {
      await onRenew(owner === KEEP ? null : owner);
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
      title={`Tái khai thác ${codes.length} cơ hội?`}
      subtitle={selectedSummary('cơ hội', codes)}
      confirmLabel="Tái khai thác"
      canSubmit
      busy={busy}
      error={error}
      onSubmit={() => void submit()}
    >
      <div className="flex flex-col gap-4">
        <p className="text-body">
          Mỗi cơ hội được chọn sinh một cơ hội mới ở L1, loại nguồn Renew, giữ Nguồn và Medium. Cơ
          hội đang chăm sóc tự chuyển Dừng chăm sóc, lý do «Chuyển tái khai thác».
        </p>
        {canAssign && branchOptions.length > 1 && (
          <Field label="Cơ sở của người phụ trách">
            {(field) => (
              <Select
                id={field.id}
                label="Cơ sở của người phụ trách"
                value={branchId}
                onChange={(v) => {
                  setBranchId(v);
                  setOwner(KEEP);
                }}
                options={branchOptions}
                placeholder="Chọn cơ sở"
                className="w-full"
              />
            )}
          </Field>
        )}
        {canAssign && (
          <Field
            label="Nhân sự phụ trách"
            error={staff.isError ? errorOf(staff.error).message : null}
          >
            {(field) => (
              <Select
                id={field.id}
                label="Nhân sự phụ trách"
                value={owner}
                onChange={setOwner}
                options={[{ value: KEEP, label: 'Giữ người phụ trách cũ' }, ...staffOptions]}
                disabled={loadStaff && staff.isPending}
                className="w-full"
              />
            )}
          </Field>
        )}
        <p className="text-caption text-fg-muted">
          {canAssign && owner !== KEEP
            ? 'Người được chọn phụ trách mọi cơ hội mới; cơ hội ở cơ sở khác của người này sẽ bị bỏ qua. '
            : 'Người phụ trách cũ đã nghỉ hoặc chuyển cơ sở thì cơ hội mới về người bấm. '}
          Cơ hội có đơn đã duyệt, hoặc cùng phụ huynh và học sinh đang có cơ hội khác được chăm sóc,
          sẽ bị bỏ qua.
        </p>
      </div>
    </FormDialog>
  );
}
