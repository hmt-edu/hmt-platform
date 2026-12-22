// «Xuất kiểm tra đối soát» (mig 870, 935, 985) dùng chung cho hộp «Nạp cả bộ» và nút đứng riêng ở màn Nhập dữ liệu (Chat 00:10 23/12):
// người rà vòng nạp tự xuất cho cơ sở mình chọn, không cần vừa nạp xong. Chỉ Admin (màn QT-18 đã chặn theo quyền; hàm DB kiểm lại).
import { useState } from 'react';
import { errorOf, useDb } from '../../lib/db';
import { useAccess } from '../../nav/AccessContext';
import { Button } from '../../ui/Button';
import { FormDialog } from '../../ui/Dialogs';
import { Alert } from '../../ui/Feedback';
import { Checkbox } from '../../ui/Field';
import { downloadExportCheck, newExportSalt } from './useBundleImport';

/** Muối của lần xuất: chỉ hiện MỘT lần, không lưu ở đâu, không nằm trong file. */
export function ExportSaltNotice({ salt, onHide }: { salt: string; onHide: () => void }) {
  return (
    <Alert tone="warning">
      Muối của lần xuất này (chỉ hiện <b>một lần</b>, không lưu ở đâu, không nằm trong file):{' '}
      <code className="font-mono">{salt}</code>. Ghi lại ngay để người kiểm dùng khi đối chiếu.
      <div className="mt-2">
        <Button onClick={onHide}>Đã ghi lại, ẩn muối</Button>
      </div>
    </Alert>
  );
}

/** Hộp chọn cơ sở rồi xuất. Xuất xong giữ hộp mở để hiện muối; ẩn muối thì đóng hộp. */
export function ExportCheckDialog({
  open,
  onOpenChange,
}: {
  open: boolean;
  onOpenChange: (open: boolean) => void;
}) {
  const supabase = useDb();
  const { allBranches } = useAccess();
  const branches = allBranches.filter((b) => !b.is_office);
  const [picked, setPicked] = useState<string[]>([]);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [salt, setSalt] = useState<string | null>(null);

  function close(next: boolean) {
    if (next) return;
    setPicked([]);
    setError(null);
    setSalt(null);
    onOpenChange(false);
  }
  async function run() {
    const fresh = newExportSalt();
    setBusy(true);
    setError(null);
    setSalt(null);
    try {
      // Giữ đúng thứ tự cơ sở như danh sách (tên file, thứ tự trong file ổn định).
      const codes = branches.map((b) => b.code).filter((c) => picked.includes(c));
      await downloadExportCheck(supabase, codes, fresh);
      setSalt(fresh);
    } catch (e) {
      setError(errorOf(e).message);
    } finally {
      setBusy(false);
    }
  }

  return (
    <FormDialog
      open={open}
      onOpenChange={close}
      title="Xuất kiểm tra đối soát"
      subtitle="Chọn cơ sở cần đối từng dòng. File tải về máy bạn, có mã băm, không có họ tên hay SĐT."
      confirmLabel="Xuất"
      canSubmit={picked.length > 0 && !salt}
      busy={busy}
      error={error}
      onSubmit={() => void run()}
    >
      <fieldset className="flex flex-col gap-1" disabled={busy || Boolean(salt)}>
        <legend className="mb-1 text-caption text-fg-muted">Cơ sở</legend>
        {branches.map((b) => (
          <Checkbox
            key={b.code}
            label={`${b.code} · ${b.name}`}
            checked={picked.includes(b.code)}
            onChange={(e) =>
              setPicked((cur) =>
                e.target.checked ? [...cur, b.code] : cur.filter((c) => c !== b.code),
              )
            }
          />
        ))}
      </fieldset>
      {salt && <ExportSaltNotice salt={salt} onHide={() => close(false)} />}
    </FormDialog>
  );
}
