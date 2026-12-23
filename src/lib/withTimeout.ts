// Giới hạn thời gian chờ một lượt tải: quá hạn thì báo lỗi để màn hiện nút Thử lại, không quay mãi (Chat 21:25 22/12: staging đứng ở «Đang tải quyền…»).

/** Lỗi quá thời gian chờ; câu tiếng Việt để màn hiện thẳng. */
export class TimeoutError extends Error {
  constructor(message = 'Máy chủ trả lời quá lâu. Bấm Thử lại.') {
    super(message);
    this.name = 'TimeoutError';
  }
}

/** Chờ `work` tối đa `ms` mili giây; quá hạn thì từ chối bằng TimeoutError (lượt gọi gốc vẫn có thể chạy nền, kết quả bị bỏ). */
export function withTimeout<T>(work: Promise<T>, ms: number): Promise<T> {
  return new Promise<T>((resolve, reject) => {
    const timer = setTimeout(() => reject(new TimeoutError()), ms);
    work.then(
      (value) => {
        clearTimeout(timer);
        resolve(value);
      },
      (error: unknown) => {
        clearTimeout(timer);
        reject(error instanceof Error ? error : new Error(String(error)));
      },
    );
  });
}
