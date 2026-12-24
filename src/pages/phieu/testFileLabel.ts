// Nhãn một ảnh bài làm của Phiếu Test trong hộp hỏi lại khi xoá (mig 1091, Q-190): nêu đúng ảnh nào.
import { formatDateTime } from '../../lib/format';
import type { TestFile } from './TestAttachments';

/** «Tệp 2 · Người tải · 24/12/2026 15:30»; thiếu tên người tải thì bỏ phần đó. */
export function testFileLabel(
  file: Pick<TestFile, 'uploaded_by_name' | 'created_at'>,
  index: number,
): string {
  return [`Tệp ${index + 1}`, file.uploaded_by_name, formatDateTime(file.created_at)]
    .filter(Boolean)
    .join(' · ');
}
