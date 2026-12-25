/**
 * Giá trị là mã nghiệp vụ (BG-CS9-2612-0008, DH-CS9-2612-0011, PH000020, CS9-2627-TOAN-K09-CB-A-001): hiện một dòng,
 * không gãy ở dấu gạch (Chat 11:52 25/12, soát khổ 1280: «BG-CS9-2612-⏎0008» ở khối Thông tin hồ sơ Báo giá).
 * Mã theo chuẩn mã (docs/spec/02): chữ hoa, số, nối bằng gạch; có ít nhất một chữ số. Tên người, câu chữ thường không khớp.
 */
const CODE = /^[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*$/;

export function isBusinessCode(value: unknown): value is string {
  return typeof value === 'string' && CODE.test(value) && /\d/.test(value);
}
