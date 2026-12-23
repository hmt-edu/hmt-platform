// Mig 976 (Chat 20:02 22/12): dung lượng tối đa của file nhập lead, chặn trước khi đọc.
const BYTES_PER_MB = 1_048_576; // allow-number: số byte trong một MB

/** File vượt dung lượng tối đa (MB, tham số lead_import_max_mb); chưa đọc được tham số thì không chặn. */
export function tooLarge(bytes: number, maxMb: number | null): boolean {
  return maxMb !== null && bytes > maxMb * BYTES_PER_MB;
}
