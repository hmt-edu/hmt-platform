// Dòng tặng (anh chốt H 26/11, mig 676/677; anh 22:42 01/12: quà tặng kể cả tặng giờ là một DÒNG ĐƠN riêng, ưu đãi mặc định 100%).
// Dòng tặng = dòng sản phẩm thường gắn chính sách «Tặng». Máy chủ quyết định dòng có là dòng tặng không, chụp lúc tính giá; ở đây chỉ dựng
// dòng gửi đi. Logic thuần, không tính tiền.
import { blankRow, modesOfPrices, type EditRow } from './quoteEdit';
import type { DiscountPolicy, SellablePackage } from './useQuoteData';

/** Mã chính sách hệ thống «Quà tặng theo mức» (mig 785): quà 5–95%, tính vào trần ưu đãi như ưu đãi thường (anh 09:08 02/12). */
export const GIFT_LEVEL_CODE = 'QUA_TANG_MUC';
const LEVEL_MIN = 5; // allow-number: mức quà nhỏ nhất (anh chốt 02/12); máy chủ kiểm lại ở dòng ưu đãi
const LEVEL_STEP = 5; // allow-number: bước nhảy mức quà (anh chốt 02/12)
/** Các mức chọn nhanh: 5, 10, … 100. 100 là dòng tặng (chính sách «Tặng»), 5–95 là «Quà tặng theo mức». */
export const GIFT_PERCENT_OPTIONS: number[] = Array.from(
  { length: 20 }, // allow-number: 20 mức từ 5 đến 100, bước 5
  (_, i) => LEVEL_MIN + i * LEVEL_STEP,
);

/** Mức của chính sách «Tặng»: máy chủ chỉ cho chính sách Tặng là phần trăm, áp đúng mức này, không phải ưu đãi linh hoạt (mig 676). */
export const GIFT_PERCENT = 100; // allow-number: tặng là giảm 100 phần trăm, ràng buộc bảng discount_policy_gift_check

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

/** Chính sách theo mức quà: 100 là chính sách «Tặng»; 5–95 là «Quà tặng theo mức». Không có chính sách đang dùng được thì undefined. */
export function giftPolicyForPercent(
  policies: DiscountPolicy[],
  packageType: string,
  percent: number,
): DiscountPolicy | undefined {
  if (percent === GIFT_PERCENT) return giftPercentPolicyFor(policies, packageType);
  return policies.find(
    (p) =>
      p.code === GIFT_LEVEL_CODE &&
      (p.package_type_codes.length === 0 || p.package_type_codes.includes(packageType)),
  );
}

/**
 * Dòng quà mới: sản phẩm đã chọn, chính sách gắn sẵn; em mặc định như dòng gói (R-TIEN-35); số lượng nhân viên điền.
 * Mức 100: chính sách «Tặng» áp đúng mức. Mức 5–95: «Quà tặng theo mức», mức ghi vào chip (nhân viên sửa lại được).
 */
export function giftProductRow(
  pkg: SellablePackage,
  policy: Pick<DiscountPolicy, 'id' | 'name'>,
  studentId: string,
  percent: number = GIFT_PERCENT,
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
    discounts: [
      {
        policyId: policy.id,
        name: policy.name,
        value: percent === GIFT_PERCENT ? '' : String(percent),
      },
    ],
  };
}
