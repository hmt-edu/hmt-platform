// GV2-02 Báo cáo lớp: nút «Xuất báo cáo lớp» trên trang Buổi dạy (khung GV2-01) và hộp thoại chọn ảnh hoặc PDF.
// Đọc app.session_export_data (migration 748), tạo tệp trên trình duyệt, xuất xong ghi cờ buổi app.mark_class_report_exported (R-GV-22, migration 731).
// Giáo viên tự gửi tệp vào nhóm Zalo lớp (R-V2-40); phụ huynh trong nhóm thấy nhận xét của các em khác (anh đã chấp nhận).
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { useState } from 'react';
import logoUrl from '../../../design/hmt-platform/assets/hmt-logo-cropped.svg';
import { errorOf, rpc, useDb } from '../../lib/db';
import { formatDateTime } from '../../lib/format';
import { downloadCanvas } from '../../print/canvasFile';
import { Button } from '../../ui/Button';
import { FormDialog } from '../../ui/Dialogs';
import { Spinner } from '../../ui/Feedback';
import { Field } from '../../ui/Field';
import { Select } from '../../ui/Overlays';
import { useToast } from '../../ui/toastContext';
import {
  buildClassReport,
  canExportReport,
  canSubmitExport,
  reportFileName,
  sessionExportKey,
  type SessionExportData,
} from './classReport';
import { cn } from '../../ui/cn';
import { classReportToPrintHtml, drawClassReport } from './classReportRender';
import { loadImage, printHtml } from './exportRender';

type Format = 'PNG' | 'PDF';

function useSessionExportData(sessionId: string, enabled: boolean) {
  const supabase = useDb();
  return useQuery({
    queryKey: sessionExportKey(sessionId),
    enabled,
    retry: false,
    queryFn: () =>
      rpc<SessionExportData>(supabase, 'session_export_data', { p_session_id: sessionId }),
  });
}

/** Câu báo của máy chủ khi buổi không có em nào (HMT_BUOI_KHONG_CO_HOC_SINH, mig 884): nút khoá hiện đúng câu này. */
export const NO_STUDENTS_REPORT = 'Buổi không có học sinh nào nên không có báo cáo lớp để xuất.';

export function ClassReportExport({
  sessionId,
  primary = false,
  disabled = false,
  blocked,
  open: openProp,
  onOpenChange,
}: {
  sessionId: string;
  primary?: boolean;
  /** Còn thay đổi chưa lưu trên trang: lưu xong mới xuất (tệp phải đúng dữ liệu đã lưu). */
  disabled?: boolean;
  /**
   * Khoá hẳn nút, rê chuột hiện lý do (như «Đánh dấu đã xong»; Chat 18:12 15/12): buổi không còn em nào thì không có báo cáo lớp.
   * Dùng aria-disabled để còn rê chuột đọc được lý do.
   */
  blocked?: string | undefined;
  /** Mở hộp từ ngoài (menu ⌄ ở chân S08, Chat 03:24 15/12); có hàm này thì không vẽ nút «Xuất báo cáo lớp». */
  open?: boolean | undefined;
  onOpenChange?: ((open: boolean) => void) | undefined;
}) {
  const supabase = useDb();
  const client = useQueryClient();
  const toast = useToast();
  const [ownOpen, setOwnOpen] = useState(false);
  const controlled = onOpenChange !== undefined;
  const open = controlled ? Boolean(openProp) : ownOpen;
  const setOpen = (next: boolean) => (controlled ? onOpenChange(next) : setOwnOpen(next));
  const [format, setFormat] = useState<Format>('PNG');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const data = useSessionExportData(sessionId, open);
  const loaded = data.data ?? null;
  // Buổi không còn em nào thì không có báo cáo lớp (Chat 10:26 15/12; máy chủ cũng chặn ghi cờ «đã xuất»).
  const noStudents = loaded !== null && loaded.attendance.total === 0;
  const ready = loaded !== null && !noStudents && canExportReport(loaded.session);
  const last = loaded?.report_exported ?? null;

  function close() {
    if (busy) return;
    setOpen(false);
    setError(null);
  }

  async function run() {
    if (
      !loaded ||
      !canSubmitExport({ ready, busy, isFetching: data.isFetching, isError: data.isError })
    )
      return;
    setBusy(true);
    setError(null);
    try {
      const report = buildClassReport(loaded);
      const { class_code, session_date } = loaded.session;
      if (format === 'PNG') {
        const canvas = drawClassReport(report, await loadImage(logoUrl));
        await downloadCanvas(canvas, reportFileName(class_code, session_date, 'png'));
      } else {
        await printHtml(classReportToPrintHtml(report, logoUrl));
      }
      await rpc(supabase, 'mark_class_report_exported', { p_session_id: sessionId });
      await Promise.all([
        client.invalidateQueries({ queryKey: ['gv-session-overview', sessionId] }),
        client.invalidateQueries({ queryKey: sessionExportKey(sessionId) }),
      ]);
      toast({ tone: 'success', title: 'Đã xuất báo cáo lớp' });
      setOpen(false);
    } catch (e) {
      setError(errorOf(e).message);
    } finally {
      setBusy(false);
    }
  }

  return (
    <>
      {!controlled && (
        <Button
          variant={primary ? 'primary' : 'secondary'}
          disabled={disabled && !blocked}
          aria-disabled={blocked ? 'true' : undefined}
          title={blocked ?? (disabled ? 'Lưu thay đổi trước khi xuất báo cáo lớp' : undefined)}
          className={cn(blocked && 'cursor-not-allowed opacity-45')}
          onClick={() => {
            if (blocked) return;
            setOpen(true);
            void data.refetch();
          }}
        >
          Xuất báo cáo lớp
        </Button>
      )}
      {open && (
        <FormDialog
          open
          onOpenChange={(o) => !o && close()}
          title="Xuất báo cáo lớp"
          subtitle={
            loaded
              ? `${loaded.session.class_code} · ${loaded.attendance.present}/${loaded.attendance.total} em có mặt`
              : undefined
          }
          confirmLabel={busy ? 'Đang tạo…' : 'Xuất'}
          canSubmit={canSubmitExport({
            ready,
            busy,
            isFetching: data.isFetching,
            isError: data.isError,
          })}
          busy={busy}
          error={error ?? (data.isError ? errorOf(data.error).message : null)}
          onSubmit={() => void run()}
        >
          {data.isFetching && <Spinner />}
          {noStudents && (
            <p className="text-body text-fg-muted">
              {NO_STUDENTS_REPORT} Buổi này cần Vận hành xử lý: huỷ buổi và xếp học lại.
            </p>
          )}
          {loaded && !noStudents && !ready && (
            <p className="text-body text-fg-muted">
              Buổi chưa tới giờ học hoặc chưa chốt nên chưa xuất báo cáo lớp.
            </p>
          )}
          {loaded && (
            <>
              <Field label="Định dạng">
                {(field) => (
                  <Select
                    id={field.id}
                    label="Định dạng"
                    value={format}
                    onChange={(v) => setFormat(v === 'PDF' ? 'PDF' : 'PNG')}
                    options={[
                      { value: 'PNG', label: 'Ảnh dài (PNG) gửi nhóm Zalo lớp' },
                      { value: 'PDF', label: 'PDF khổ A4 (qua hộp thoại in, chọn Lưu thành PDF)' },
                    ]}
                  />
                )}
              </Field>
              <p className="text-caption text-fg-muted">
                Báo cáo gồm nhận xét và điểm của từng em; phụ huynh trong nhóm Zalo lớp sẽ thấy nhận
                xét của các em khác. Tệp tạo trên trình duyệt, không lưu lên máy chủ. Thầy cô tự gửi
                vào nhóm.
              </p>
              {last && (
                <p className="text-caption text-fg-muted">
                  Đã xuất lần cuối {formatDateTime(last.exported_at)}
                  {last.exported_by_name ? ` bởi ${last.exported_by_name}` : ''}.
                </p>
              )}
            </>
          )}
        </FormDialog>
      )}
    </>
  );
}
