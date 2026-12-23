// Hai ô riêng của đơn chọn điều khoản cọc (R-TIEN-07): để trống là theo điều khoản.
import { formatMoney } from '../../lib/format';
import { INPUT_CLASS } from '../../ui/Field';
import { MoneyInput } from '../../ui/Inputs';
import {
  depositAmountError,
  depositDaysError,
  type DepositPick,
  type DepositTerm,
} from './orderDeposit';

export function DepositFields({
  term,
  value,
  min,
  onChange,
}: {
  term: DepositTerm;
  value: DepositPick;
  min: number | null;
  onChange: (next: DepositPick) => void;
}) {
  const daysError = depositDaysError(value.days, term);
  return (
    <div className="flex flex-col gap-2 py-1">
      <MoneyInput
        label="Số tiền cọc"
        value={value.amount}
        onChange={(amount) => onChange({ ...value, amount })}
        error={depositAmountError(value.amount, min)}
        help={`Để trống: ${formatMoney(term.amount)} theo điều khoản.${min === null ? '' : ` Tối thiểu ${formatMoney(min)}.`}`}
      />
      <label className="flex flex-col gap-1">
        <span className="text-caption font-semibold text-fg-label">
          Hạn phần còn lại (ngày sau khi duyệt)
        </span>
        <input
          inputMode="numeric"
          autoComplete="off"
          className={`${INPUT_CLASS} tabular w-28`}
          value={value.days === null ? '' : String(value.days)}
          onChange={(e) => {
            const text = e.target.value.replace(/\D/g, '');
            onChange({ ...value, days: text === '' ? null : Number(text) });
          }}
        />
        {daysError ? (
          <span role="alert" className="text-caption text-on-danger-subtle">
            {daysError}
          </span>
        ) : (
          <span className="text-caption text-fg-muted">
            {`Để trống: ${term.maxDays} ngày theo điều khoản. Từ 0 đến ${term.maxDays}.`}
          </span>
        )}
      </label>
    </div>
  );
}
