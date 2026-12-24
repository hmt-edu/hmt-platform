// Chuẩn bị tệp trước khi gửi kho (Phiếu Test và tệp đề của giáo viên; bài nộp HT-04 có luồng riêng ở SubmitPanel).
// Mọi lỗi là HmtError có câu tiếng Việt cụ thể: errorOf giữ nguyên câu, không đổi thành «Có lỗi xảy ra» (Phiếu Test 24/12).
// Giới hạn đọc từ app.file_upload_limits (tham số cài đặt), kiểm TRƯỚC khi gửi; máy chủ vẫn kiểm lại.
import { HmtError } from '../db';
import type { FileToUpload } from './fileApi';
import { compressImage } from './imageCompress';
import { decodeFailureMessage, isHeic } from './imageProcess';

const PDF = 'application/pdf';
const MB = 1024 * 1024; // allow-number: đổi MB sang byte

/** Giới hạn tải tệp, đúng khuôn app.file_upload_limits(). */
export interface UploadLimits {
  max_mb: number;
  max_count: number;
  max_total_mb: number;
}

/** Số tệp mỗi lần gửi: kiểm trước khi nén (đỡ chờ nén cả chục ảnh rồi mới báo). */
export function checkCount(count: number, limits: UploadLimits): void {
  if (count > limits.max_count)
    throw new HmtError(
      'HMT_TEP_QUA_NHIEU',
      `Mỗi lần gửi tối đa ${limits.max_count} tệp, anh/chị đang chọn ${count}. Gửi làm nhiều lần.`,
    );
}

/** Một tệp thành dữ liệu gửi đi: ảnh nén (thang xám hoặc giữ màu) kèm ảnh thu nhỏ; PDF giữ nguyên; loại khác báo rõ. */
export async function prepareFile(file: File, opts: { keepColor: boolean }): Promise<FileToUpload> {
  if (file.type === PDF) return { blob: file, thumb: null, mime: PDF };
  // HEIC trên Windows thường có loại tệp trống: nhận theo đuôi để báo đúng cách xử lý, không báo «không phải ảnh».
  if (!file.type.startsWith('image/') && !isHeic(file.name, file.type))
    throw new HmtError(
      'HMT_TEP_SAI_LOAI',
      `«${file.name}» không phải ảnh hay PDF. Chỉ nhận ảnh (JPG, PNG, HEIC) hoặc PDF.`,
    );
  if (isHeic(file.name, file.type) && !file.type.startsWith('image/'))
    throw new HmtError('HMT_ANH_KHONG_DOC', decodeFailureMessage(file.name, file.type));
  const processed = await compressImage(file, opts);
  return { blob: processed.blob, thumb: processed.thumb, mime: processed.mime };
}

/** Cỡ từng tệp và tổng sau khi nén (đúng số máy chủ sẽ đo). */
export function checkSizes(
  prepared: ReadonlyArray<{ name: string; file: FileToUpload }>,
  limits: UploadLimits,
): void {
  for (const p of prepared) {
    if (p.file.blob.size > limits.max_mb * MB)
      throw new HmtError(
        'HMT_TEP_QUA_LON',
        `Tệp «${p.name}» quá lớn (${(p.file.blob.size / MB).toFixed(1)} MB, tối đa ${limits.max_mb} MB).`,
      );
  }
  const total = prepared.reduce((sum, p) => sum + p.file.blob.size + (p.file.thumb?.size ?? 0), 0);
  if (total > limits.max_total_mb * MB)
    throw new HmtError(
      'HMT_TEP_TONG_QUA_LON',
      `Tổng dung lượng ${(total / MB).toFixed(1)} MB, quá ${limits.max_total_mb} MB mỗi lần gửi. Gửi làm hai lần.`,
    );
}

/** Cả lô: đếm, chuẩn bị từng tệp, kiểm cỡ. Trả dữ liệu đúng thứ tự đã chọn. */
export async function prepareBatch(
  files: File[],
  limits: UploadLimits,
  opts: { keepColor: boolean },
): Promise<FileToUpload[]> {
  checkCount(files.length, limits);
  const prepared = await Promise.all(
    files.map(async (f) => ({ name: f.name, file: await prepareFile(f, opts) })),
  );
  checkSizes(prepared, limits);
  return prepared.map((p) => p.file);
}
