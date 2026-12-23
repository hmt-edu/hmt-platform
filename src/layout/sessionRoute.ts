// Nhận ra địa chỉ màn trong luồng một buổi dạy của cổng Giáo viên.
/** Đường dẫn của một màn trong luồng buổi dạy: nhận ra từ địa chỉ, null nếu không phải màn buổi. */
export function sessionRouteOf(
  pathname: string,
): { sessionId: string; step: string | null } | null {
  const m = /^\/gv\/buoi\/([^/]+)(?:\/([^/]+))?$/.exec(pathname);
  if (!m?.[1]) return null;
  return { sessionId: m[1], step: m[2] ?? null };
}
