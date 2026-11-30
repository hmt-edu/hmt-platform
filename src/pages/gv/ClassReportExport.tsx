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

export function ClassReportExport({
  sessionId,
  primary = false,
  disabled = false,
  label = 'Xuất báo cáo lớp',
  onExported,
}: {
  sessionId: string;
  primary?: boolean;
  /** Còn thay đổi chưa lưu trên trang: lưu xong mới xuất (tệp phải đúng dữ liệu đã lưu). */
  disabled?: boolean;
  /** Nhãn nút; CRM (GV2-08) dùng «Xuất báo cáo lớp thay giáo viên». */
  label?: string | undefined;
  /** Gọi sau khi ghi cờ xuất, để màn gọi (CRM chi tiết buổi) tải lại dữ liệu của mình. */
  onExported?: (() => Promise<unknown> | void) | undefined;
}) {
  const supabase = useDb();
  const client = useQueryClient();
  const toast = useToast();
  const [open, setOpen] = useState(false);
  const [format, setFormat] = useState<Format>('PNG');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const data = useSessionExportData(sessionId, open);
  const loaded = data.data ?? null;
  const ready = loaded !== null && canExportReport(loaded.session);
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
        onExported?.(),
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
      <Button
        variant={primary ? 'primary' : 'secondary'}
        disabled={disabled}
        title={disabled ? 'Lưu thay đổi trước khi xuất báo cáo lớp' : undefined}
        onClick={() => {
          setOpen(true);
          void data.refetch();
        }}
      >
        {label}
      </Button>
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
          {loaded && !ready && (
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
