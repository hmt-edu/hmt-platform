// Xác thực lời gọi Function file-cleanup (G-DON-KHO PR3, migration 786): header x-file-cleanup-token phải khớp secret FILE_CLEANUP_TOKEN.
// So sánh hằng thời gian: băm SHA-256 cả hai rồi so từng byte, không dừng sớm. Thiếu secret hoặc thiếu header → từ chối.

export const TOKEN_HEADER = 'x-file-cleanup-token';

async function sha256(text: string): Promise<Uint8Array> {
  return new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text)));
}

export async function tokenMatches(given: string | null, expected: string | undefined): Promise<boolean> {
  if (!expected || !given) return false;
  const [a, b] = await Promise.all([sha256(given), sha256(expected)]);
  let diff = a.length ^ b.length;
  for (let i = 0; i < a.length; i += 1) diff |= (a[i] ?? 0) ^ (b[i] ?? 0);
  return diff === 0;
}
