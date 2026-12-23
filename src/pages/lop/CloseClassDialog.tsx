// Hộp Đóng lớp (LOP-02, Soi UX dòng 20, mig 973): mở hộp là kiểm trước em còn giờ (app.class_close_check), liệt kê em, số giờ, liên kết ghi danh
// và nói việc cần làm tiếp; còn em thì khoá nút Đóng lớp. Luật chặn thật vẫn ở app.transition_class (R-LOP-04).
import { FromLink } from '../../layout/FromLink';
import { errorOf } from '../../lib/db';
import { formatNumber } from '../../lib/format';
import { FormDialog } from '../../ui/Dialogs';
import { Alert, Spinner } from '../../ui/Feedback';
import { useClassCloseCheck } from './useClassData';

export function CloseClassDialog({
  classId,
  title,
  description,
  confirmLabel,
  busy,
  error,
  onClose,
  onConfirm,
}: {
  classId: string;
  title: string;
  description: string;
  confirmLabel: string;
  busy: boolean;
  error: string | null;
  onClose: () => void;
  onConfirm: () => void;
}) {
  const check = useClassCloseCheck(classId, true);
  const blockers = check.data ?? [];
  return (
    <FormDialog
      open
      onOpenChange={(open) => !open && !busy && onClose()}
      title={title}
      confirmLabel={confirmLabel}
      // Soi UX Đào tạo dòng 21: nút đóng hộp không ghi «Huỷ» (dễ nhầm với «Huỷ lớp» trong cùng menu).
      cancelLabel="Quay lại"
      tone="danger"
      canSubmit={check.isSuccess && blockers.length === 0}
      busy={busy}
      error={error}
      onSubmit={onConfirm}
    >
      {check.isPending ? (
        <Spinner label="Đang kiểm học sinh còn giờ…" />
      ) : check.isError ? (
        <Alert tone="danger">{errorOf(check.error).message}</Alert>
      ) : blockers.length > 0 ? (
        <Alert tone="warning" title={`Chưa đóng được: ${blockers.length} học sinh còn giờ.`}>
          <ul className="mt-1 list-disc pl-5">
            {blockers.map((b) => (
              <li key={b.enrollment_id}>
                {b.student_name} · còn {formatNumber(b.hours)} giờ ·{' '}
                <FromLink to={`/crm/ghi-danh/${b.enrollment_id}`}>{b.enrollment_code}</FromLink>
              </li>
            ))}
          </ul>
          <p className="mt-1">Chuyển lớp hoặc dừng học các em này trước, rồi đóng lớp.</p>
        </Alert>
      ) : (
        <p className="text-body">{description}</p>
      )}
    </FormDialog>
  );
}
