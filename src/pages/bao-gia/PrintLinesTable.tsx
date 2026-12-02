// Bảng dòng của bản in Đơn hàng và Báo giá (khuôn K13, A4 dọc): MỘT component cho cả hai để hai bản in luôn cùng cột, cùng độ rộng.
// Anh 09:51 02/12: cột «Ưu đãi» ghi tên từng chính sách và mức của nó, cột «Giảm» ghi số tiền giảm; tên gói dài xuống dòng;
// cột số canh phải có đủ chỗ. Giao diện KHÔNG tính tiền (R-TIEN-13): mọi số do máy chủ trả.
import { formatNumber } from '../../lib/format';
import { discountLines, giftValueText, quantityText } from './quoteRecord';
import { hoursText } from './quotePrint';
import type { QuotationLine } from './quoteTypes';

/** Phần dòng cả báo giá lẫn đơn hàng đều có (hai kiểu khác nhau ở cột nối với bản ghi cha). */
export type PrintLine = Pick<
  QuotationLine,
  | 'id'
  | 'line_no'
  | 'line_kind'
  | 'is_gift_line'
  | 'list_unit_price'
  | 'student_name'
  | 'package_name'
  | 'delivery_mode_code'
  | 'unit_code'
  | 'quantity'
  | 'gifted_quantity'
  | 'unit_price'
  | 'discount_percent'
  | 'discount_amount'
  | 'line_total'
  | 'gift_policy_name'
> & {
  discounts?: { policy_name: string; kind: 'PERCENT' | 'GIFT_HOURS'; applied_value: number }[];
};

/** Độ rộng cột (tổng 100%): cột chữ có chỗ để xuống dòng, cột số đủ rộng để canh phải thẳng hàng. */
const PRINT_COLUMNS = {
  no: 3,
  student: 13,
  package: 19,
  mode: 8,
  bought: 7,
  gifted: 7,
  price: 10,
  discount: 13,
  reduce: 9,
  total: 11,
} as const;

const width = (key: keyof typeof PRINT_COLUMNS) => ({ width: `${PRINT_COLUMNS[key]}%` });

export function PrintLinesTable({
  lines,
  modeName,
}: {
  lines: PrintLine[];
  modeName: (code: string) => string;
}) {
  return (
    <table className="k13-tb">
      <thead>
        <tr>
          <th style={width('no')}>#</th>
          <th style={width('student')}>Học sinh</th>
          <th style={width('package')}>Gói</th>
          <th style={width('mode')}>Hình thức</th>
          <th className="r" style={width('bought')}>
            Giờ mua
          </th>
          <th className="r" style={width('gifted')}>
            Giờ tặng
          </th>
          <th className="r" style={width('price')}>
            Đơn giá
          </th>
          <th style={width('discount')}>Ưu đãi</th>
          <th className="r" style={width('reduce')}>
            Giảm
          </th>
          <th className="r" style={width('total')}>
            Thành tiền
          </th>
        </tr>
      </thead>
      <tbody>
        {lines.map((l) => {
          const gift = l.line_kind === 'GIFT';
          const discounts = discountLines(l);
          return (
            <tr key={l.id} className={gift ? 'k13-gift' : undefined}>
              <td>{l.line_no}</td>
              <td className="k13-wrap">{l.student_name ?? ''}</td>
              <td className="k13-wrap">
                {gift && <span className="k13-gt">Quà tặng</span>}
                {l.package_name}
              </td>
              <td>{gift ? '—' : modeName(l.delivery_mode_code)}</td>
              <td className="r">{gift ? quantityText(l) : hoursText(l.quantity)}</td>
              <td className="r">{gift ? '—' : hoursText(l.gifted_quantity)}</td>
              <td className="r">
                {formatNumber(l.unit_price)}
                {giftValueText(l) !== '' && <span className="k13-sm">{giftValueText(l)}</span>}
              </td>
              <td className="k13-wrap">
                {discounts.length === 0
                  ? '—'
                  : discounts.map((d) => (
                      <span key={d} className="k13-pol">
                        {d}
                      </span>
                    ))}
              </td>
              <td className="r">
                {l.discount_amount > 0 ? `− ${formatNumber(l.discount_amount)}` : '—'}
              </td>
              <td className="r">
                <b>{formatNumber(l.line_total)}</b>
              </td>
            </tr>
          );
        })}
      </tbody>
    </table>
  );
}
