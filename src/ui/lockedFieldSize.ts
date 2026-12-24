// Ô chỉ đọc giãn theo chữ (Soi UX Tuyển sinh dòng 68): thuộc tính `size` của input tính theo số ký tự, chạy cả Safari
// (không cần field-sizing). Cộng thêm chỗ cho biểu tượng khoá đặt đè bên phải ô.
const ICON_ROOM = 3; // allow-number: số ký tự chừa cho biểu tượng khoá 16px và lề phải

/** Số ký tự cho thuộc tính `size` của ô chỉ đọc: đủ chữ cộng chỗ cho biểu tượng. */
export function lockedFieldSize(text: string): number {
  return Math.max(1, [...text].length + ICON_ROOM);
}
