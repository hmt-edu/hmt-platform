// Chú giải «Viền trái theo nhãn» của Lịch dạy: mỗi màn chỉ có MỘT bản.
// Máy tính: gọn sau nút «?» ở thanh công cụ (cả Tuần và Tháng). Điện thoại: mở sẵn phía trên lưới Tuần, không nút «?»
// (khung GV2-03_dt_lich_tuan). Trước đây máy tính xem Tuần hiện cả hai bản (lỗi anh Trường báo 05/12).
export function legendSlots(
  view: string,
  monthly: boolean,
  narrow: boolean,
): { phone: boolean; toolbar: boolean } {
  return {
    phone: view === 'tuan' && narrow,
    toolbar: !narrow && (view === 'tuan' || monthly),
  };
}
