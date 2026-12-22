// Hộp chạy đợt Lên khối (KH-08), sửa lỗi CHẶN Soi UX 22/12 (Chat 12:48): BẮT chọn một cơ sở (mặc định theo bộ lọc cơ sở đang xem),
// số em tính lại theo đúng cơ sở chọn, xác nhận bằng cách gõ lại số học sinh. Máy chủ kiểm phạm vi và số em (mig run_grade_promotion).
import { useEffect, useState } from 'react';
import { FormDialog, Summary } from '../../ui/Dialogs';
import { TextField } from '../../ui/Field';
import { Combobox } from '../../ui/Inputs';
import { afterExclusion } from './gradePromotionLogic';
import { usePromotionPreview } from './useGradePromotionData';

export type ExcludedStudent = { graduating: boolean; branchCode: string };

export function RunPromotionDialog({
  open,
  onOpenChange,
  branches,
  defaultBranchId,
  excluded,
  busy,
  error,
  onConfirm,
}: {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  branches: { id: string; code: string; name: string }[];
  /** Cơ sở đang lọc trên danh sách (nếu có). */
  defaultBranchId: string | undefined;
  excluded: Map<string, ExcludedStudent>;
  busy: boolean;
  error: string | null;
  onConfirm: (branchId: string, expectedCount: number) => void;
}) {
  const [branchId, setBranchId] = useState('');
  const [typed, setTyped] = useState('');
  useEffect(() => {
    if (open) {
      setBranchId(defaultBranchId ?? '');
      setTyped('');
    }
  }, [open, defaultBranchId]);

  const branch = branches.find((b) => b.id === branchId);
  const preview = usePromotionPreview(
    branchId ? { branch_id: branchId } : {},
    0,
    open && branchId ? 1 : null,
  );
  const own = [...excluded.values()].filter((e) => e.branchCode === branch?.code);
  const after =
    preview.data && branchId
      ? afterExclusion(preview.data, {
          count: own.length,
          graduating: own.filter((e) => e.graduating).length,
        })
      : null;
  const matches = after !== null && after.total > 0 && typed.trim() === String(after.total);

  return (
    <FormDialog
      open={open}
      onOpenChange={onOpenChange}
      title="Xác nhận lên khối đầu năm học"
      confirmLabel="Lên khối"
      canSubmit={matches && !preview.isFetching}
      busy={busy}
      error={error}
      onSubmit={() => after && onConfirm(branchId, after.total)}
    >
      <Combobox
        label="Cơ sở"
        required
        options={branches.map((b) => ({ value: b.id, label: `${b.code} ${b.name}` }))}
        value={branchId ? [branchId] : []}
        onChange={(v) => {
          setBranchId(v.at(-1) ?? '');
          setTyped('');
        }}
        placeholder="Chọn cơ sở"
      />
      {after && (
        <Summary
          rows={[
            { label: 'Lên một khối', value: String(after.promoting) },
            { label: 'Tốt nghiệp (lớp 12)', value: String(after.graduating) },
            { label: 'Loại trừ', value: String(own.length) },
          ]}
        />
      )}
      {after && (
        <TextField
          label={`Gõ lại số học sinh sẽ đổi (${after.total}) để xác nhận`}
          required
          inputMode="numeric"
          value={typed}
          onChange={(e) => setTyped(e.target.value)}
          invalid={typed.trim() !== '' && !matches}
          error={typed.trim() !== '' && !matches ? 'Số chưa khớp.' : undefined}
        />
      )}
      <p className="text-body text-fg-muted">
        Mỗi học sinh lên một khối; lớp 12 chuyển sang tốt nghiệp. Hoàn tác cả đợt được trong số ngày
        cho phép.
      </p>
    </FormDialog>
  );
}
