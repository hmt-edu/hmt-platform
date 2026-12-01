// Dòng tặng (anh chốt H 26/11, mig 676/677; anh 22:42 01/12: quà tặng kể cả tặng giờ là một DÒNG ĐƠN riêng, ưu đãi mặc định 100%).
// Dòng tặng = dòng sản phẩm thường gắn chính sách «Tặng». Máy chủ quyết định dòng có là dòng tặng không, chụp lúc tính giá; ở đây chỉ dựng
// dòng gửi đi. Logic thuần, không tính tiền.
import { blankRow, modesOfPrices, type EditRow } from './quoteEdit';
import type { DiscountPolicy, SellablePackage } from './useQuoteData';

/** Mức của chính sách «Tặng»: máy chủ chỉ cho chính sách Tặng là phần trăm, áp đúng mức này, không phải ưu đãi linh hoạt (mig 676). */
const GIFT_PERCENT = 100; // allow-number: tặng là giảm 100 phần trăm, ràng buộc bảng discount_policy_gift_check

/**
 * Chính sách «Tặng» dùng được cho một loại sản phẩm. Danh sách chính sách của máy chủ chưa trả cờ is_gift, nên nhận theo đúng ràng buộc
 * của chính sách Tặng (phần trăm, áp đúng mức 100, không linh hoạt) và loại sản phẩm áp dụng (rỗng là mọi loại).
 */
export function giftPercentPolicyFor(
  policies: DiscountPolicy[],
  packageType: string,
): DiscountPolicy | undefined {
  return policies.find(
    (p) =>
      p.kind === 'PERCENT' &&
      p.fixed_value &&
      p.max_value === GIFT_PERCENT &&
      p.is_flexible !== true &&
      (p.package_type_codes.length === 0 || p.package_type_codes.includes(packageType)),
  );
}

/** Dòng tặng mới: sản phẩm đã chọn, chính sách Tặng gắn sẵn; em mặc định như dòng gói (R-TIEN-35); số lượng nhân viên điền. */
export function giftProductRow(
  pkg: SellablePackage,
  policy: Pick<DiscountPolicy, 'id' | 'name'>,
  studentId: string,
): EditRow {
  const modes = modesOfPrices(pkg.prices);
  return {
    ...blankRow(),
    studentId,
    packageId: pkg.id,
    packageCode: pkg.code,
    packageName: pkg.name,
    packageType: pkg.package_type_code,
    unitCode: pkg.unit_code,
    modes,
    mode: modes[0] ?? '',
    discounts: [{ policyId: policy.id, name: policy.name, value: '' }],
  };
}
