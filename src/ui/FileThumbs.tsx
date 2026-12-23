// Lưới ảnh/tệp lấy từ kho tệp (Google Drive qua Apps Script): ảnh thu nhỏ hiện sẵn, bấm mở bản đầy ở thẻ mới qua file-view (không có link công khai).
// Dùng cho GV-18 (bài nộp của em), GV-17 (tệp đề), HT-03 (tệp đề). Quyền xem do máy chủ kiểm (app.file_authorize_view); lỗi báo bằng câu của máy chủ.
import { useEffect, useState } from 'react';
import { errorOf, useDb } from '../lib/db';
import { fetchFileBlob } from '../lib/files/fileApi';

export type FileThumbItem = {
  id: string;
  mime_type: string;
  has_thumb: boolean;
};

const PDF = 'application/pdf';

function Thumb({ file, index, label }: { file: FileThumbItem; index: number; label: string }) {
  const supabase = useDb();
  const [url, setUrl] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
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
      .catch((e: unknown) => {
        if (!cancelled) setError(errorOf(e).message);
      });
    return () => {
      cancelled = true;
      if (made) URL.revokeObjectURL(made);
    };
  }, [supabase, file.id, file.has_thumb, isPdf]);

  // Mở thẻ ngay lúc bấm (trình duyệt cho phép), rồi nạp bản đầy vào sau.
  function open() {
    const tab = window.open('about:blank', '_blank');
    fetchFileBlob(supabase, file.id)
      .then((blob) => {
        const href = URL.createObjectURL(blob);
        if (tab) tab.location.href = href;
        else window.location.assign(href);
      })
      .catch((e: unknown) => {
        tab?.close();
        setError(errorOf(e).message);
      });
  }

  return (
    <li className="flex flex-col gap-1">
      <button
        type="button"
        onClick={open}
        aria-label={`Mở ${label} ${index + 1}${isPdf ? ' (PDF)' : ''}`}
        className="focus-ring flex aspect-[3/4] w-full items-center justify-center overflow-hidden rounded-control border border-border bg-canvas hover:bg-hover"
      >
        {url ? (
          <img src={url} alt={`${label} ${index + 1}`} className="h-full w-full object-cover" />
        ) : (
          <span className="text-caption text-fg-muted">
            {isPdf ? 'PDF' : error ? 'Không mở được' : 'Đang tải…'}
          </span>
        )}
      </button>
      {error && (
        <span role="alert" className="text-caption text-danger">
          {error}
        </span>
      )}
    </li>
  );
}

export function FileThumbs({ files, label }: { files: FileThumbItem[]; label: string }) {
  return (
    <ul aria-label={label} className="grid grid-cols-2 gap-3 sm:grid-cols-3">
      {files.map((f, i) => (
        <Thumb key={f.id} file={f} index={i} label={label} />
      ))}
    </ul>
  );
}
