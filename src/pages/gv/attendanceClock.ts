// Đồng hồ điểm danh của màn Buổi dạy (canvas S03, S03a–c): kiểu dữ liệu của app.session_attendance_clock và hàm hiển thị thuần.
// Hạn và trạng thái do máy chủ tính (R-GV-16); trình duyệt chỉ đếm lùi từ số giây máy chủ trả.

export type ClockState =
  'CHUA_DEN_GIO' | 'DEN_GIO' | 'SAP_HET_HAN' | 'QUA_HAN' | 'DA_DIEM_DANH' | 'CHUA_CHOT_DS';

export type AttendanceClock = {
  /** null: buổi Hoàn thành hoặc Huỷ. */
  state: ClockState | null;
  server_now: string;
  due_at: string | null;
  seconds_left: number | null;
  attendance_done: number;
  attendance_total: number;
};

/** Bốn trạng thái có nút tròn và đồng hồ; hai trạng thái còn lại dùng khuôn báo sẵn có. */
export type HeroState = 'CHUA_DEN_GIO' | 'DEN_GIO' | 'SAP_HET_HAN' | 'QUA_HAN';

export const HERO_TEXT: Record<
  HeroState,
  { badge: string; title: string; under: string; hint: string }
> = {
  DEN_GIO: {
    badge: 'Đến giờ lên lớp',
    title: 'Sẵn sàng lên lớp!',
    under: 'còn lại để điểm danh',
    hint: 'Bấm nút cam để vào lớp',
  },
  SAP_HET_HAN: {
    badge: 'Sắp hết hạn',
    title: 'Sắp hết thời gian điểm danh!',
    under: 'còn lại để điểm danh',
    hint: 'Bấm nút cam để vào lớp ngay',
  },
  QUA_HAN: {
    badge: 'Quá hạn điểm danh',
    title: 'Đã quá giờ điểm danh',
    under: 'Đã hết thời gian điểm danh',
    hint: 'Buổi chưa điểm danh khi hết hạn',
  },
  CHUA_DEN_GIO: {
    badge: 'Sắp diễn ra',
    title: 'Chưa đến giờ lên lớp',
    under: 'đến giờ bắt đầu',
    hint: 'Có thể điểm danh sớm khi đã đến lớp',
  },
};

export function isHeroState(state: ClockState | null): state is HeroState {
  return state !== null && state in HERO_TEXT;
}

const REFRESH_MS = 15_000; // allow-number: chu kỳ hỏi lại máy chủ khi đang đếm (kỹ thuật), không phải mốc nghiệp vụ

/**
 * Mốc nhắc «Sắp hết hạn» là tham số ở máy chủ (R-GV-16) và hàm không trả mốc đó, nên đang «Đến giờ» hoặc «Chưa đến giờ»
 * thì hỏi lại định kỳ để màn đang mở tự đổi trạng thái.
 */
export function clockRefetchMs(state: ClockState | null | undefined): number | false {
  return state === 'DEN_GIO' || state === 'SAP_HET_HAN' || state === 'CHUA_DEN_GIO'
    ? REFRESH_MS
    : false;
}

const SECONDS_PER_MINUTE = 60; // allow-number: đổi đơn vị
const SECONDS_PER_HOUR = 3600; // allow-number: đổi đơn vị
const SECONDS_PER_DAY = 86_400; // allow-number: đổi đơn vị
const MS_PER_SECOND = 1000; // allow-number: đổi đơn vị
const pad = (n: number) => String(n).padStart(2, '0'); // allow-number: hai chữ số

/** Số giây còn lại: lấy số máy chủ trả trừ thời gian đã trôi từ lúc nhận (không dùng giờ trên máy để tính hạn). */
export function secondsRemaining(secondsLeft: number, receivedAt: number, now: number): number {
  return Math.max(0, secondsLeft - Math.floor((now - receivedAt) / MS_PER_SECOND));
}

/**
 * «15:00», «00:45»; từ một giờ trở lên «2:05:00»; từ một ngày trở lên «3 ngày 08:35:22» (Ra soát 20:55 16/12: buổi còn hơn 3 ngày
 * hiện «80:35:22» khó đọc; số giây máy chủ trả đúng là tới giờ bắt đầu).
 */
export function clockText(seconds: number): string {
  const days = Math.floor(seconds / SECONDS_PER_DAY);
  const hours = Math.floor((seconds % SECONDS_PER_DAY) / SECONDS_PER_HOUR);
  const minutes = Math.floor((seconds % SECONDS_PER_HOUR) / SECONDS_PER_MINUTE);
  const tail = `${pad(minutes)}:${pad(seconds % SECONDS_PER_MINUTE)}`;
  if (days > 0) return `${days} ngày ${pad(hours)}:${tail}`;
  return hours > 0 ? `${hours}:${tail}` : tail;
}
