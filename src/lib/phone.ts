// Kiểm số điện thoại Việt Nam ở giao diện, để báo lỗi sớm tại ô. Máy chủ vẫn kiểm lại (app.normalize_phone, HMT_SDT_SAI).

export const PHONE_ERROR = 'Số điện thoại cần đủ 10 số, bắt đầu bằng 0.';

const PHONE = /^(0|\+?84)\d{9}$/; // allow-number: SĐT Việt Nam 9 số sau đầu số (cấu trúc số điện thoại)

/** Cho gõ khoảng trắng, dấu chấm, gạch nối; nhận đầu +84 hoặc 84 (máy chủ đổi về 0). */
export function isVnPhone(value: string): boolean {
  return PHONE.test(value.replace(/[\s.-]/g, ''));
}

/** Lỗi khi rời ô: ô trống chưa báo (việc bắt buộc kiểm lúc Lưu). */
export function phoneBlurError(value: string): string | undefined {
  return value.trim() === '' || isVnPhone(value) ? undefined : PHONE_ERROR;
}
