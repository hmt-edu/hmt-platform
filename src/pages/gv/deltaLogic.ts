// Dòng «↑ n so với kỳ trước» dưới các thẻ số (canvas S01, GV13, GV16). Chênh lệch do máy chủ tính; ở đây chỉ ghép chữ.

export type Delta = { arrow: '↑' | '↓' | ''; text: string };

const number = (digits: number) =>
  new Intl.NumberFormat('vi-VN', { minimumFractionDigits: 0, maximumFractionDigits: digits });

/**
 * «↑4 giờ so với tháng trước». delta null (chưa có kỳ trước) thì trả null: không hiện dòng. 0 thì «Không đổi so với …», không mũi tên.
 * `digits` là số chữ số lẻ tối đa (giờ, điểm: 1; số buổi, số em: 0). `unit` có thể rỗng (điểm).
 */
export function deltaText(
  delta: number | null | undefined,
  since: string,
  unit = '',
  digits = 0,
): Delta | null {
  if (delta === null || delta === undefined || Number.isNaN(delta)) return null;
  const suffix = unit ? ` ${unit}` : '';
  const rounded = Number(delta.toFixed(digits));
  if (rounded === 0) return { arrow: '', text: `Không đổi so với ${since}` };
  const arrow = rounded > 0 ? '↑' : '↓';
  return { arrow, text: `${number(digits).format(Math.abs(rounded))}${suffix} so với ${since}` };
}
