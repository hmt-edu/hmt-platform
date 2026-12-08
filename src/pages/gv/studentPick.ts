// Thanh chọn em của màn Nhận xét từng em: trạng thái từng em và «Sang em chưa xong kế tiếp».
export type PickStatus = 'done' | 'missing' | 'absent';

/** Em chưa xong kế tiếp sau `index` (vòng lại đầu danh sách); null nếu mọi em đã xong hoặc vắng. */
export function nextUnfinished(statuses: PickStatus[], index: number): number | null {
  for (let step = 1; step <= statuses.length; step += 1) {
    const i = (index + step) % statuses.length;
    if (statuses[i] === 'missing') return i;
  }
  return null;
}
