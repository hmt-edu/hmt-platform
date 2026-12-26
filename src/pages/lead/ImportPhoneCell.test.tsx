// Tester 23:01 25/12: hộp Xem trước nhập Lead, cột SĐT gãy 2 dòng khi cột Kết quả dài.
import { render } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { ImportPhoneCell } from './ImportPhoneCell';

describe('Nhập lead, Xem trước: ô SĐT', () => {
  it('SĐT định dạng có dấu cách vẫn giữ một dòng (whitespace-nowrap)', () => {
    const { container } = render(
      <table>
        <tbody>
          <tr>
            <ImportPhoneCell phone="0900011701" />
          </tr>
        </tbody>
      </table>,
    );
    const td = container.querySelector('td');
    expect(td?.textContent).toBe('0900 011 701');
    expect(td?.className).toContain('whitespace-nowrap');
  });
  it('không có SĐT thì ô trống', () => {
    const { container } = render(
      <table>
        <tbody>
          <tr>
            <ImportPhoneCell phone={undefined} />
          </tr>
        </tbody>
      </table>,
    );
    expect(container.querySelector('td')?.textContent).toBe('');
  });
});
