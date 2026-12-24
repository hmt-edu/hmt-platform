// Bảng danh sách cao vừa màn (khung 1 Soi UX, Chat xem staging 23/12): trước đây khung cuộn của bảng cao cố định
// 100dvh-14rem, mà phần trên (thanh trên, thẻ mục, thanh lọc) cộng chân bảng thường cao hơn 14rem, nên trang
// cuộn thêm một thanh nữa. Nay đo chỗ thật: chiều cao cửa sổ trừ phần nằm trên và dưới bảng.
import { useLayoutEffect, useState, type RefObject } from 'react';

/** Thấp nhất bảng được co (px): màn quá thấp thì để trang cuộn, không ép bảng thành vài dòng. */
export const FIT_MIN_PX = 240; // allow-number: cỡ giao diện (px), không phải số nghiệp vụ

/**
 * Chiều cao tối đa cho khung bảng để cả trang vừa cửa sổ.
 * top: mép trên bảng tính từ đầu trang; below: phần trang nằm dưới bảng (chân bảng, lề dưới).
 */
export function fitHeight(viewport: number, top: number, below: number, min = FIT_MIN_PX): number {
  return Math.max(min, Math.floor(viewport - top - below));
}

/** Đo lại khi cửa sổ đổi cỡ hay nội dung trang đổi (chip lọc, thanh hàng loạt). Trả undefined khi tắt hoặc chưa đo. */
export function useFitViewport(
  ref: RefObject<HTMLElement | null>,
  enabled: boolean,
): number | undefined {
  const [height, setHeight] = useState<number | undefined>(undefined);
  useLayoutEffect(() => {
    const el = ref.current;
    if (!enabled || !el) return;
    const measure = () => {
      const top = el.getBoundingClientRect().top + window.scrollY;
      const below = document.documentElement.scrollHeight - (top + el.offsetHeight);
      const next = fitHeight(window.innerHeight, top, Math.max(0, below));
      setHeight((prev) => (prev === next ? prev : next));
    };
    measure();
    window.addEventListener('resize', measure);
    const observer = typeof ResizeObserver === 'undefined' ? null : new ResizeObserver(measure);
    observer?.observe(document.body);
    return () => {
      window.removeEventListener('resize', measure);
      observer?.disconnect();
    };
  }, [ref, enabled]);
  return height;
}
