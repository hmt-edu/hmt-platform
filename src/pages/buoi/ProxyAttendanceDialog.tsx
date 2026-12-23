// BUOI-02 Nhập thay điểm danh giáo viên (hộp thoại K08, R-GIO-11): chọn trạng thái từng em (sẵn giá trị đang có), lý do bắt buộc.
// Chỉ gửi em đã đổi. Quyền và nhật ký do máy chủ (app.enter_for_teacher). Chưa có khung canvas: dựng theo khuôn K08.
import { useState } from 'react';
import { errorOf } from '../../lib/db';
import { Button } from '../../ui/Button';
import { FormDialog } from '../../ui/Dialogs';
import { TextAreaField } from '../../ui/Field';
import { OptionalSelect } from '../../ui/OptionalSelect';
import { useToast } from '../../ui/toastContext';
import { useLeadCatalogs } from '../lead/useCatalogs';
import type { RecordStudent } from './sessionTypes';
import { useProxyAttendance } from './useSessionData';

type Props = { sessionId: string; students: RecordStudent[]; onClose: () => void };

export function ProxyAttendanceDialog({ open, ...props }: Props & { open: boolean }) {
  return open ? <Body {...props} /> : null;
}

function Body({ sessionId, students, onClose }: Props) {
  const toast = useToast();
  const catalogs = useLeadCatalogs();
  const proxy = useProxyAttendance(sessionId);
  const [picked, setPicked] = useState<Record<string, string>>({});
  const [reason, setReason] = useState('');
  const [error, setError] = useState<string | null>(null);
  const entries = students.flatMap((s) => {
    const next = picked[s.student_id];
    return next && next !== s.teacher_status_code
      ? [{ student_id: s.student_id, status_code: next }]
      : [];
  });

  // Nút «Còn lại: Có mặt»: điền Có mặt cho các em chưa chọn (mã danh mục cố định CO_MAT, như AttendanceStatus).
  const present = catalogs.options('ATTENDANCE_STATUS').find((o) => o.value === 'CO_MAT');
  const unset = students.filter((s) => !(picked[s.student_id] ?? s.teacher_status_code));

  async function submit() {
    setError(null);
    try {
      await proxy.mutateAsync({ entries, reason: reason.trim() });
      toast({ tone: 'success', title: 'Đã nhập thay điểm danh' });
      onClose();
    } catch (e) {
      setError(errorOf(e).message);
    }
  }

  return (
    <FormDialog
      open
      onOpenChange={(o) => !o && onClose()}
      title="Nhập thay điểm danh"
      confirmLabel="Lưu nhập thay"
      cancelLabel="Đóng"
      canSubmit={entries.length > 0 && reason.trim() !== ''}
      busy={proxy.isPending}
      error={error}
      onSubmit={() => void submit()}
    >
      <div className="flex flex-col gap-3">
        <p className="text-body">
          Ghi vào cột điểm danh giáo viên. Hệ thống lưu người nhập thay và lý do.
        </p>
        {/* Soi UX Đào tạo dòng 104: mỗi dòng có tên, mã em (trước đây chỉ có ô chọn, không biết ô nào của em nào). */}
        <ul className="flex flex-col divide-y divide-border-subtle">
          {students.map((s) => (
            <li key={s.student_id} className="flex items-center gap-3 py-2">
              <div className="min-w-0 flex-1">
                <p className="truncate text-body">
                  {s.full_name}
                  {s.is_trial && <span className="text-caption text-fg-muted"> · học thử</span>}
                </p>
                <p className="text-caption text-fg-muted tabular">{s.student_code}</p>
              </div>
              <div className="w-44 shrink-0">
                <OptionalSelect
                  label={`Điểm danh của ${s.full_name}`}
                  value={picked[s.student_id] ?? s.teacher_status_code ?? ''}
                  onChange={(v) => setPicked((p) => ({ ...p, [s.student_id]: v }))}
                  options={catalogs.options('ATTENDANCE_STATUS')}
                  placeholder="Chưa điểm danh"
                />
              </div>
            </li>
          ))}
        </ul>
        {unset.length > 0 && present && (
          <div>
            <Button
              variant="secondary"
              size="sm"
              onClick={() =>
                setPicked((p) => ({
                  ...p,
                  ...Object.fromEntries(unset.map((s) => [s.student_id, present.value])),
                }))
              }
            >
              Còn lại ({unset.length}): {present.label}
            </Button>
          </div>
        )}
        <TextAreaField
          label="Lý do"
          required
          value={reason}
          onChange={(e) => setReason(e.target.value)}
        />
      </div>
    </FormDialog>
  );
}
