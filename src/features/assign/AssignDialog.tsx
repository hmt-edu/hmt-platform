// TS-05 Giao người phụ trách (khuôn K4 ③ FormDialog): chọn cơ sở rồi chọn nhân sự thuộc cơ sở đó, giao một hoặc nhiều
// bản ghi. Hàm trong cơ sở dữ liệu kiểm quyền Giao việc và cùng cơ sở; hộp chỉ hiện lỗi của hàm.
// Việc 7.3 (18/12): chọn thêm Stage, Sub-stage (không bắt buộc); hàm DB đi qua đúng luật chuyển giai đoạn.
import { useMemo, useState } from 'react';
import { useAuth } from '../../lib/auth/authContext';
import { errorOf } from '../../lib/db';
import { useAccess } from '../../nav/AccessContext';
import { FormDialog } from '../../ui/Dialogs';
import { downloadText, toCsv } from '../../pages/lead/csv';
import { useLeadCatalogs } from '../../pages/lead/useCatalogs';
import { Checkbox, Field } from '../../ui/Field';
import { Dialog, Select } from '../../ui/Overlays';
import { Button } from '../../ui/Button';
import { vnDayBounds } from '../../lib/vnDay';
import {
  assignStageOptions,
  assignSubstageOptions,
  assignSummary,
  needsIrreversibleConfirm,
  skippedListTruncated,
  skippedReasonLines,
  substageRequired,
  type AssignEntity,
  type AssignResult,
} from './assignStage';
import { selectedSummary } from './assignText';
import { useAssignableStaff } from './useAssignableStaff';

/** Mục «Giữ nguyên» / «Không chọn» trong ô chọn (Radix Select không nhận giá trị rỗng). */
const NONE = '__none__';

/** Giai đoạn chọn kèm khi giao (null = giữ nguyên giai đoạn). */
export type AssignStage = { stage: string; substage: string | null; confirmIrreversible: boolean };

export type AssignDialogProps = {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  /** LEAD, OPPORTUNITY (hàm list_assignable_staff, assign_with_stage). */
  entityType: AssignEntity;
  /** "lead", "cơ hội": dùng trong tiêu đề và dòng mô tả. */
  noun: string;
  /** Mã các bản ghi đã chọn. */
  codes: string[];
  /** Mã cơ sở của các bản ghi đã chọn: cùng một cơ sở thì chọn sẵn cơ sở đó. */
  branchCodes: string[];
  /** Một bản ghi: người đang phụ trách, chọn sẵn trong ô Nhân sự (Soi UX 22/12, TS-L9 dòng 21). */
  currentOwnerId?: string | null | undefined;
  /** Giao thật. Ném lỗi (HmtError) thì hộp hiện câu lỗi; trả kết quả có bản ghi bỏ qua thì hộp nêu đủ lý do trước khi đóng. */
  onAssign: (
    ownerId: string,
    ownerName: string,
    stage: AssignStage | null,
  ) => Promise<AssignResult | void>;
};

/** Kết quả hàng loạt có bản ghi bị bỏ qua (cùng khuôn hộp Huỷ nhiều lead): gom theo lý do, ở lại tới khi người dùng đóng. */
function SkippedResult({
  entityType,
  noun,
  ownerName,
  result,
  onClose,
}: Pick<AssignDialogProps, 'entityType' | 'noun'> & {
  ownerName: string;
  result: AssignResult;
  onClose: () => void;
}) {
  const exportSkipped = () =>
    downloadText(
      `${entityType === 'LEAD' ? 'lead' : 'co-hoi'}-bo-qua-${vnDayBounds().dateKey}.csv`,
      toCsv(result.skipped, [
        { key: 'code', label: 'Mã' },
        { key: 'reason', label: 'Lý do bỏ qua' },
      ]),
    );
  return (
    <Dialog
      open
      onOpenChange={(o) => !o && onClose()}
      title={assignSummary(noun, ownerName, result)}
      footer={<Button onClick={onClose}>Đóng</Button>}
    >
      <div className="flex flex-col items-start gap-3">
        <ul className="flex max-h-60 list-disc flex-col gap-1 overflow-y-auto pl-5 text-body">
          {skippedReasonLines(result).map((line) => (
            <li key={line}>{line}</li>
          ))}
        </ul>
        {skippedListTruncated(result) && (
          <Button onClick={exportSkipped}>Xuất danh sách bỏ qua</Button>
        )}
      </div>
    </Dialog>
  );
}

/** Mỗi lần mở là một biểu mẫu mới (chọn lại từ đầu, chọn sẵn cơ sở nếu rõ). */
export function AssignDialog(props: AssignDialogProps) {
  return props.open ? <AssignForm {...props} /> : null;
}

function AssignForm({
  open,
  onOpenChange,
  entityType,
  noun,
  codes,
  branchCodes,
  currentOwnerId,
  onAssign,
}: AssignDialogProps) {
  const { claims } = useAuth();
  const access = useAccess();
  const branchOptions = useMemo(
    () =>
      access.teachingBranches
        .filter((b) => access.seesAllBranches || b.code === claims?.branchCode)
        .map((b) => ({ value: b.id, label: `${b.code} ${b.name}` })),
    [access.teachingBranches, access.seesAllBranches, claims?.branchCode],
  );
  const [branchId, setBranchId] = useState(() => {
    const codesOnly = [...new Set(branchCodes)];
    const byRows =
      codesOnly.length === 1
        ? access.teachingBranches.find((b) => b.code === codesOnly[0])
        : undefined;
    return byRows?.id ?? (branchOptions.length === 1 ? (branchOptions[0]?.value ?? '') : '');
  });
  const [ownerId, setOwnerId] = useState(currentOwnerId ?? '');
  const catalogs = useLeadCatalogs();
  const [stage, setStage] = useState('');
  const [substage, setSubstage] = useState('');
  const [confirmed, setConfirmed] = useState(false);
  const stageOptions = assignStageOptions(entityType, catalogs);
  const substageOptions = assignSubstageOptions(entityType, catalogs, stage);
  const needSubstage = substageRequired(entityType, substageOptions);
  const needConfirm = needsIrreversibleConfirm(entityType, stage);
  const stageReady =
    stage === '' || ((!needSubstage || substage !== '') && (!needConfirm || confirmed));
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [done, setDone] = useState<{ ownerName: string; result: AssignResult } | null>(null);

  const staff = useAssignableStaff(entityType, branchId || null, branchId !== '');
  const staffOptions = (staff.data ?? []).map((s) => ({
    value: s.id,
    label:
      s.role_names.length > 0 ? `${s.display_name} · ${s.role_names.join(', ')}` : s.display_name,
  }));
  const staffError = staff.isError ? errorOf(staff.error).message : null;

  async function submit() {
    const owner = staff.data?.find((s) => s.id === ownerId);
    if (!owner) return;
    setBusy(true);
    setError(null);
    try {
      const result = await onAssign(
        owner.id,
        owner.display_name,
        stage === ''
          ? null
          : { stage, substage: substage === '' ? null : substage, confirmIrreversible: confirmed },
      );
      if (result && result.skipped.length > 0) setDone({ ownerName: owner.display_name, result });
      else onOpenChange(false);
    } catch (e) {
      setError(errorOf(e).message);
    } finally {
      setBusy(false);
    }
  }

  if (done) {
    return (
      <SkippedResult
        entityType={entityType}
        noun={noun}
        ownerName={done.ownerName}
        result={done.result}
        onClose={() => onOpenChange(false)}
      />
    );
  }
  return (
    <FormDialog
      open={open}
      onOpenChange={onOpenChange}
      title={`Assign ${noun}`}
      subtitle={selectedSummary(noun, codes)}
      confirmLabel="Assign"
      canSubmit={branchId !== '' && ownerId !== '' && stageReady}
      busy={busy}
      error={error}
      onSubmit={() => void submit()}
    >
      <div className="flex flex-col gap-4">
        <Field label="Cơ sở" required>
          {(field) => (
            <Select
              id={field.id}
              label="Cơ sở"
              value={branchId}
              onChange={(v) => {
                setBranchId(v);
                setOwnerId('');
              }}
              options={branchOptions}
              placeholder="Chọn cơ sở"
              className="w-full"
            />
          )}
        </Field>
        <Field label="Nhân sự phụ trách" required error={staffError}>
          {(field) => (
            <Select
              id={field.id}
              label="Nhân sự phụ trách"
              value={ownerId}
              onChange={setOwnerId}
              options={staffOptions}
              placeholder={
                branchId === ''
                  ? 'Chọn cơ sở trước'
                  : staff.isPending
                    ? 'Đang tải…'
                    : 'Chọn nhân sự'
              }
              disabled={branchId === '' || staff.isPending}
              className="w-full"
            />
          )}
        </Field>
        <Field label="Stage">
          {(field) => (
            <Select
              id={field.id}
              label="Stage"
              value={stage === '' ? NONE : stage}
              onChange={(v) => {
                setStage(v === NONE ? '' : v);
                setSubstage('');
                setConfirmed(false);
              }}
              options={[{ value: NONE, label: 'Giữ nguyên' }, ...stageOptions]}
              className="w-full"
            />
          )}
        </Field>
        {substageOptions.length > 0 && (
          <Field label="Sub-stage" required={needSubstage}>
            {(field) => (
              <Select
                id={field.id}
                label="Sub-stage"
                value={substage === '' && !needSubstage ? NONE : substage}
                onChange={(v) => setSubstage(v === NONE ? '' : v)}
                options={
                  needSubstage
                    ? substageOptions
                    : [{ value: NONE, label: 'Không chọn' }, ...substageOptions]
                }
                placeholder="Chọn Sub-stage"
                requiredEmpty={needSubstage && substage === ''}
                className="w-full"
              />
            )}
          </Field>
        )}
        {needConfirm && (
          <Checkbox
            label={`Tôi xác nhận: Chuyển ${stage} không hoàn tác được`}
            checked={confirmed}
            onChange={(e) => setConfirmed(e.target.checked)}
          />
        )}
      </div>
    </FormDialog>
  );
}
