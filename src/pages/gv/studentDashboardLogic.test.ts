import { describe, expect, it } from 'vitest';
import {
  absentOrLate,
  inRange,
  latestReviewedSessionId,
  onlyCurrentCriteria,
  rangeOptions,
  scopeSessions,
  sessionMap,
} from './studentDashboardLogic';
import type { ProfileSession } from './studentProfileLogic';

// Dữ liệu giả: buổi n học ngày n/11/2026, danh sách mới trước như máy chủ trả.
function session(n: number, over: Partial<ProfileSession> = {}): ProfileSession {
  return {
    session_id: `s${n}`,
    session_no: n,
    session_date: `2026-11-${String(n).padStart(2, '0')}`,
    status_code: 'DONE',
    attendance_code: 'CO_MAT',
    attendance_name: 'Có mặt',
    criteria: [],
    homework: null,
    ...over,
  };
}
const twelve = Array.from({ length: 12 }, (_, i) => session(12 - i));

describe('scopeSessions', () => {
  it('chỉ giữ buổi Chốt lịch, Hoàn thành và không ở tương lai', () => {
    const list = [
      session(20),
      session(3, { status_code: 'DA_CHOT' }),
      session(2, { status_code: 'NHAP' }),
      session(1),
    ];
    expect(scopeSessions(list, '2026-11-10').map((s) => s.session_no)).toEqual([3, 1]);
  });
});

describe('rangeOptions', () => {
  it('có mốc 10, 5 buổi gần nhất và tháng của buổi gần nhất', () => {
    const options = rangeOptions(twelve);
    expect(options.map((o) => o.label)).toEqual([
      'Toàn khoá (12 buổi)',
      '10 buổi gần nhất',
      '5 buổi gần nhất',
      'Tháng 11',
    ]);
    const five = options.find((o) => o.key === 'last-5');
    expect(five && inRange(twelve, five)).toHaveLength(5);
    expect(options.at(-1)).toMatchObject({ from: '2026-11-01', to: '2026-11-30' });
  });
  it('ít buổi thì không hiện mốc thừa; chưa có buổi chỉ còn Toàn khoá', () => {
    expect(rangeOptions([session(1)]).map((o) => o.key)).toEqual(['all', 'month']);
    expect(rangeOptions([]).map((o) => o.label)).toEqual(['Toàn khoá (0 buổi)']);
  });
});

describe('absentOrLate', () => {
  it('chỉ giữ buổi vắng và đi muộn, giữ thứ tự', () => {
    const list = [
      session(4, { attendance_code: 'VANG_KHONG_PHEP' }),
      session(3, { attendance_code: 'DI_MUON' }),
      session(2),
      session(1, { attendance_code: 'DI_MUON' }),
    ];
    expect(absentOrLate(list).map((s) => s.session_no)).toEqual([4, 3, 1]);
  });
});

describe('sessionMap', () => {
  it('ô sau buổi gần nhất là chưa học; số buổi em không có dòng ở trước thì bỏ', () => {
    const map = sessionMap([session(4, { attendance_code: 'DI_MUON' }), session(2)], 6);
    expect(map.map((c) => [c.no, c.studied])).toEqual([
      [2, true],
      [4, true],
      [5, false],
      [6, false],
    ]);
    expect(map[1]?.code).toBe('DI_MUON');
    expect(sessionMap([], null)).toEqual([]);
  });
});

describe('V3: chỉ giữ tiêu chí của bộ đang dùng', () => {
  const c = (name: string) => ({
    group_code: 'TIEP_THU',
    name,
    sort_order: 1,
    own_avg: 3,
    class_avg: 3,
  });
  it('lọc theo tên trong phiếu buổi gần nhất, bỏ tên bản cũ', () => {
    const out = onlyCurrentCriteria([c('Mới A'), c('Cũ B'), c('Mới C')], ['Mới A', 'Mới C']);
    expect(out.map((x) => x.name)).toEqual(['Mới A', 'Mới C']);
  });
  it('chưa có danh sách hiện hành hoặc không trùng tên nào: giữ nguyên', () => {
    const all = [c('A'), c('B')];
    expect(onlyCurrentCriteria(all, null)).toEqual(all);
    expect(onlyCurrentCriteria(all, ['Z'])).toEqual(all);
  });
});

describe('RS-1409 nhóm 1(b): không lấy phiếu của buổi giáo viên khác dạy (tránh 400)', () => {
  it('bỏ buổi trong danh sách chặn, lấy buổi có nhận xét kế tiếp', () => {
    const mk = (id: string, date: string) =>
      ({
        session_id: id,
        session_date: date,
        groups: { own: { THAI_DO: 4 }, class: {} },
      }) as Parameters<typeof latestReviewedSessionId>[0][number];
    const rows = [mk('khac', '2026-12-10'), mk('minh', '2026-12-05')];
    expect(latestReviewedSessionId(rows, new Set(['khac']))).toBe('minh');
    expect(latestReviewedSessionId(rows, new Set(['khac', 'minh']))).toBeNull();
  });
});

describe('V3: phiếu để lấy bộ tiêu chí là buổi gần nhất ĐÃ có nhận xét', () => {
  const s = (id: string, date: string, own: Record<string, number>) =>
    ({ session_id: id, session_date: date, groups: { own, class: {} } }) as Parameters<
      typeof latestReviewedSessionId
    >[0][number];
  it('buổi mới nhất chưa có nhận xét thì lấy buổi có nhận xét liền trước', () => {
    const rows = [
      s('b4', '2026-12-10', {}),
      s('b3', '2026-12-05', { THAI_DO: 4 }),
      s('b2', '2026-12-01', { THAI_DO: 3 }),
    ];
    expect(latestReviewedSessionId(rows)).toBe('b3');
  });
  it('không buổi nào có nhận xét: null', () => {
    expect(latestReviewedSessionId([s('b1', '2026-12-01', {})])).toBeNull();
    expect(latestReviewedSessionId([])).toBeNull();
  });
});
