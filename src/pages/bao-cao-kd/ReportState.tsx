// Thẻ trạng thái dùng chung của Báo cáo Khối Kinh doanh (14.5): rỗng và lỗi, chữ lấy từ stateText.ts.
import { EMPTY_TEXT, ERROR_TEXT, RETRY_LABEL } from './stateText';

/** Chữ «chưa có dữ liệu» trong thân một thẻ biểu đồ. */
export function EmptyNote() {
  return <div className="ch-f">{EMPTY_TEXT}</div>;
}

/** Nút «Tải lại» gọi lại phần bị lỗi. */
export function RetryButton({ onRetry }: { onRetry: () => void }) {
  return (
    <button type="button" className="fchip" onClick={onRetry}>
      {RETRY_LABEL}
    </button>
  );
}

/** Cả một phần không tải được: một thẻ rộng 12 cột, chữ lỗi và nút Tải lại. */
export function ErrorCard({ onRetry }: { onRetry: () => void }) {
  return (
    <div className="card s12 hauto" role="alert">
      <div className="ch-top">
        <span className="eb">{ERROR_TEXT}</span>
      </div>
      <div className="ch-f">
        <RetryButton onRetry={onRetry} />
      </div>
    </div>
  );
}
