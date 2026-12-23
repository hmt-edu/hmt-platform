// Hàm thuần: buổi tiếp theo của giáo viên (dùng ở «Xem nhanh buổi tiếp theo» của Lịch dạy trên điện thoại).
import { endsAt, type MySession } from './todayLogic';

/** Buổi tiếp theo: buổi đầu tiên chưa Done, chưa kết thúc (đang diễn ra cũng tính). `rows` đã xếp theo ngày, giờ. */
export function nextSessionOf(rows: MySession[], now: Date): MySession | null {
  return rows.find((s) => s.status_code !== 'DONE' && endsAt(s).getTime() > now.getTime()) ?? null;
}
