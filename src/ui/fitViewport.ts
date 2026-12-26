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
 * Đo cho một khung bảng. Phần dưới bảng = từ đáy bảng tới đáy GỐC DANH SÁCH (phần tử có data-fit-root: chân bảng,
 * phân trang), cộng lề dưới của khối nội dung (padBottom).
 * - Không lấy chiều cao trang: khung CRM cao tối thiểu bằng màn (min-h-dvh), đo theo đó thì bảng kẹt ở chiều cao lúc
 *   đang tải (Ra soát #1938).
 * - Không lấy đáy cả khối nội dung: màn có phần đứng sau danh sách (Lên khối: mục «Các đợt đã chạy») sẽ làm danh sách
 *   co tới sàn; phần đó để trang cuộn xuống xem (Code C đọc chéo #1938).
 * Các số này không phụ thuộc chiều cao của chính bảng.
 */
export function measureFit(
  el: Box,
  root: Box | null,
  padBottom: number,
  viewport: number,
  scrollY: number,
): number {
  const rect = el.getBoundingClientRect();
  const tail = root ? Math.max(0, root.getBoundingClientRect().bottom - rect.bottom) : 0;
  return fitHeight(viewport, rect.top + scrollY, tail + padBottom);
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
    // Chỉ đo khi bảng nằm trong <main> (khung trang); bảng trong hộp thoại (portal ra ngoài main) thì tắt, giữ lớp max-h cũ.
    const main = node.closest('main');
    const content = main?.firstElementChild ?? null;
    if (!main || !content) return;
    // Màn có dòng ghi chú ngắn ngay sau danh sách (Gói bán, Số dư, cổng GV: «Hiển thị 1 – N / N lớp») đánh dấu
    // data-fit-root="page" ở khung trang để dòng đó vẫn nằm trong màn khi hộp bảng kéo tới đáy (dao-tao 131).
    const root = node.closest('[data-fit-root="page"]') ?? node.closest('[data-fit-root]');
    const measure = () => {
      // Lề dưới: CRM đặt ở khối nội dung trong <main>, cổng GV đặt ở chính <main>; cộng cả hai.
      const pad =
        (Number.parseFloat(getComputedStyle(content).paddingBottom) || 0) +
        (Number.parseFloat(getComputedStyle(main).paddingBottom) || 0);
      const next = measureFit(node, root, pad, window.innerHeight, window.scrollY);
      setHeight((prev) => (prev === next ? prev : next));
    };
    measure();
    window.addEventListener('resize', measure);
    const observer = typeof ResizeObserver === 'undefined' ? null : new ResizeObserver(measure);
    observer?.observe(content);
    return () => {
      window.removeEventListener('resize', measure);
      observer?.disconnect();
    };
  }, [node, enabled]);
  return [setNode, enabled && node ? height : undefined];
}
