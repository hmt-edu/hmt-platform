// Đo thời gian từng bước của một Edge Function và gắn vào tiêu đề Server-Timing (chuẩn W3C), để Network tab
// của trình duyệt chỉ ra bước nào chậm. CHỈ ghi tên bước và số mili giây: không bao giờ ghi dữ liệu người dùng.
// Tên bước do mã đặt cố định (a-z, 0-9, gạch dưới), không lấy từ yêu cầu.

export type StepTimer = {
  /** Ghi bước vừa xong: thời gian tính từ bước trước (hoặc từ lúc bắt đầu). */
  mark: (name: string) => void;
  /** Giá trị tiêu đề Server-Timing, ví dụ `turnstile;dur=312.4, precheck;dur=45.1, total;dur=401.0`. */
  header: () => string;
};

const DECIMALS = 1; // allow-number: số chữ số thập phân khi ghi mili giây
const VALID_NAME = /^[a-z0-9_]+$/;

export function createStepTimer(now: () => number = () => performance.now()): StepTimer {
  const start = now();
  let last = start;
  const steps: Array<[string, number]> = [];
  return {
    mark(name) {
      if (!VALID_NAME.test(name)) return;
      const t = now();
      steps.push([name, t - last]);
      last = t;
    },
    header() {
      const parts = steps.map(([name, ms]) => `${name};dur=${ms.toFixed(DECIMALS)}`);
      parts.push(`total;dur=${(now() - start).toFixed(DECIMALS)}`);
      return parts.join(', ');
    },
  };
}

/** Trả bản sao câu trả lời có thêm tiêu đề Server-Timing (thân và trạng thái giữ nguyên). */
export function withServerTiming(res: Response, timer: StepTimer): Response {
  const headers = new Headers(res.headers);
  headers.set('Server-Timing', timer.header());
  return new Response(res.body, { status: res.status, headers });
}
