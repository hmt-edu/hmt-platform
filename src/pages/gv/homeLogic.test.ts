import { describe, expect, it } from 'vitest';
import { nextSessionOf } from './homeLogic';
import type { MySession } from './todayLogic';

const s = (id: string, extra: Partial<MySession> = {}): MySession => ({
  session_id: id,
  class_id: 'c',
  class_code: 'L1',
  subject_name: 'Toán',
  session_no: 2,
  session_date: '2026-11-30',
  start_time: '19:45:00',
  end_time: '21:15:00',
  type_code: 'CHINH',
  status_code: 'DA_CHOT',
  my_role: 'GIAO_VIEN',
  has_content: false,
  deadline_at: '2026-11-30T22:15:00Z',
  pending_reason: null,
  ...extra,
});
const at = (time: string) => new Date(`2026-11-30T${time}:00+07:00`);

describe('buổi tiếp theo', () => {
  it('buổi tiếp theo bỏ buổi Hoàn thành và buổi đã hết giờ, buổi đang diễn ra vẫn tính', () => {
    const rows = [
      s('xong', { status_code: 'DONE' }),
      s('het-gio', { start_time: '17:00:00', end_time: '18:30:00' }),
      s('dang-day'),
      s('mai', { session_date: '2026-12-01' }),
    ];
    expect(nextSessionOf(rows, at('19:55'))?.session_id).toBe('dang-day');
    expect(nextSessionOf(rows, at('21:15'))?.session_id).toBe('mai');
    expect(nextSessionOf([], at('19:55'))).toBeNull();
  });
});
