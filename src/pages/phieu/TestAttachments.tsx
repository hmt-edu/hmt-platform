// Thẻ «Tệp đính kèm» của Phiếu Test (A3, mig 782): ảnh bài làm của học sinh, lưu ở kho tệp (Google Drive qua Apps Script).
// Tải lên: người có quyền Sửa phiếu (phiếu chưa Huỷ). Xem: người có quyền Xem phiếu, mở qua file-view (không có link công khai).
// Quyền, giới hạn, chặn trùng do máy chủ kiểm; ở đây chỉ nén ảnh (thang xám), gọi và báo lỗi bằng câu của máy chủ.
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { useEffect, useState } from 'react';
import { errorOf, HmtError, rpc, useDb } from '../../lib/db';
import { fetchFileBlob, uploadFiles } from '../../lib/files/fileApi';
import { prepareBatch, type UploadLimits } from '../../lib/files/prepareUpload';
import { formatDateTime } from '../../lib/format';
import { FileUpload } from '../../ui/Inputs';
import { useToast } from '../../ui/toastContext';
import { TestCard } from './TestCard';

export type TestFile = {
  id: string;
  mime_type: string;
  size_bytes: number;
  has_thumb: boolean;
  created_at: string;
  uploaded_by_name: string | null;
};

const PDF = 'application/pdf';

function Thumb({ file, index }: { file: TestFile; index: number }) {
  const supabase = useDb();
  const [url, setUrl] = useState<string | null>(null);
  const isPdf = file.mime_type === PDF;
  useEffect(() => {
    if (isPdf) return undefined;
    let made: string | null = null;
    let cancelled = false;
    fetchFileBlob(supabase, file.id, { thumb: file.has_thumb })
      .then((blob) => {
        if (cancelled) return;
        made = URL.createObjectURL(blob);
        setUrl(made);
      })
      .catch(() => undefined);
    return () => {
      cancelled = true;
      if (made) URL.revokeObjectURL(made);
    };
  }, [supabase, file.id, file.has_thumb, isPdf]);

  // Mở bản đầy trong thẻ mới: mở thẻ ngay lúc bấm (trình duyệt cho phép), rồi nạp ảnh vào sau.
  function open() {
    const tab = window.open('about:blank', '_blank');
    fetchFileBlob(supabase, file.id)
      .then((blob) => {
        const href = URL.createObjectURL(blob);
        if (tab) tab.location.href = href;
        else window.location.assign(href);
      })
      .catch(() => tab?.close());
  }

  return (
    <li className="flex flex-col gap-1">
      <button
        type="button"
        onClick={open}
        aria-label={`Mở tệp ${index + 1}${isPdf ? ' (PDF)' : ''}`}
        className="focus-ring flex aspect-[3/4] w-full items-center justify-center overflow-hidden rounded-control border border-border bg-canvas hover:bg-hover"
      >
        {url ? (
          <img src={url} alt={`Bài làm ${index + 1}`} className="h-full w-full object-cover" />
        ) : (
          <span className="text-caption text-fg-muted">{isPdf ? 'PDF' : 'Đang tải…'}</span>
        )}
      </button>
      <span className="text-caption text-fg-muted">
        {file.uploaded_by_name ? `${file.uploaded_by_name} · ` : ''}
        {formatDateTime(file.created_at)}
      </span>
    </li>
  );
}

export function TestAttachments({ testId, canUpload }: { testId: string; canUpload: boolean }) {
  const supabase = useDb();
  const queryClient = useQueryClient();
  const toast = useToast();
  const [busy, setBusy] = useState(false);
  const key = ['test-files', testId];
  const files = useQuery({
    queryKey: key,
    queryFn: () => rpc<TestFile[]>(supabase, 'list_test_files', { p_test_id: testId }),
  });

  // Giới hạn đọc từ tham số cài đặt để báo trước khi gửi (số tệp, MB mỗi tệp, tổng MB); máy chủ kiểm lại.
  const limits = useQuery({
    queryKey: ['file-upload-limits'],
    queryFn: () => rpc<UploadLimits>(supabase, 'file_upload_limits'),
    enabled: canUpload,
    staleTime: 5 * 60 * 1000, // allow-number: giới hạn ít đổi, giữ 5 phút
  });

  async function onFiles(picked: File[]) {
    if (picked.length === 0) return;
    setBusy(true);
    try {
      const lim = limits.data ?? (await limits.refetch({ throwOnError: true })).data;
      if (!lim) throw new HmtError('HMT_LOI', 'Chưa tải được giới hạn tệp. Thử lại sau.');
      // Lỗi chuẩn bị (sai loại, HEIC chưa đọc được, quá cỡ) là HmtError có câu cụ thể (Phiếu Test 24/12).
      const prepared = await prepareBatch(picked, lim, { keepColor: false });
      await uploadFiles(supabase, {
        kind: 'BAI_TEST',
        assignmentId: null,
        studentId: null,
        testId,
        files: prepared,
      });
      await queryClient.invalidateQueries({ queryKey: key });
      toast({ title: `Đã đính kèm ${prepared.length} tệp.` });
    } catch (e) {
      toast({ tone: 'danger', title: errorOf(e).message });
    } finally {
      setBusy(false);
    }
  }

  const rows = files.data ?? [];
  return (
    <TestCard title="Tệp đính kèm">
      {files.isError ? (
        <p className="text-body text-fg-muted">{errorOf(files.error).message}</p>
      ) : files.isPending ? (
        <p className="text-body text-fg-muted">Đang tải…</p>
      ) : rows.length === 0 ? (
        <p className="text-body text-fg-muted">Chưa có ảnh bài làm.</p>
      ) : (
        <ul aria-label="Ảnh bài làm" className="grid grid-cols-2 gap-3 sm:grid-cols-3">
          {rows.map((f, i) => (
            <Thumb key={f.id} file={f} index={i} />
          ))}
        </ul>
      )}
      {canUpload && (
        <div className="flex flex-col gap-1">
          <FileUpload label="Thêm ảnh bài làm" available={!busy} onFiles={(f) => void onFiles(f)} />
          {busy && <p className="text-caption text-fg-muted">Đang gửi ảnh…</p>}
        </div>
      )}
    </TestCard>
  );
}
