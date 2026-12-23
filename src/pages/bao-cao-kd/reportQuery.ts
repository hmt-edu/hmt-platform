// Tuỳ chọn gọi số dùng chung cho mọi khối của Báo cáo Khối Kinh doanh (Tầng 1 và Tầng 2).
/**
 * Lỗi thì hiện thẻ lỗi ngay, không tự thử lại (Ra soát 04:55, Chat 04:58 23/12): mặc định của app thử lại (src/lib/query.ts), trong lúc
 * đó màn vẫn như đang tải hoặc còn số đang xem, người xem không biết kỳ mới đã lỗi. Người xem bấm «Tải lại» ở thẻ lỗi.
 */
export const REPORT_QUERY_OPTIONS = { retry: false } as const;
