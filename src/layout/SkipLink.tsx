// Liên kết «Bỏ qua tới nội dung» (Soi UX CSKH dòng 40, khuôn chung): phím Tab đầu tiên trên trang dừng ở đây; ẩn tới khi được focus.
// Bấm thì nhảy qua menu và thanh trên cùng, vào vùng nội dung chính (main có id MAIN_ID, tabIndex -1).
export const MAIN_ID = 'noi-dung-chinh';

export function SkipLink() {
  return (
    <a
      href={`#${MAIN_ID}`}
      className="focus-ring sr-only rounded-control bg-surface px-3 py-2 text-body font-medium text-fg shadow-md focus:not-sr-only focus:fixed focus:top-2 focus:left-2 focus:z-50"
    >
      Bỏ qua tới nội dung
    </a>
  );
}
