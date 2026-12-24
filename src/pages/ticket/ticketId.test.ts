// Soi UX CSKH dòng 45: đường dẫn ticket sai (không phải uuid) thì báo không tìm thấy, không bảo kiểm tra mạng.
import { describe, expect, it } from 'vitest';
import { HmtError } from '../../lib/db';
import { queryErrorSpec } from '../../ui/queryError';
import { isTicketId } from './useTicketData';

describe('isTicketId', () => {
  it('uuid là mã ticket hợp lệ', () => {
    expect(isTicketId('709e766a-d00a-4cc8-afe1-652f17a72103')).toBe(true);
  });
  it('mã nghiệp vụ hay chữ khác thì không', () => {
    expect(isTicketId('DN-CS9-2612-0001')).toBe(false);
    expect(isTicketId('tao')).toBe(false);
  });
  it('lỗi không tìm thấy thì màn lỗi không có Thử lại', () => {
    const spec = queryErrorSpec(new HmtError('HMT_KHONG_TIM_THAY', 'x'), 'ticket này');
    expect(spec).toMatchObject({
      kind: 'not-found',
      title: 'Không tìm thấy ticket này',
      canRetry: false,
    });
  });
});
