// Bảng tính Chuyển phí (app.preview_fee_transfer), dùng ở hộp thoại tạo phiếu và màn phiếu để người duyệt thấy số tiền, giờ. Số do DB tính, giao diện không tính tiền.
import { formatMoney } from '../../lib/format';
import type { FeeTransferPreview } from './businessTaskForm';

export function FeeTransferTable({ preview }: { preview: FeeTransferPreview }) {
  return (
    <table className="w-full text-caption" aria-label="Bảng tính chuyển phí">
      <tbody>
        <tr>
          <td>Giờ mua</td>
          <td className="text-right">{preview.hours_bought} giờ</td>
        </tr>
        <tr>
          <td>Giờ đã học</td>
          <td className="text-right">{preview.hours_used} giờ</td>
        </tr>
        <tr>
          <td>Giá sau ưu đãi</td>
          <td className="text-right">{formatMoney(preview.unit_price_net)}</td>
        </tr>
        <tr>
          <td>Đã đóng</td>
          <td className="text-right">{formatMoney(preview.paid_amount)}</td>
        </tr>
        <tr>
          <td>Giá trị chuyển</td>
          <td className="text-right">{formatMoney(preview.transfer_value)}</td>
        </tr>
        <tr>
          <td>Giờ tặng bị huỷ</td>
          <td className="text-right">{preview.hours_gift_cancelled} giờ</td>
        </tr>
        {preview.order_total !== null && (
          <>
            <tr>
              <td>Giá trị đơn nhận</td>
              <td className="text-right">{formatMoney(preview.order_total)}</td>
            </tr>
            <tr>
              <td>Phụ huynh đóng thêm</td>
              <td className="text-right">{formatMoney(preview.extra_to_pay)}</td>
            </tr>
          </>
        )}
      </tbody>
    </table>
  );
}
