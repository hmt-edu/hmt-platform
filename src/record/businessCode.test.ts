// Soát khổ 1280 (Chat 11:52 25/12): mã nghiệp vụ ở khối Thông tin gãy giữa chừng («BG-CS9-2612-⏎0008»).
import { describe, expect, it } from 'vitest';
import { isBusinessCode } from './businessCode';

describe('nhận ra mã nghiệp vụ để hiện một dòng', () => {
  it.each([
    'BG-CS9-2612-0008',
    'DH-CS9-2612-0011',
    'PH000020',
    'CS9-2627-TOAN-K09-CB-A-001',
    'CO000020',
  ])('%s là mã', (v) => expect(isBusinessCode(v)).toBe(true));
  it.each([
    'Chị Bùi Thanh Tùng (giả)',
    'CS9 Thử nghiệm',
    'Toán',
    'TOAN',
    'Đã gửi',
    '0996 000 820',
    '',
    null,
    42,
  ])('%s không phải mã', (v) => expect(isBusinessCode(v)).toBe(false));
});
