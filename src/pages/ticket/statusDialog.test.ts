import { describe, expect, it } from 'vitest';
import { reopenIntro, statusBanner, statusDialogSpec } from './statusDialog';

const base = { from: 'DANG_XU_LY', to: 'DA_XU_LY', ticketType: 'DN' as const, businessType: null };

describe('hộp thoại đổi trạng thái (CSN-04)', () => {
  it('huỷ bắt buộc lý do', () => {
    const s = statusDialogSpec({ ...base, to: 'DA_HUY' });
    expect(s.noteRequired).toBe(true);
    expect(s.noteLabel).toBe('Lý do huỷ');
  });
  it('mở lại ticket đã đóng bắt buộc lý do mở lại', () => {
    const s = statusDialogSpec({ ...base, from: 'DA_DONG', to: 'DANG_XU_LY' });
    expect(s.title).toBe('Mở lại ticket');
    expect(s.noteRequired).toBe(true);
  });
  it('đóng ticket có nghiệp vụ đi kèm là đóng làm tay, bắt buộc ghi chú', () => {
    const s = statusDialogSpec({
      ...base,
      from: 'DA_XU_LY',
      to: 'DA_DONG',
      businessType: 'BAO_LUU',
    });
    expect(s.title).toBe('Đóng ticket làm tay');
    expect(s.noteRequired).toBe(true);
  });
  it('đóng làm tay khi nghiệp vụ tắt ở cơ sở: câu nói đúng nguyên nhân (soi UX CSKH dòng 9)', () => {
    const s = statusDialogSpec({
      ...base,
      from: 'DANG_XU_LY',
      to: 'DA_DONG',
      businessType: 'BAO_LUU',
      featureOff: 'Tính năng Bảo lưu chưa bật ở cơ sở này.',
    });
    expect(s.intro).toMatch(/^Tính năng Bảo lưu chưa bật ở cơ sở này\. Ticket sẽ đóng/);
    expect(s.intro).not.toContain('chưa làm trong hệ thống');
  });
  it('đóng khiếu nại không bắt buộc ghi chú (bắt buộc mức hài lòng ở chỗ khác)', () => {
    const s = statusDialogSpec({ ...base, from: 'DA_XU_LY', to: 'DA_DONG', ticketType: 'KN' });
    expect(s.title).toBe('Đóng khiếu nại');
    expect(s.noteRequired).toBe(false);
  });
  it('chuyển thường không bắt buộc ghi chú', () => {
    const s = statusDialogSpec(base);
    expect(s.noteRequired).toBe(false);
    expect(s.confirmLabel).toBe('Chuyển');
  });
  it('khách huỷ (CS-12): bắt buộc lý do, tiêu đề riêng; không bật thì vẫn là huỷ thường', () => {
    const s = statusDialogSpec({ ...base, to: 'DA_HUY', customerCancel: true });
    expect(s.title).toBe('Khách huỷ ticket');
    expect(s.noteRequired).toBe(true);
    expect(s.confirmLabel).toBe('Xác nhận khách huỷ');
    expect(s.hint).toBe('Bắt buộc. Ghi vào nhật ký ticket.');
    expect(statusDialogSpec({ ...base, to: 'DA_HUY' }).title).toBe('Huỷ ticket');
  });
  it('huỷ, làm tay: câu đầu theo canvas, gợi ý ô ghi nhật ký', () => {
    const huy = statusDialogSpec({ ...base, to: 'DA_HUY' });
    expect(huy.intro).toBe(
      'Ticket không xoá được, chỉ chuyển sang Huỷ. Không mở lại được sau khi Huỷ.',
    );
    expect(huy.hint).toBe('Bắt buộc. Ghi vào nhật ký ticket.');
    const tay = statusDialogSpec({ ...base, to: 'DA_DONG', businessType: 'BAO_LUU' });
    // Kiểm staging 23/12 (CSKH dòng 9): nghiệp vụ đang bật thì không nói «chưa làm trong hệ thống», chỉ đường Tạo phiếu.
    expect(tay.intro).toMatch(/^Ticket này chưa có phiếu nghiệp vụ\..*«Tạo phiếu»/);
    expect(tay.intro).not.toMatch(/chưa làm trong hệ thống/);
    expect(tay.hint).toBe('Bắt buộc. Ghi vào nhật ký ticket.');
  });
  it('mở lại: câu có ngày đóng, hạn mở lại và số ngày từ tham số', () => {
    const s = statusDialogSpec({
      ...base,
      from: 'DA_DONG',
      to: 'DANG_XU_LY',
      closedAt: '2026-11-02T03:00:00Z',
      reopenDays: 7,
    });
    expect(s.intro).toBe(
      'Ticket đóng 02/11, còn mở lại được đến hết 09/11 (7 ngày). Ticket quay về Đang xử lý.',
    );
    expect(reopenIntro(null, 7)).toBe('Ticket quay về Đang xử lý.');
  });
});

describe('dải câu trạng thái hồ sơ ticket (CSN03_cho_dong, CSN03_da_dong)', () => {
  it('chờ đóng: số ngày từ tham số, nhắc ticket không tự đóng', () => {
    expect(
      statusBanner({ status_code: 'DA_XU_LY', sla_state: 'CHO_DONG', closed_at: null }, 3, 7),
    ).toBe(
      'Đã xử lý hơn 3 ngày, đang chờ đóng. Ticket không tự đóng, người xử lý kiểm lại rồi bấm Đóng ticket.',
    );
  });
  it('đã đóng: ngày đóng và hạn mở lại', () => {
    expect(
      statusBanner(
        { status_code: 'DA_DONG', sla_state: 'KHONG', closed_at: '2026-11-02T03:00:00Z' },
        3,
        7,
      ),
    ).toBe('Ticket đã đóng 02/11. Mở lại được trong 7 ngày, đến hết 09/11. Không xoá, chỉ Huỷ.');
  });
  it('bước khác: không hiện', () => {
    expect(
      statusBanner({ status_code: 'DANG_XU_LY', sla_state: 'KHONG', closed_at: null }, 3, 7),
    ).toBeNull();
  });
});

describe('Huỷ ticket nêu số và mã phiếu huỷ theo (mig 953, Soi UX CSKH 38)', () => {
  const base = {
    from: 'DANG_XU_LY',
    to: 'DA_HUY',
    ticketType: 'DN' as const,
    businessType: 'HOAN_PHI',
  };
  it('còn phiếu chưa thực hiện thì câu giới thiệu nêu số phiếu', () => {
    expect(statusDialogSpec({ ...base, openTasks: ['PNV-T-0001', 'PNV-T-0002'] }).intro).toContain(
      '2 phiếu nghiệp vụ chưa thực hiện của ticket sẽ huỷ theo: PNV-T-0001, PNV-T-0002.',
    );
    expect(
      statusDialogSpec({ ...base, customerCancel: true, openTasks: ['PNV-T-0003'] }).intro,
    ).toContain('1 phiếu nghiệp vụ chưa thực hiện của ticket sẽ huỷ theo: PNV-T-0003.');
  });
  it('không còn phiếu mở thì không thêm câu', () => {
    expect(statusDialogSpec({ ...base, openTasks: [] }).intro).not.toContain('phiếu nghiệp vụ');
  });
});
