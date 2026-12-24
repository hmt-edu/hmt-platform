// Soát 390 đợt 2 (Chat 22:12 24/12): hồ sơ Học sinh có thẻ Lớp và Phụ huynh vẽ mũ tốt nghiệp, ba thẻ Phiếu test, Ticket mở, Khiếu nại
// chung một biểu đồ cột: nhìn hình không phân biệt được. Mỗi thẻ một biểu tượng đúng nghĩa, Phụ huynh dùng hình người như Báo giá, Đơn hàng.
import { describe, expect, it } from 'vitest';
import source from './StudentRecordPage.tsx?raw';

function iconOf(label: string): string | undefined {
  const at = source.indexOf(`label: '${label}'`);
  return at < 0 ? undefined : /icon: '(\w+)'/.exec(source.slice(at))?.[1];
}

describe('Biểu tượng thẻ đếm ở hồ sơ Học sinh', () => {
  it('mỗi thẻ một biểu tượng đúng nghĩa, không lặp', () => {
    const icons = {
      'Ghi danh': iconOf('Ghi danh'),
      Lớp: iconOf('Lớp'),
      'Cơ hội': iconOf('Cơ hội'),
      'Phiếu test': iconOf('Phiếu test'),
      'Ticket mở': iconOf('Ticket mở'),
      'Khiếu nại': iconOf('Khiếu nại'),
      'Phụ huynh': iconOf('Phụ huynh'),
    };
    expect(icons).toEqual({
      'Ghi danh': 'training',
      Lớp: 'classes',
      'Cơ hội': 'recruit',
      'Phiếu test': 'examFlag',
      'Ticket mở': 'headset',
      'Khiếu nại': 'warning',
      'Phụ huynh': 'user',
    });
  });
});
