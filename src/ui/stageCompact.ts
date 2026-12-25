/**
 * Thanh giai đoạn co vừa khung (`fit`) có rút gọn không (Chat 11:52 25/12, soát khổ 1280/1440: thanh C1–C4 hồ sơ Lead cắt
 * «C2 Chưa …», «C3 Khôn…» ở cả 1280 lẫn 1440).
 * Đầy đủ: mọi bước ghi «mã + tên». Nhãn nào bị cắt thì rút gọn: chỉ bước hiện tại và bước kế ghi tên, bước khác chỉ ghi mã
 * (rê chuột thấy đủ tên), như thanh L1–L8 phiếu tái tục. Khung rộng ra đủ chỗ cho tên đầy đủ thì hiện lại đầy đủ.
 * `need`: bề rộng khung cần để ghi đủ tên, đo lúc còn đầy đủ (bề rộng khung + phần chữ bị cắt); null là đang đầy đủ.
 */
export function nextStageNeed(a: {
  need: number | null;
  viewWidth: number;
  /** Phần chữ bị cắt của từng nhãn (scrollWidth − clientWidth), chỉ đo được lúc đầy đủ. */
  deficits: number[];
}): number | null {
  if (a.need !== null) return a.viewWidth >= a.need ? null : a.need;
  const cut = a.deficits.reduce((sum, d) => sum + Math.max(0, d), 0);
  // Lệch 1px do làm tròn không tính là cắt chữ.
  return cut > 1 ? a.viewWidth + cut : null;
}
