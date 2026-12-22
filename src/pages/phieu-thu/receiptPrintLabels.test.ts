import { describe, expect, it } from 'vitest';
import { receiptPrintLabels } from './receiptRecord';

describe('Bản in phiếu thu (Soi UX BH-L1)', () => {
  it('phiếu Đã duyệt mới là Biên nhận', () => {
    expect(receiptPrintLabels('DA_DUYET')).toEqual({
      button: 'In biên nhận',
      title: 'BIÊN NHẬN',
      subtitle: 'Xác nhận đã nhận tiền học phí',
    });
  });

  it('chặn: phiếu Nháp, Chờ duyệt, Đã huỷ không in thành Biên nhận', () => {
    for (const s of ['NHAP', 'DA_GUI', 'CHO_KE_TOAN', 'HUY'] as const) {
      expect(receiptPrintLabels(s).title).toBe('PHIẾU ĐỀ NGHỊ THU');
      expect(receiptPrintLabels(s).button).toBe('In phiếu đề nghị thu');
    }
  });
});
