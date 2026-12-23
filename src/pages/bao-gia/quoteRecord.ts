// Hàm thuần của bản ghi Báo giá (BH-02): các bước hiện trên thanh tình trạng, nhãn đơn vị, chữ chiết khấu. Có kiểm thử.
import { formatNumber } from '../../lib/format';
import type { QuotationLine, QuotationLineDiscount, QuotationRecord } from './quoteTypes';

/** Các bước hiện trên thanh tình trạng: luồng thường Nháp, Đã gửi, Đã chuyển đơn; Từ chối và Huỷ thay bước cuối. */
export function statusSteps(record: Pick<QuotationRecord, 'status_code'>): string[] {
  if (record.status_code === 'TU_CHOI') return ['NHAP', 'DA_GUI', 'TU_CHOI'];
  if (record.status_code === 'HUY') return ['NHAP', 'HUY'];
  return ['NHAP', 'DA_GUI', 'DA_CHUYEN_DON'];
}

/** Đơn vị của số lượng theo loại gói (Đ101): giờ, tháng, bộ. */
export const UNIT_LABEL: Record<QuotationLine['unit_code'], string> = {
  GIO: 'giờ',
  THANG: 'tháng',
  BO: 'bộ',
};

/** Chip ưu đãi %: tên chính sách kèm mức; tên đã ghi sẵn đúng mức («Ưu đãi lộ trình 5%») thì không lặp «5% 5%». */
export function percentChipText(name: string, value: number): string {
  const pct = `${String(value).replace('.', ',')}%`;
  // Có biên chữ số: «Giảm tối đa 15%» KHÔNG chứa mức 5%, «Giảm 12,5%» không chứa 2,5%.
  const has = new RegExp(`(?<![\\d,.])${pct}`).test(name);
  return has ? name : `${name} ${pct}`;
}

/** Chữ chiết khấu của một dòng: "10%" kèm tên chính sách; giờ tặng ghi riêng; không có chiết khấu thì rỗng. */
export function discountText(
  line: Pick<
    QuotationLine,
    'line_kind' | 'gift_policy_name' | 'discount_percent' | 'gifted_quantity'
  >,
): string {
  if (line.line_kind === 'GIFT') return line.gift_policy_name ?? 'Quà tặng';
  const parts: string[] = [];
  if (line.discount_percent > 0) parts.push(`${String(line.discount_percent).replace('.', ',')}%`);
  if (line.gifted_quantity > 0)
    parts.push(`tặng ${String(line.gifted_quantity).replace('.', ',')} giờ`);
  return parts.join(' + ');
}

/**
 * Cột «Ưu đãi» của bản in (anh 09:51 02/12): mỗi chính sách một dòng, «Tên chính sách 5%» hoặc «Tên chính sách · tặng 2 giờ».
 * Dòng quà ghi tên chính sách quà. Chưa có chi tiết từng chính sách (đơn cũ) thì dùng chữ gộp của `discountText`.
 */
export function discountLines(
  line: Pick<
    QuotationLine,
    'line_kind' | 'gift_policy_name' | 'discount_percent' | 'gifted_quantity'
  > & { discounts?: Pick<QuotationLineDiscount, 'policy_name' | 'kind' | 'applied_value'>[] },
): string[] {
  if (line.line_kind === 'GIFT') return [line.gift_policy_name ?? 'Quà tặng'];
  const number = (value: number) => String(value).replace('.', ',');
  const named = (line.discounts ?? []).map((d) =>
    d.kind === 'PERCENT'
      ? percentChipText(d.policy_name, d.applied_value)
      : `${d.policy_name} · tặng ${number(d.applied_value)} giờ`,
  );
  if (named.length > 0) return named;
  const fallback = discountText(line);
  return fallback === '' ? [] : [fallback];
}

/** Số lượng viết gọn, không kèm đơn vị: bỏ phần thập phân .00. */
export function quantityNumber(line: Pick<QuotationLine, 'quantity'>): string {
  return String(line.quantity).replace(/\.0+$/, '').replace('.', ',');
}

/** Số lượng viết gọn kèm đơn vị ("10 giờ"). */
export function quantityText(line: Pick<QuotationLine, 'quantity' | 'unit_code'>): string {
  return `${quantityNumber(line)} ${UNIT_LABEL[line.unit_code]}`;
}

/**
 * «Giá trị quà» của dòng quà hoặc dòng tặng 100%: giá niêm yết MỘT đơn vị do máy chủ chụp (không nhân số lượng ở trình duyệt).
 * Dòng thường, hoặc dòng quà cũ chưa chụp giá, thì rỗng.
 */
export function giftValueText(line: {
  line_kind: 'ENROL' | 'GIFT';
  is_gift_line?: boolean;
  list_unit_price?: number | null;
  quantity: number;
}): string {
  const gift = line.line_kind === 'GIFT' || line.is_gift_line === true;
  if (!gift || !line.list_unit_price) return '';
  const per = line.quantity === 1 ? '' : ' mỗi đơn vị';
  return `Giá trị quà: ${formatNumber(line.list_unit_price)} đ${per}`;
}

/**
 * Cột trống của bảng Gói học ở bản ghi báo giá (Soi UX 23/12: 12 cột ở 1422px phải kéo ngang, Thành tiền khuất): báo giá không
 * có giờ tặng thì bỏ cột Giờ tặng; không có ưu đãi nào thì bỏ ba cột Loại ưu đãi, %, Giảm. Cột có số liệu vẫn giữ đủ.
 */
export function emptyLineColumns(
  lines: Pick<
    QuotationLine,
    | 'line_kind'
    | 'gifted_quantity'
    | 'discounts'
    | 'discount_amount'
    | 'discount_percent'
    | 'gift_percent'
  >[],
): Set<string> {
  const empty = new Set<string>();
  const hasGift = lines.some((l) => l.line_kind === 'GIFT' || l.gifted_quantity > 0);
  const hasDiscount = lines.some(
    (l) =>
      l.line_kind === 'GIFT' ||
      l.discounts.length > 0 ||
      l.discount_amount !== 0 ||
      l.discount_percent !== 0 ||
      l.gift_percent !== 0,
  );
  if (!hasGift) empty.add('gift-hours');
  if (!hasDiscount) ['discount-type', 'percent', 'reduction'].forEach((k) => empty.add(k));
  return empty;
}
