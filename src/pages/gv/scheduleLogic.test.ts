import { describe, expect, it } from 'vitest';
import {
  addMonths,
  blockTitle,
  cardEdge,
  cardTitle,
  debtText,
  gridFits,
  gridHours,
  labelIcon,
  placeInLanes,
  shortLabel,
  statusTag,
  dayChip,
  sessionCrumb,
  defaultDay,
  groupByDay,
  inMonth,
  mondayOf,
  monthLabel,
  monthStartOf,
  monthWeeks,
  nowMark,
  timeAndRoom,
  typeLabel,
  typeTone,
  weekDays,
  weekLabel,
} from './scheduleLogic';
import type { MySession } from './todayLogic';

const s = (
  id: string,
  date: string,
  start: string,
  end: string,
  extra: Partial<MySession> = {},
): MySession => ({
  session_id: id,
  class_id: 'c',
  class_code: 'L1',
  subject_name: 'Toán',
  session_no: 1,
  session_date: date,
  start_time: start,
  end_time: end,
  type_code: 'CHINH',
  status_code: 'DA_CHOT',
  my_role: 'GIAO_VIEN',
  has_content: false,
  deadline_at: '2026-10-24T16:30:00Z',
  pending_reason: null,
  ...extra,
});

describe('GV-03: khung tuần', () => {
  it('Thứ Hai của tuần: mọi ngày trong tuần về cùng một Thứ Hai (kể cả Chủ Nhật)', () => {
    expect(mondayOf('2026-10-12')).toBe('2026-10-12'); // Thứ Hai
    expect(mondayOf('2026-10-15')).toBe('2026-10-12');
    expect(mondayOf('2026-10-18')).toBe('2026-10-12'); // Chủ Nhật 18/10 vẫn thuộc tuần 12–18/10
    expect(mondayOf('2026-11-01')).toBe('2026-10-26'); // qua tháng
  });
  it('bảy ngày, nhãn tuần, nút ngày', () => {
    expect(weekDays('2026-10-26')).toEqual([
      '2026-10-26',
      '2026-10-27',
      '2026-10-28',
      '2026-10-29',
      '2026-10-30',
      '2026-10-31',
      '2026-11-01',
    ]);
    expect(weekLabel('2026-10-12')).toBe('12/10 – 18/10');
    expect(weekLabel('2026-10-26')).toBe('26/10 – 01/11');
    expect(dayChip('2026-10-18')).toEqual({ weekday: 'CN', day: '18' });
    expect(dayChip('2026-10-12')).toEqual({ weekday: 'T2', day: '12' });
    expect(sessionCrumb({ session_no: 21, session_date: '2026-12-01' })).toBe('Buổi 21 · T3 01/12');
    expect(sessionCrumb({ session_no: null, session_date: '2026-12-01' })).toBe('T3 01/12');
  });
  it('chia buổi theo ngày, xếp theo giờ; ngày trống là mảng rỗng; buổi ngoài tuần bị bỏ', () => {
    const days = weekDays('2026-10-12');
    const g = groupByDay(
      [
        s('b', '2026-10-13', '19:30:00', '21:00:00'),
        s('a', '2026-10-13', '08:00:00', '09:30:00'),
        s('c', '2026-10-18', '09:00:00', '10:30:00'),
        s('x', '2026-10-19', '09:00:00', '10:00:00'),
      ],
      days,
    );
    expect(g['2026-10-13']?.map((x) => x.session_id)).toEqual(['a', 'b']);
    expect(g['2026-10-18']?.map((x) => x.session_id)).toEqual(['c']);
    expect(g['2026-10-12']).toEqual([]);
    expect(Object.keys(g)).toHaveLength(7);
  });
  it('loại buổi: chữ luôn có, màu theo loại, loại lạ trung tính', () => {
    expect(
      typeLabel(
        s('a', '2026-10-12', '08:00:00', '09:00:00', {
          session_type_name: 'Buổi củng cố',
          type_code: 'CUNG_CO',
        }),
      ),
    ).toBe('Buổi củng cố');
    expect(typeLabel(s('a', '2026-10-12', '08:00:00', '09:00:00'))).toBe('CHINH'); // máy chủ chưa trả tên: dùng mã
    expect(typeTone('CHINH')).not.toBe(typeTone('CUNG_CO'));
    expect(typeTone('LA')).toBe('neutral');
  });
  it('giờ và phòng; ngày mặc định', () => {
    expect(timeAndRoom(s('a', '2026-10-12', '08:00:00', '09:30:00', { room_name: 'P.201' }))).toBe(
      '08:00–09:30 · P.201',
    );
    expect(timeAndRoom(s('a', '2026-10-12', '08:00:00', '09:30:00', { room_name: null }))).toBe(
      '08:00–09:30',
    );
    const days = weekDays('2026-10-12');
    expect(defaultDay(days, '2026-10-14')).toBe('2026-10-14');
    expect(defaultDay(days, '2026-11-20')).toBe('2026-10-12');
  });
});

describe('lịch tháng (GV-03)', () => {
  it('monthStartOf: mùng 1 của tháng chứa ngày', () => {
    expect(monthStartOf('2026-11-15')).toBe('2026-11-01');
  });
  it('addMonths: sang tháng sau, lùi tháng, qua năm', () => {
    expect(addMonths('2026-11-01', 1)).toBe('2026-12-01');
    expect(addMonths('2026-12-01', 1)).toBe('2027-01-01');
    expect(addMonths('2026-01-01', -1)).toBe('2025-12-01');
    expect(addMonths('2026-03-01', -3)).toBe('2025-12-01');
  });
  it('monthLabel: Tháng mm/yyyy', () => {
    expect(monthLabel('2026-11-01')).toBe('Tháng 11/2026');
  });
  it('monthWeeks: các tuần từ Thứ Hai phủ kín tháng, mỗi tuần bảy ngày', () => {
    // Tháng 11/2026: mùng 1 là Chủ Nhật (nên tuần đầu bắt đầu Thứ Hai 26/10), ngày 30 là Thứ Hai.
    const weeks = monthWeeks('2026-11-01');
    expect(weeks[0]?.[0]).toBe('2026-10-26');
    expect(weeks.every((w) => w.length === 7)).toBe(true);
    expect(weeks.at(-1)?.[0]).toBe('2026-11-30');
    expect(weeks.flat()).toContain('2026-11-01');
    expect(weeks.flat()).toContain('2026-11-30');
  });
  it('inMonth: ngày thừa của tuần đầu thuộc tháng khác', () => {
    expect(inMonth('2026-10-26', '2026-11-01')).toBe(false);
    expect(inMonth('2026-11-15', '2026-11-01')).toBe(true);
  });
});

describe('thẻ lịch GV2-03', () => {
  const label = (code: string, tone: 'danger' | 'warning' | 'info' | 'success' | 'neutral') => ({
    code,
    text: code,
    tone,
  });

  it('viền trái: đỏ thắng, rồi đang diễn ra, rồi vàng, rồi đúng hạn; nháp viền đứt', () => {
    const edge = (status_code: string, ...labels: ReturnType<typeof label>[]) =>
      cardEdge({ status_code, labels });
    expect(edge('DA_CHOT', label('DANG_DIEN_RA', 'info'), label('QUA_HAN', 'danger'))).toBe(
      'danger',
    );
    expect(edge('DA_CHOT', label('LECH_DIEM_DANH', 'warning'), label('DANG_DIEN_RA', 'info'))).toBe(
      'info',
    );
    expect(edge('DONE', label('DUNG_HAN', 'success'), label('CHUA_GUI_PH', 'warning'))).toBe(
      'warning',
    );
    expect(edge('DONE', label('DUNG_HAN', 'success'))).toBe('success');
    expect(edge('DA_CHOT', label('DAY_THAY', 'neutral'))).toBe('neutral');
    expect(edge('NHAP')).toBe('nhap');
    expect(edge('NHAP', label('CHUA_CHOT_DS', 'danger'))).toBe('danger');
  });

  it('quá nhiều buổi trùng giờ thì không dùng lưới (cột sẽ hẹp tới mức không bấm được)', () => {
    const day = '2026-11-30';
    const same = ['a', 'b', 'c'].map((id) => s(id, day, '18:00', '19:30'));
    expect(gridFits([day], { [day]: same.slice(0, 2) }, 2)).toBe(true);
    expect(gridFits([day], { [day]: same }, 2)).toBe(false);
    expect(gridFits([day], { [day]: same }, 4)).toBe(true);
  });

  it('tên buổi chỉ ghi loại khi buổi không đánh số và không phải buổi chính', () => {
    const day = '2026-11-30';
    expect(cardTitle(s('a', day, '18:00', '19:30'))).toBe('Toán · L1 · Buổi 1');
    // Ô lưới tuần: mã lớp nằm ở dòng riêng.
    expect(blockTitle(s('a', day, '18:00', '19:30'))).toBe('Toán · Buổi 1');
    const extra = { type_code: 'CUNG_CO', session_type_name: 'Củng cố' };
    expect(cardTitle(s('b', day, '18:00', '19:30', extra))).toBe('Toán · L1 · Buổi 1');
    expect(cardTitle(s('c', day, '18:00', '19:30', { ...extra, session_no: null }))).toBe(
      'Toán · L1 · Củng cố',
    );
  });

  it('nhãn trạng thái, biểu tượng nhãn và chữ ngắn', () => {
    expect(statusTag('DA_CHOT')?.text).toBe('Chốt lịch');
    expect(statusTag('HUY_CO_PHI')).toBeNull();
    expect(labelIcon(label('DA_XUAT_BAO_CAO_LOP', 'neutral'))).toBe('download');
    expect(labelIcon(label('CON_THIEU', 'warning'))).toBe('warning');
    expect(shortLabel('Còn thiếu: Nhận xét 7/10')).toBe('Còn thiếu');
    expect(shortLabel('Đúng hạn')).toBe('Đúng hạn');
  });

  it('dải còn nợ việc: chỉ ghi số quá hạn khi đã tải đủ dòng', () => {
    const late = { labels: [label('QUA_HAN', 'danger')] };
    expect(debtText({ total: 0, rows: [] })).toBeNull();
    expect(debtText({ total: 2, rows: [late, {}] })).toBe('2 buổi còn nợ việc · 1 quá hạn');
    expect(debtText({ total: 1, rows: [{}] })).toBe('1 buổi còn nợ việc');
    expect(debtText({ total: 5, rows: [late] })).toBe('5 buổi còn nợ việc');
  });

  it('lưới giờ chỉ trải từ buổi sớm nhất tới buổi muộn nhất', () => {
    expect(gridHours([{ start_time: '07:30:00', end_time: '22:15:00' }])).toEqual({
      first: 7,
      last: 23,
    });
    expect(
      gridHours([
        { start_time: '19:45:00', end_time: '21:15:00' },
        { start_time: '18:00:00', end_time: '19:30:00' },
      ]),
    ).toEqual({ first: 18, last: 22 });
  });

  it('không có buổi nào thì lưới theo khung', () => {
    expect(gridHours([])).toEqual({ first: 9, last: 22 });
  });

  it('buổi trùng giờ chia làn, cụm sau không bị chia theo cụm trước', () => {
    const day = '2026-11-30';
    const placed = placeInLanes([
      s('a', day, '08:00', '09:30'),
      s('b', day, '09:00', '10:30'),
      s('c', day, '09:45', '11:00'),
      s('d', day, '13:00', '14:30'),
    ]);
    expect(placed.map((p) => [p.session.session_id, p.lane, p.lanes])).toEqual([
      ['a', 0, 2],
      ['b', 1, 2],
      ['c', 0, 2],
      ['d', 0, 1],
    ]);
  });

  it('ô ngắn vẫn giữ chiều cao tối thiểu nên buổi nối ngay sau sang làn khác', () => {
    const day = '2026-11-30';
    const placed = placeInLanes([s('a', day, '08:00', '08:30'), s('b', day, '08:45', '09:30')], 88);
    expect(placed.map((p) => p.lane)).toEqual([0, 1]);
  });
});

describe('vạch «Bây giờ» (GV2-03_lich_tuan)', () => {
  it('đổi sang giờ Việt Nam và tính phút từ đầu lưới', () => {
    expect(nowMark(new Date('2026-11-30T12:55:00Z'), 9, 22)).toEqual({
      label: '19:55',
      offset: 655,
    });
  });
  it('ngoài khoảng giờ của lưới thì không vẽ, kể cả ngay sau nửa đêm', () => {
    expect(nowMark(new Date('2026-11-30T17:00:00Z'), 9, 22)).toBeNull();
    expect(nowMark(new Date('2026-11-30T16:00:00Z'), 9, 22)).toBeNull();
  });
});
