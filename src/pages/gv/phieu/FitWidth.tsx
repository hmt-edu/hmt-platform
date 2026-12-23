// Thu nhỏ một khối bề ngang cố định (phiếu 794px) cho vừa chỗ chứa, giữ tỉ lệ (hộp xem phiếu, điện thoại). Không phóng to quá cỡ thật.
import { useLayoutEffect, useRef, useState, type ReactNode } from 'react';

export function FitWidth({ width, children }: { width: number; children: ReactNode }) {
  const box = useRef<HTMLDivElement>(null);
  const [scale, setScale] = useState(1);
  useLayoutEffect(() => {
    const el = box.current;
    if (!el) return;
    const measure = () => setScale(Math.min(1, el.clientWidth / width));
    measure();
    const observer = new ResizeObserver(measure);
    observer.observe(el);
    return () => observer.disconnect();
  }, [width]);
  return (
    <div ref={box} className="w-full">
      <div style={{ width, zoom: scale }}>{children}</div>
    </div>
  );
}
