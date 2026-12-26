import { formatPhone } from './leadFormat';

/**
 * Ô SĐT ở bảng Xem trước của hộp Nhập lead. Tester 23:01 25/12: SĐT định dạng có dấu cách («0900 011 701»), cột Kết quả
 * dài thì ô gãy 2 dòng (đo trang thử 1280, 1440: rộng 80px, 2 dòng); giữ một dòng.
 */
export function ImportPhoneCell({ phone }: { phone: string | number | undefined }) {
  return (
    <td className="px-3 py-1.5 whitespace-nowrap tabular">
      {phone ? formatPhone(String(phone)) : ''}
    </td>
  );
}
