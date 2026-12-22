// Hộp "Chọn chính sách ưu đãi" của lưới Báo giá, Đơn hàng (khung BH02_ck; anh 22:42 01/12: hộp lớn có tìm, lọc như hộp sản phẩm). Chọn
// nhiều chính sách (cộng dồn), tối đa một chính sách tặng giờ (Đ174). Chính sách % tự điền (gồm Ưu đãi linh hoạt, R-V2-45) nhập % ngay
// trong hộp. Danh sách do list_applicable_discount_policies trả; "Áp dụng" mới ghi vào dòng; mức, trần do máy chủ kiểm.
import { useState } from 'react';
import { Button } from '../../ui/Button';
import { Dialog, Select } from '../../ui/Overlays';
import { Checkbox, INPUT_CLASS } from '../../ui/Field';
import { cn } from '../../ui/cn';
import {
  NO_POLICY_FILTERS,
  POLICY_KIND_OPTIONS,
  filterPolicies,
  amountText,
  kindText,
  needsValue,
  type PolicyApprovalFilter,
  type PolicyFilters,
  type PolicyKindFilter,
} from './policyPickerLogic';
import type { EditRow } from './quoteEdit';
import { percentText, quoteCapText } from './quotePreview';
import type { DiscountPolicy } from './useQuoteData';
import { usePolicyDraftTotal, type DraftTotal } from './usePolicyDraftTotal';

export type PolicyChoice = { policyId: string; value: string };

const ALL = 'all'; // Select không nhận giá trị rỗng.

export function QuotePolicyDialog({
  open,
  onOpenChange,
  policies,
  selected,
  opportunityId,
  row,
  cap,
  onApply,
}: {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  policies: DiscountPolicy[];
  /** Chính sách đang có trên dòng và mức đã điền (chuỗi, rỗng khi chưa điền). */
  selected: PolicyChoice[];
  /** Cơ hội của báo giá và dòng đang mở: tổng ưu đãi trong hộp do máy chủ xem thử ngay khi tích. */
  opportunityId: string;
  row: EditRow | undefined;
  /** Trần ưu đãi mỗi dòng (%), để nói trong câu cảnh báo. */
  cap: number | null;
  onApply: (choices: PolicyChoice[]) => void;
}) {
  if (!open) return null;
  return (
    <PolicyBody
      onOpenChange={onOpenChange}
      policies={policies}
      selected={selected}
      opportunityId={opportunityId}
      row={row}
      cap={cap}
      onApply={onApply}
    />
  );
}

/** Chữ «Tổng ưu đãi» ở chân hộp theo kết quả xem thử. */
function totalLabel(t: DraftTotal): string {
  if (t.status === 'ok') return `${percentText(t.percent)}%`;
  if (t.status === 'pending') return 'đang tính…';
  return '—';
}

function PolicyBody({
  onOpenChange,
  policies,
  selected,
  opportunityId,
  row,
  cap,
  onApply,
}: {
  onOpenChange: (open: boolean) => void;
  policies: DiscountPolicy[];
  selected: PolicyChoice[];
  opportunityId: string;
  row: EditRow | undefined;
  cap: number | null;
  onApply: (choices: PolicyChoice[]) => void;
}) {
  const [chosen, setChosen] = useState<PolicyChoice[]>(selected);
  // Soi UX Bán hàng BH-L3 (dòng 4): tổng đổi ngay khi tích, báo vượt trần trước khi Áp dụng.
  const draft = usePolicyDraftTotal(opportunityId, row, chosen);
  const overCap = draft.status === 'ok' && draft.overCap;
  const [text, setText] = useState('');
  const [filters, setFilters] = useState<PolicyFilters>(NO_POLICY_FILTERS);
  const chosenIds = chosen.map((c) => c.policyId);
  const giftChosen = policies.find((p) => p.kind === 'GIFT_HOURS' && chosenIds.includes(p.id));
  const shown = filterPolicies(policies, text, filters);
  const filtering = text.trim() !== '' || filters.kind !== '' || filters.approval !== '';
  function toggle(id: string) {
    setChosen((cur) =>
      cur.some((c) => c.policyId === id)
        ? cur.filter((c) => c.policyId !== id)
        : [...cur, { policyId: id, value: '' }],
    );
  }
  function setValue(id: string, value: string) {
    setChosen((cur) => cur.map((c) => (c.policyId === id ? { ...c, value } : c)));
  }
  return (
    <Dialog
      open
      onOpenChange={onOpenChange}
      title="Chọn chính sách ưu đãi"
      description="Chọn nhiều chính sách thì cộng dồn, nhưng tối đa một chính sách tặng giờ. Tổng quá trần chỉ cảnh báo."
      wide
      footer={
        <>
          <span
            // Đọc lại tổng khi đổi, không dùng role status: hộp đã có dòng trạng thái «N ưu đãi» của ô tìm.
            aria-live="polite"
            className={cn(
              'mr-auto self-center text-body',
              overCap ? 'text-on-warning-subtle' : 'text-fg-muted',
            )}
          >
            Tổng ưu đãi:{' '}
            <b className={cn('tabular', overCap ? 'text-on-warning-subtle' : 'text-fg')}>
              {totalLabel(draft)}
            </b>
            {overCap && <> · {quoteCapText(cap)}</>}
            {draft.status === 'error' && <> · {draft.message}</>}
          </span>
          <Button onClick={() => onOpenChange(false)}>Huỷ</Button>
          <Button
            variant="primary"
            onClick={() => {
              onApply(chosen);
              onOpenChange(false);
            }}
          >
            Áp dụng
          </Button>
        </>
      }
    >
      {policies.length === 0 ? (
        <p className="text-fg-muted">Chưa có chính sách ưu đãi nào áp dụng được.</p>
      ) : (
        <>
          <input
            type="search"
            aria-label="Tìm ưu đãi"
            placeholder="Tìm ưu đãi: tên, mã"
            autoComplete="off"
            value={text}
            onChange={(e) => setText(e.target.value)}
            className={INPUT_CLASS}
          />
          <div className="grid grid-cols-2 gap-2">
            <div className="flex min-w-0 flex-col gap-1">
              <span aria-hidden="true" className="text-caption text-fg-muted">
                Loại
              </span>
              <Select
                label="Loại ưu đãi"
                value={filters.kind === '' ? ALL : filters.kind}
                onChange={(v) =>
                  setFilters((f) => ({ ...f, kind: (v === ALL ? '' : v) as PolicyKindFilter }))
                }
                options={[{ value: ALL, label: 'Tất cả' }, ...POLICY_KIND_OPTIONS]}
                className="w-full"
              />
            </div>
            <div className="flex min-w-0 flex-col gap-1">
              <span aria-hidden="true" className="text-caption text-fg-muted">
                Duyệt
              </span>
              <Select
                label="Cần duyệt"
                value={filters.approval === '' ? ALL : filters.approval}
                onChange={(v) =>
                  setFilters((f) => ({
                    ...f,
                    approval: (v === ALL ? '' : v) as PolicyApprovalFilter,
                  }))
                }
                options={[
                  { value: ALL, label: 'Tất cả' },
                  { value: 'YES', label: 'Cần duyệt' },
                  { value: 'NO', label: 'Không cần duyệt' },
                ]}
                className="w-full"
              />
            </div>
          </div>
          <div className="flex items-center gap-2 text-caption text-fg-muted">
            <span role="status">{`${String(shown.length)} ưu đãi`}</span>
            {filtering && (
              <Button
                size="sm"
                onClick={() => {
                  setText('');
                  setFilters(NO_POLICY_FILTERS);
                }}
              >
                Bỏ lọc
              </Button>
            )}
          </div>
          {shown.length === 0 ? (
            <p className="py-3 text-center text-fg-muted">
              Không thấy ưu đãi. Thử bỏ bớt bộ lọc hoặc gõ ít chữ hơn.
            </p>
          ) : (
            <ul className="flex max-h-[50dvh] flex-col overflow-y-auto">
              {shown.map((p) => {
                const choice = chosen.find((c) => c.policyId === p.id);
                const blocked =
                  p.kind === 'GIFT_HOURS' && giftChosen !== undefined && giftChosen.id !== p.id;
                const over =
                  choice !== undefined &&
                  choice.value.trim() !== '' &&
                  Number(choice.value.replace(',', '.')) > p.max_value;
                return (
                  <li
                    key={p.id}
                    className="flex flex-wrap items-center gap-2 rounded-control px-2 py-1.5 hover:bg-hover"
                  >
                    <Checkbox
                      className="min-w-0 flex-1"
                      label={
                        <span className="flex flex-col">
                          <span className="flex flex-wrap items-center gap-2">
                            <b className="font-semibold">{p.name}</b>
                            <span>{amountText(p)}</span>
                            {p.fixed_value && (
                              <span className="rounded-tag bg-surface-subtle px-1.5 text-caption">
                                Áp đúng mức
                              </span>
                            )}
                            {p.requires_approval && (
                              <span className="rounded-tag bg-warning-subtle px-1.5 text-caption text-on-warning-subtle">
                                Cần duyệt
                              </span>
                            )}
                          </span>
                          <span className="text-caption text-fg-muted">{kindText(p)}</span>
                          {/* Soi UX Bán hàng BH-L3 (dòng 7, mig 984): điều kiện áp dụng Admin ghi, chỉ để nhắc. */}
                          {p.condition_note && (
                            <span className="text-caption text-fg-muted">
                              Điều kiện: {p.condition_note}
                            </span>
                          )}
                        </span>
                      }
                      checked={choice !== undefined}
                      disabled={blocked}
                      onChange={() => toggle(p.id)}
                    />
                    {choice !== undefined && needsValue(p) && (
                      <span className="flex flex-col items-end gap-0.5">
                        <span className="flex items-center gap-1">
                          <input
                            type="text"
                            inputMode="decimal"
                            aria-label={`Mức ${p.name} (%)`}
                            aria-invalid={over ? true : undefined}
                            placeholder="0"
                            value={choice.value}
                            onChange={(e) => setValue(p.id, e.target.value)}
                            className={cn(INPUT_CLASS, 'w-20 text-right tabular')}
                          />
                          <span>%</span>
                        </span>
                        {over && (
                          <span role="alert" className="text-caption text-on-danger-subtle">
                            {p.is_flexible === true
                              ? `Ưu đãi linh hoạt tối đa ${percentText(p.max_value)}%`
                              : `Tối đa ${percentText(p.max_value)}%`}
                          </span>
                        )}
                      </span>
                    )}
                  </li>
                );
              })}
            </ul>
          )}
        </>
      )}
    </Dialog>
  );
}
