// Hộp «Thêm quà tặng» của lưới Báo giá, Đơn hàng (anh 22:42 01/12, Chat duyệt C4 lúc 23:05). Hai nhóm:
// - «Giờ học, sản phẩm»: chọn sản phẩm như hộp Gói; thêm một DÒNG TẶNG (dòng sản phẩm thường gắn chính sách «Tặng» 100%, mig 676/677):
//   có Hình thức, Đơn vị, giá niêm yết làm «Giá trị quà»; không tính vào trần ưu đãi, không vào tổng tiền; giờ cấp khi đơn thu đủ (R-TIEN-21).
// - «Tài liệu, dịch vụ»: chính sách quà tặng (R-TIEN-30) như trước; danh sách do list_applicable_gift_policies trả.
import { useState } from 'react';
import { Alert } from '../../ui/Feedback';
import { Button } from '../../ui/Button';
import { Dialog, Select, Tabs } from '../../ui/Overlays';
import { useLeadCatalogs } from '../lead/useCatalogs';
import { ProductPicker } from './ProductSearch';
import { GIFT_PERCENT, GIFT_PERCENT_OPTIONS, giftPolicyForPercent } from './giftLineLogic';
import { percentText } from './quotePreview';
import { UNIT_LABEL } from './quoteRecord';
import type { DiscountPolicy, GiftPolicy, SellablePackage } from './useQuoteData';

type Tab = 'product' | 'gift';

export function QuoteGiftDialog({
  open,
  onOpenChange,
  opportunityId,
  policies,
  discountPolicies,
  cap,
  onPick,
  onPickProduct,
}: {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  opportunityId: string;
  /** Chính sách quà tặng (tài liệu, dịch vụ). */
  policies: GiftPolicy[];
  /** Chính sách ưu đãi áp dụng được: tìm chính sách «Tặng» cho dòng tặng. */
  discountPolicies: DiscountPolicy[];
  /** Trần chiết khấu (R-TIEN-29) để ghi trong câu hướng dẫn. */
  cap: number | null;
  onPick: (policy: GiftPolicy) => void;
  onPickProduct: (pkg: SellablePackage, policy: DiscountPolicy, percent: number) => void;
}) {
  const catalogs = useLeadCatalogs();
  const [tab, setTab] = useState<Tab>('product');
  const [missing, setMissing] = useState<string | null>(null);
  // Mức quà: mặc định 100% (dòng tặng); 5–95% là «Quà tặng theo mức», tính vào trần ưu đãi (anh 09:08 02/12).
  const [percent, setPercent] = useState(String(GIFT_PERCENT));
  const capText = cap === null ? '' : ` ${String(cap)}%`;
  return (
    <Dialog
      open={open}
      onOpenChange={(next) => {
        if (!next) setMissing(null);
        onOpenChange(next);
      }}
      title="Thêm quà tặng"
      description={`Mỗi quà là một dòng riêng. Quà không tính vào trần ưu đãi${capText} và không cộng vào tổng tiền.`}
      wide
      footer={<Button onClick={() => onOpenChange(false)}>Đóng</Button>}
    >
      <Tabs
        label="Loại quà"
        value={tab}
        onChange={(v) => {
          setTab(v as Tab);
          setMissing(null);
        }}
        items={[
          {
            value: 'product',
            label: 'Giờ học, sản phẩm',
            content: (
              <div className="flex flex-col gap-2.5">
                <p className="text-caption text-fg-muted">
                  Chọn mức quà rồi chọn sản phẩm để thêm một dòng quà, nhập số lượng trên dòng. 100%
                  là dòng tặng (không tính vào trần ưu đãi). Từ 5% đến 95% là «Quà tặng theo mức»:
                  tính vào trần ưu đãi như ưu đãi thường (vượt trần chỉ cảnh báo). Giờ tặng được cấp
                  khi đơn thu đủ.
                </p>
                <div className="flex w-40 flex-col gap-1">
                  <span aria-hidden="true" className="text-caption text-fg-muted">
                    Mức quà
                  </span>
                  <Select
                    label="Mức quà"
                    value={percent}
                    onChange={setPercent}
                    options={GIFT_PERCENT_OPTIONS.map((v) => ({
                      value: String(v),
                      label: `${String(v)}%`,
                    }))}
                    className="w-full"
                  />
                </div>
                {missing && <Alert tone="warning">{missing}</Alert>}
                {open && tab === 'product' && (
                  <ProductPicker
                    opportunityId={opportunityId}
                    onPick={(pkg) => {
                      const level = Number(percent);
                      const policy = giftPolicyForPercent(
                        discountPolicies,
                        pkg.package_type_code,
                        level,
                      );
                      if (!policy) {
                        setMissing(
                          level === GIFT_PERCENT
                            ? `Chưa có chính sách «Tặng» 100% đang hiệu lực cho «${pkg.name}». Nhờ quản lý thêm ở Cấu hình → Chính sách chiết khấu.`
                            : `Chưa có chính sách «Quà tặng theo mức» đang hiệu lực cho «${pkg.name}». Nhờ quản lý kiểm ở Cấu hình → Chính sách chiết khấu.`,
                        );
                        return;
                      }
                      setMissing(null);
                      onPickProduct(pkg, policy, level);
                    }}
                  />
                )}
              </div>
            ),
          },
          {
            value: 'gift',
            label: 'Tài liệu, dịch vụ',
            content:
              policies.length === 0 ? (
                <p className="text-fg-muted">Chưa có chính sách quà tặng nào áp dụng được.</p>
              ) : (
                <ul className="flex flex-col">
                  {policies.map((p) => (
                    <li key={p.id}>
                      <button
                        type="button"
                        onClick={() => onPick(p)}
                        className="focus-ring flex min-h-target w-full flex-col gap-0.5 rounded-control px-3 py-2 text-left hover:bg-hover"
                      >
                        <span className="flex flex-wrap items-center gap-2">
                          <b className="font-semibold">{p.name}</b>
                          <span className="rounded-tag bg-surface-subtle px-1.5 text-caption">
                            {catalogs.name('PACKAGE_TYPE', p.gift_package.package_type_code) ??
                              p.gift_package.package_type_code}
                          </span>
                          {p.requires_approval && (
                            <span className="rounded-tag bg-warning-subtle px-1.5 text-caption text-on-warning-subtle">
                              Cần duyệt
                            </span>
                          )}
                        </span>
                        <span className="text-caption text-fg-muted">
                          {`${p.gift_package.name} · tối đa ${percentText(p.max_quantity)} ${UNIT_LABEL[p.gift_package.unit_code]}`}
                        </span>
                      </button>
                    </li>
                  ))}
                </ul>
              ),
          },
        ]}
      />
    </Dialog>
  );
}
