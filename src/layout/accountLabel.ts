// Nhãn đọc của nút tài khoản (AccountMenu). Luật axe `label-content-name-mismatch` (@axe-core/playwright 4.14): tên đọc của nút phải CHỨA chữ đang hiện trên nút.
// Trên màn rộng nút hiện «tên» và dòng «vai trò · cơ sở»; nên nhãn gồm cả hai (chữ hiển thị đứng ĐẦU nhãn, liền nhau, ngăn bằng dấu cách như hai khối chữ; «Tài khoản» đặt SAU để nhãn bắt đầu bằng đúng chữ nhìn thấy). Dạng gọn (chỉ ảnh đại diện) hoặc màn hẹp (chữ bị ẩn): chỉ có tên.
export function accountLabel(name: string, roleLines: string[], compact: boolean): string {
  const shown = compact ? [name] : [name, ...roleLines];
  return `${shown.filter((part) => part.trim() !== '').join(' ')} Tài khoản`;
}

/**
 * Dòng vai ở góc tài khoản cổng Giáo viên: tên vai thật của người dùng (Giáo viên, Trợ giảng…), lấy từ bảng vai trò.
 * Chat 15:12 23/12: trước đây viết cứng «Giáo viên» nên trợ giảng cũng thấy «Giáo viên». Chưa tải được vai thì không ghi dòng.
 */
export function teacherRoleLines(roleNames: string[]): string[] {
  const names = roleNames.filter((n) => n.trim() !== '');
  return names.length > 0 ? [names.join(', ')] : [];
}
