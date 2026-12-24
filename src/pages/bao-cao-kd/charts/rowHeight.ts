import type { CardHeight } from './parts';

/**
 * Chiều cao thẻ trong một hàng (Chat 15:48 24/12): cả hàng đều trống thì thẻ thấp lại theo nội dung; còn một thẻ có số thì
 * giữ chiều cao chung để hai thẻ cạnh nhau không lệch hàng.
 */
export const rowHeight = (rowEmpty: boolean, h: CardHeight = 'h320'): CardHeight =>
  rowEmpty ? 'hauto' : h;
