// Bảng danh sách cao vừa màn (khung 1 Soi UX, Chat xem staging 23/12): trước đây khung cuộn của bảng cao cố định
// 100dvh-14rem, mà phần trên (thanh trên, thẻ mục, thanh lọc) cộng chân bảng thường cao hơn 14rem, nên trang
// cuộn thêm một thanh. Nay đo chỗ thật: chiều cao cửa sổ trừ phần nằm trên và dưới bảng.
import { useLayoutEffect, useState } from 'react';

/** Thấp nhất bảng được co (px): màn quá thấp thì để trang cuộn, không ép bảng thành vài dòng. */
export const FIT_MIN_PX = 240; // allow-number: cỡ giao diện (px), không phải số nghiệp vụ

/**
 * Chiều cao tối đa cho khung bảng để cả trang vừa cửa sổ.
 * top: mép trên bảng tính từ mép trên cửa sổ khi trang ở đầu; below: phần nội dung nằm dưới bảng (chân bảng, lề dưới).
 */
export function fitHeight(viewport: number, top: number, below: number, min = FIT_MIN_PX): number {
  return Math.max(min, Math.floor(viewport - top - below));
}

type Box = { getBoundingClientRect(): { top: number; bottom: number } };

/**
 * Đo cho một khung bảng. Phần dưới bảng lấy từ đáy KHỐI NỘI DUNG chứa bảng (con đầu của <main>), không lấy chiều cao
 * trang: khung CRM cao tối thiểu bằng màn (min-h-dvh), nên chiều cao trang gồm cả khoảng đệm trống, đo theo đó thì
 * bảng kẹt ở chiều cao lúc đang tải (Ra soát #1938). Hai số top và below không phụ thuộc chiều cao của chính bảng.
 */
export function measureFit(
  el: Box,
  content: Box | null,
  viewport: number,
  scrollY: number,
): number {
  const rect = el.getBoundingClientRect();
  const below = content ? Math.max(0, content.getBoundingClientRect().bottom - rect.bottom) : 0;
  return fitHeight(viewport, rect.top + scrollY, below);
}

/**
 * Trả [ref gọi lại để gắn vào khung bảng, chiều cao tối đa]. Dùng ref gọi lại để đo cả khi khung bảng mới hiện
 * sau lúc trống (Ra soát #1938, cùng kiểu #1921). Đo lại khi cửa sổ đổi cỡ hoặc khối nội dung đổi cỡ (chip lọc,
 * thanh hàng loạt, dòng về). Chưa đo hoặc tắt thì undefined.
 */
export function useFitViewport(
  enabled: boolean,
): [(node: HTMLElement | null) => void, number | undefined] {
  const [node, setNode] = useState<HTMLElement | null>(null);
  const [height, setHeight] = useState<number | undefined>(undefined);
  useLayoutEffect(() => {
    if (!enabled || !node) return;
    const content = node.closest('main')?.firstElementChild ?? null;
    const measure = () => {
      const next = measureFit(node, content, window.innerHeight, window.scrollY);
      setHeight((prev) => (prev === next ? prev : next));
    };
    measure();
    window.addEventListener('resize', measure);
    const observer = typeof ResizeObserver === 'undefined' ? null : new ResizeObserver(measure);
    observer?.observe(content ?? document.body);
    return () => {
      window.removeEventListener('resize', measure);
      observer?.disconnect();
    };
  }, [node, enabled]);
  return [setNode, enabled && node ? height : undefined];
}
