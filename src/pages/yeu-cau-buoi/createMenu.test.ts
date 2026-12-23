// Soi UX 2 (SOI2_YC01_menu_mo, SOI2_YC01_tu_buoi_hoc): «Tạo yêu cầu» mở menu ba loại theo thứ tự khung.
import { describe, expect, it, vi } from 'vitest';
import { requestCreateItems } from './createMenu';

describe('menu Tạo yêu cầu', () => {
  it('ba mục Học bù, Củng cố, Bổ trợ theo thứ tự khung', () => {
    expect(requestCreateItems(() => undefined).map((i) => i.label)).toEqual([
      'Học bù',
      'Củng cố',
      'Bổ trợ',
    ]);
  });
  it('không có lớp: mở biểu mẫu chưa có lớp (biểu mẫu cho chọn lớp)', () => {
    const open = vi.fn<(to: string) => void>();
    for (const i of requestCreateItems(open)) if (i.kind === 'action') i.onSelect();
    expect(open.mock.calls.map((c) => c[0])).toEqual([
      '/crm/yeu-cau-buoi/tao-hoc-bu',
      '/crm/yeu-cau-buoi/tao-cung-co',
      '/crm/yeu-cau-buoi/tao-bo-tro',
    ]);
  });
  it('đang ở Buổi học của một lớp: mở thẳng biểu mẫu của lớp đó', () => {
    const open = vi.fn<(to: string) => void>();
    const first = requestCreateItems(open, 'lop-1')[0];
    if (first?.kind === 'action') first.onSelect();
    expect(open).toHaveBeenCalledWith('/crm/yeu-cau-buoi/tao-hoc-bu?lop=lop-1');
  });
});
