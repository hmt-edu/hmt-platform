import { describe, expect, it } from 'vitest';
import {
  bestScrollStart,
  deadlineLabel,
  sessionStatusChip,
  fullDayText,
  columnHeadParts,
  fullDate,
  statusIcon,
  addMonths,
  blockTitle,
  cardEdge,
  cardLines,
  shortClassCode,
  shiftRange,
  monthChipFill,
  statusFill,
  statusText,
  phoneWeekMonday,
  phoneWeekPreset,
  cardTitle,
  debtText,
  gridHours,
  labelIcon,
  overlapClusters,
  shortLabel,
  statusTag,
  dayChip,
  dayTitle,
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

  it('lưới giờ đủ khung theo Cài đặt, mở rộng khi có buổi sớm hoặc muộn hơn (anh Trường 08/12)', () => {
    const frame = { first: 7, last: 22 };
    expect(gridHours([{ start_time: '18:00:00', end_time: '19:30:00' }], frame)).toEqual({
      first: 7,
      last: 22,
    });
    expect(gridHours([{ start_time: '06:30:00', end_time: '22:15:00' }], frame)).toEqual({
      first: 6,
      last: 23,
    });
    expect(gridHours([], { first: 8, last: 21 })).toEqual({ first: 8, last: 21 });
  });

  it('máy chủ chưa trả khung giờ thì dùng khung dự phòng 07:00–22:00', () => {
    expect(gridHours([])).toEqual({ first: 7, last: 22 });
  });

  it('buổi trùng giờ (dữ liệu cũ) gom một cụm xếp dọc, có dấu Trùng giờ; cụm sau tách riêng', () => {
    const day = '2026-11-30';
    const clusters = overlapClusters([
      s('a', day, '08:00', '09:30'),
      s('b', day, '09:00', '10:30'),
      s('d', day, '13:00', '14:30'),
    ]);
    expect(clusters.map((c) => [c.sessions.map((x) => x.session_id), c.overlap])).toEqual([
      [['a', 'b'], true],
      [['d'], false],
    ]);
  });

  it('ô ngắn kéo dài cho đủ chữ thì xếp chung cụm nhưng KHÔNG ghi Trùng giờ', () => {
    const day = '2026-11-30';
    const clusters = overlapClusters(
      [s('a', day, '08:00', '08:30'), s('b', day, '08:45', '09:30')],
      88,
    );
    expect(clusters).toHaveLength(1);
    expect(clusters[0]?.overlap).toBe(false);
  });

  it('khung cụm dừng ở giờ kết thúc THẬT lớn nhất, không kéo theo giờ bắt đầu + chiều cao tối thiểu', () => {
    const day = '2026-11-30';
    const clusters = overlapClusters(
      [s('a', day, '10:23', '11:53'), s('b', day, '10:41', '11:26'), s('c', day, '10:48', '11:33')],
      92,
    );
    expect(clusters).toHaveLength(1);
    expect(clusters[0]?.stop).toBe(11 * 60 + 53);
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

describe('Ô buổi trên Lịch dạy GV: bốn dòng và màu nền theo trạng thái (anh Trường 08/12)', () => {
  it('mã lớp rút gọn bỏ cơ sở và năm học; mã không theo chuẩn giữ nguyên', () => {
    expect(shortClassCode('CS5-2627-TOAN-K08-CB-A-001')).toBe('TOAN-K08-CB-A-001');
    expect(shortClassCode('CS2-2627-TOAN-K09-LR-014')).toBe('TOAN-K09-LR-014');
    expect(shortClassCode('L1')).toBe('L1');
  });
  it('bốn dòng: mã rút gọn · «16:00–17:30 · B28» · cơ sở · phòng · trạng thái', () => {
    const row = s('a', '2026-12-08', '16:00:00', '17:30:00', {
      class_code: 'CS5-2627-TOAN-K08-CB-A-001',
      session_no: 28,
      branch_name: 'CS5',
      room_name: 'P302',
      status_name: 'Chốt lịch',
    });
    expect(cardLines(row)).toEqual([
      'TOAN-K08-CB-A',
      '16:00–17:30 · B28',
      'CS5 · P302',
      'Chốt lịch',
    ]);
  });
  it('lớp không có phòng thì ghi hình thức học (Online); thiếu tên trạng thái thì dùng chữ dự phòng', () => {
    const row = s('a', '2026-12-08', '16:00:00', '17:30:00', {
      branch_name: 'CS5',
      room_name: null,
      delivery_mode_name: 'Online',
      status_code: 'DONE',
    });
    expect(cardLines(row)[2]).toBe('CS5 · Online');
    expect(cardLines(row)[3]).toBe('Hoàn thành');
  });
  it('màu nền: Nháp trắng, Chốt lịch vàng nhạt, Hoàn thành cam chữ nâu đậm, Huỷ xám', () => {
    expect(statusFill('NHAP')).toContain('bg-surface-subtle');
    expect(statusFill('DA_CHOT')).toContain('bg-warning-subtle');
    expect(statusFill('DONE')).toContain('bg-success-subtle');
    expect(statusFill('DA_CHOT', true)).toContain('bg-danger-subtle');
    expect(statusFill('HUY_CO_PHI')).toContain('bg-neutral-200');
    expect(statusFill('HUY_KHONG_PHI')).toContain('line-through');
  });
});

describe('Chat 08/12 16:08: trạng thái trên ô chỉ ghi «Huỷ»; điện thoại chọn tuần bằng ô «Ngày học»', () => {
  it('bỏ sub-stage của Huỷ; tên khác giữ nguyên', () => {
    expect(statusText({ status_code: 'HUY_KHONG_PHI', status_name: 'Huỷ · Được tạo lại' })).toBe(
      'Huỷ',
    );
    expect(statusText({ status_code: 'DA_CHOT', status_name: 'Chốt lịch' })).toBe('Chốt lịch');
  });
  it('mốc tuần của điện thoại: Tuần này, Tuần sau, Tuần trước; tuần khác thì không có mốc', () => {
    const today = '2026-12-09'; // Thứ Tư
    expect(phoneWeekMonday('week', today)).toBe('2026-12-07');
    expect(phoneWeekMonday('next-week', today)).toBe('2026-12-14');
    expect(phoneWeekMonday('last-week', today)).toBe('2026-11-30');
    expect(phoneWeekPreset('2026-12-14', today)).toBe('next-week');
    expect(phoneWeekPreset('2026-12-21', today)).toBeNull();
  });
});

describe('‹ ›, «Hôm nay» của Lịch dạy', () => {
  const today = '2026-12-10';
  it('kiểu Tuần dời bảy ngày, về tuần này thì dùng mốc «Tuần này»', () => {
    expect(shiftRange('tuan', '2026-12-07', 1, today).preset).toBe('range:2026-12-14:2026-12-20');
    expect(shiftRange('tuan', '2026-12-14', -1, today).preset).toBe('week');
  });
  it('kiểu Ngày dời một ngày, chọn đúng ngày đó', () => {
    expect(shiftRange('ngay', '2026-12-13', 1, today)).toEqual({
      preset: 'range:2026-12-14:2026-12-20',
      picked: '2026-12-14',
    });
  });
  it('kiểu Tháng dời một tháng qua cả năm; 0 là tháng này', () => {
    expect(shiftRange('thang', '2026-12-01', 1, today).preset).toBe('range:2027-01-01:2027-01-31');
    expect(shiftRange('thang', '2027-03-01', -1, today).preset).toBe('range:2027-02-01:2027-02-28');
    expect(shiftRange('thang', '2027-03-01', 0, today).preset).toBe('month');
  });
});

describe('dayTitle', () => {
  it('tuần 28/12 đến 03/01: ngày đầu tháng Một mang năm mới', () => {
    expect(dayTitle('2027-01-01')).toBe('Thứ Sáu 01/01/2027');
    expect(dayTitle('2026-12-31')).toBe('Thứ Năm 31/12/2026');
  });
});

describe('V1: mốc cuộn lưới giờ khi mở', () => {
  const at = (from: string, to: string) => ({ start_time: from, end_time: to });
  const WINDOW = 540; // allow-number: cửa sổ minh hoạ 9 giờ
  it('không có buổi: null', () => {
    expect(bestScrollStart([], WINDOW)).toBeNull();
  });
  it('một buổi sáng lẻ và năm buổi chiều: cuộn tới buổi chiều để thấy nhiều buổi nhất', () => {
    const rows = [
      at('08:00:00', '09:30:00'),
      ...Array.from({ length: 5 }, () => at('18:00:00', '19:30:00')),
    ];
    expect(bestScrollStart(rows, WINDOW)).toBe(18 * 60); // allow-number: 18:00 tính ra phút
  });
  it('hoà số buổi: lấy mốc sớm nhất', () => {
    expect(bestScrollStart([at('08:00:00', '09:00:00'), at('20:00:00', '21:00:00')], 60)).toBe(
      8 * 60, // allow-number: 08:00 tính ra phút
    );
  });
});

describe('columnHeadParts', () => {
  it('đầu cột tuần hai dòng: «Thứ 2» và «07/12»; chủ nhật ghi «CN»', () => {
    expect(columnHeadParts('2026-12-07')).toEqual({ weekday: 'Thứ 2', date: '07/12' });
    expect(columnHeadParts('2026-12-13')).toEqual({ weekday: 'CN', date: '13/12' });
  });
});

describe('S02a Tuần (artifact): thẻ buổi', () => {
  it('mã lớp bỏ đuôi -001; không ghi Offline khi không có phòng, vẫn ghi Online', () => {
    const base = { class_code: 'CS5-2627-TOAN-K08-CB-A-001', branch_name: 'CS5', room_name: null };
    const off = s('a', '2026-12-08', '16:00:00', '17:30:00', {
      ...base,
      delivery_mode_code: 'OFFLINE',
      delivery_mode_name: 'Offline',
    });
    expect(cardLines(off)[0]).toBe('TOAN-K08-CB-A');
    expect(cardLines(off)[2]).toBe('CS5');
    const on = s('a', '2026-12-08', '16:00:00', '17:30:00', {
      ...base,
      delivery_mode_code: 'ONLINE',
      delivery_mode_name: 'Online',
    });
    expect(cardLines(on)[2]).toBe('CS5 · Online');
  });
  it('biểu tượng trạng thái: Nháp ≡, Chốt lịch đồng hồ, Quá hạn cảnh báo, Hoàn thành tích', () => {
    expect(statusIcon('NHAP', false)).toBe('viewList');
    expect(statusIcon('DA_CHOT', false)).toBe('clock');
    expect(statusIcon('DA_CHOT', true)).toBe('alert');
    expect(statusIcon('DONE', false)).toBe('check');
  });
});

describe('S02 Tháng (artifact): ô buổi không có vạch trái', () => {
  it('monthChipFill giữ màu nền theo trạng thái nhưng bỏ vạch trái', () => {
    for (const code of ['DA_CHOT', 'DONE']) {
      const fill = monthChipFill(code);
      expect(fill).not.toContain('border-l');
      expect(fill).toContain(statusFill(code).split(' ')[0]);
    }
    expect(monthChipFill('DA_CHOT', true)).toContain('bg-danger-subtle');
    expect(monthChipFill('NHAP')).toBe(statusFill('NHAP'));
  });
});

describe('S02 Tháng (artifact): ô buổi không có vạch trái', () => {
  it('monthChipFill giữ màu nền theo trạng thái nhưng bỏ vạch trái', () => {
    for (const code of ['DA_CHOT', 'DONE']) {
      const fill = monthChipFill(code);
      expect(fill).not.toContain('border-l');
      expect(fill).toContain(statusFill(code).split(' ')[0]);
    }
    expect(monthChipFill('DA_CHOT', true)).toContain('bg-danger-subtle');
    expect(monthChipFill('NHAP')).toBe(statusFill('NHAP'));
  });
});

describe('GV11 tab Buổi học', () => {
  it('ngày đủ «Thứ 7, 19/12/2026»', () => {
    expect(fullDayText('2026-12-19')).toBe('Thứ 7, 19/12/2026');
  });
  it('nhãn giờ trễ: số tròn không thập phân, lẻ dùng dấu phẩy, kèm chữ giờ', () => {
    expect(deadlineLabel('Trễ hạn 287.1h')).toBe('Trễ hạn 287,1 giờ');
    expect(deadlineLabel('Trễ hạn 287.0h')).toBe('Trễ hạn 287 giờ');
    expect(deadlineLabel('Trễ hạn 53.09h')).toBe('Trễ hạn 53,1 giờ');
    expect(deadlineLabel('Đúng hạn')).toBe('Đúng hạn');
  });
});

describe('S02b Danh sách (artifact): ngày đủ năm', () => {
  it('fullDate ghi dd/mm/yyyy', () => {
    expect(fullDate('2026-12-17')).toBe('17/12/2026');
    expect(fullDate('2026-01-05')).toBe('05/01/2026');
  });
});

describe('GV11 chip trạng thái buổi (Chat chốt 15/12)', () => {
  const late = { code: 'TRE_HAN', text: 'Trễ hạn 287.1h', tone: 'danger' };
  it('Hoàn thành đúng hạn hoặc chưa có dấu: «Hoàn thành» xanh', () => {
    expect(sessionStatusChip('DONE', null)).toEqual({ text: 'Hoàn thành', tone: 'success' });
    expect(
      sessionStatusChip('DONE', { code: 'DUNG_HAN', text: 'Đúng hạn', tone: 'success' })?.text,
    ).toBe('Hoàn thành');
  });
  it('Hoàn thành mà trễ hạn: «Hoàn tất trễ hạn» vàng, không kèm số giờ', () => {
    expect(sessionStatusChip('DONE', late)).toEqual({ text: 'Hoàn tất trễ hạn', tone: 'warning' });
  });
  it('Buổi chưa hoàn tất mà có nhãn trễ: giữ «Trễ hạn n giờ» (số nguyên không thập phân)', () => {
    expect(sessionStatusChip('DA_CHOT', late)?.text).toBe('Trễ hạn 287,1 giờ');
    expect(sessionStatusChip('DA_CHOT', null)?.text).toBe('Chốt lịch');
  });
});
