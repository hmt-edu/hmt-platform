import { describe, expect, it } from 'vitest';
import {
  contentReminder,
  needsContent,
  todoLeftover,
  todoRows,
  todoSummary,
} from './homeTodoLogic';
import type { MySession } from './todayLogic';

const NOW = new Date('2026-11-30T20:00:00+07:00');

const session = (over: Partial<MySession>): MySession => ({
  session_id: 'a',
  class_id: 'c',
  class_code: 'T09',
  subject_name: 'Toán',
  session_no: 20,
  session_date: '2026-11-30',
  start_time: '18:00:00',
  end_time: '19:30:00',
  type_code: 'CHINH',
  status_code: 'DA_CHOT',
  my_role: 'GIAO_VIEN',
  has_content: true,
  deadline_at: '2026-12-01T03:30:00+07:00',
  pending_reason: null,
  labels: [],
  progress: { attendance_done: 10, attendance_total: 10, review_done: 7, review_total: 10 },
  ...over,
});
const label = (code: string) => ({ code, text: code, tone: 'warning' as const });

describe('todoRows (GV2-04 «Việc cần làm»)', () => {
  it('«BTVN buổi trước cần chấm» đếm số BÀI còn phải chấm, không đếm số buổi (Chat 23:24 15/12, artifact S01)', () => {
    const hw = (id: string, done: number, total: number) =>
      session({
        session_id: id,
        progress: {
          attendance_done: 10,
          attendance_total: 10,
          review_done: 10,
          review_total: 10,
          homework_state: 'CAN_CHAM',
          homework_done: done,
          homework_total: total,
        },
      });
    const rows = todoRows([hw('a', 4, 10), hw('b', 7, 10)], NOW);
    expect(rows.map((r) => [r.title, r.count])).toEqual([['BTVN buổi trước cần chấm', 9]]);
  });

  it('buổi đã hết giờ còn thiếu nhận xét: một dòng, mở thẳng buổi', () => {
    const rows = todoRows([session({})], NOW);
    expect(rows.map((r) => [r.title, r.count, r.to])).toEqual([
      ['Nhận xét học sinh cần bổ sung', 1, '/gv/buoi/a'],
    ]);
    expect(rows[0]!.parts[0]).toContain('(3 em)');
  });

  it('R-V2-37: buổi quá hạn không vào dòng nào', () => {
    const late = session({ deadline_at: '2026-11-30T19:00:00+07:00' });
    const labelled = session({ session_id: 'b', labels: [label('QUA_HAN'), label('CHUA_GUI_PH')] });
    expect(todoRows([late, labelled], NOW)).toEqual([]);
  });

  it('buổi chưa tới giờ không đòi việc; đang học thì đòi điểm danh, chưa đòi nhận xét', () => {
    const progress = { attendance_done: 5, attendance_total: 8, review_done: 0, review_total: 5 };
    expect(
      todoRows([session({ start_time: '21:00:00', end_time: '22:00:00', progress })], NOW),
    ).toEqual([]);
    const running = session({ start_time: '19:45:00', end_time: '21:15:00', progress });
    expect(todoRows([running], NOW).map((r) => r.title)).toEqual(['Điểm danh chưa xong']);
  });

  it('nhiều buổi Hoàn thành chưa xuất báo cáo lớp: mở Lịch dạy đã lọc sẵn', () => {
    const done = (id: string) =>
      session({ session_id: id, status_code: 'DONE', labels: [label('CHUA_GUI_PH')] });
    expect(todoRows([done('a'), done('b')], NOW)).toMatchObject([
      { title: 'Chưa xuất báo cáo lớp', count: 2, to: '/gv/lich?kieu=ds&goc=chua_xuat' },
    ]);
  });
});

describe('todoSummary', () => {
  const parts = ['A', 'B', 'C', 'D'];
  it('báo cáo lớp nhiều buổi: nêu hai buổi rồi «+n buổi»', () => {
    expect(todoSummary({ key: 'class-report', parts })).toBe('A · B · +2 buổi');
    expect(todoSummary({ key: 'class-report', parts: ['A', 'B'] })).toBe('A · B');
  });
  it('việc khác giữ đủ tên', () => {
    expect(todoSummary({ key: 'review', parts })).toBe('A · B · C · D');
  });
});

describe('todoLeftover (chỉ ghi «Đã xong hết việc» khi hết việc thật)', () => {
  const nothing = { total: 0, rows: [] };
  const late = session({ deadline_at: '2026-11-30T19:00:00+07:00' });

  it('không còn buổi nợ, không còn việc quá hạn: hết việc thật', () => {
    const done = session({ status_code: 'DONE', progress: {} });
    expect(todoLeftover([done], nothing, NOW)).toBeNull();
  });

  it('chỉ còn buổi quá hạn: không được coi là xong, dẫn sang «Việc còn nợ»', () => {
    expect(todoRows([late], NOW)).toEqual([]);
    expect(todoLeftover([late], { total: 1, rows: [late] }, NOW)).toMatchObject({
      title: 'Còn việc quá hạn',
      to: '/gv/lich?kieu=ds&goc=no',
    });
  });

  it('buổi quá hạn cũ hơn cửa sổ hai tuần vẫn được tính', () => {
    expect(todoLeftover([], { total: 1, rows: [late] }, NOW)?.title).toBe('Còn việc quá hạn');
  });

  it('buổi Hoàn thành quá hạn còn thiếu báo cáo lớp: mở thẳng buổi', () => {
    const report = session({
      status_code: 'DONE',
      progress: {},
      labels: [label('QUA_HAN'), label('CHUA_GUI_PH')],
    });
    expect(todoLeftover([report], nothing, NOW)).toMatchObject({
      title: 'Còn việc quá hạn',
      to: '/gv/buoi/a',
    });
  });

  it('buổi còn trong hạn nhưng chưa Hoàn thành: không ghi quá hạn, cũng không ghi xong', () => {
    const open = session({ progress: {} });
    expect(todoLeftover([open], { total: 1, rows: [open] }, NOW)?.title).toBe(
      'Còn buổi chưa hoàn tất',
    );
  });
});

describe('Banner «Hoàn tất buổi» (Gói 2, R-GIO-06)', () => {
  const TODAY = '2026-11-30';
  const missing = (over: Partial<MySession> = {}) => session({ has_content: false, ...over });

  it('buổi thường đã hết giờ, điểm danh đủ, chưa có nội dung: nhắc', () => {
    expect(needsContent(missing(), NOW)).toBe(true);
  });

  it('không nhắc: đã có nội dung, chưa hết giờ, điểm danh chưa đủ, buổi kiểm tra, trợ giảng, Hoàn thành, Huỷ, quá hạn', () => {
    const progress = { attendance_done: 10, attendance_total: 10 };
    const cases: Partial<MySession>[] = [
      { has_content: true },
      { start_time: '19:00:00', end_time: '20:30:00' },
      { progress: { attendance_done: 9, attendance_total: 10 } },
      { progress: { attendance_done: 0, attendance_total: 0 } },
      { progress: null },
      { progress: { ...progress, is_exam: true } },
      { my_role: 'TRO_GIANG' },
      { status_code: 'DONE' },
      { status_code: 'HUY_KHONG_TINH_PHI' },
      { deadline_at: '2026-11-30T19:45:00+07:00' },
      { labels: [label('QUA_HAN')] },
    ];
    for (const over of cases) expect(needsContent(missing(over), NOW)).toBe(false);
  });

  it('một buổi: câu đủ tên buổi, thứ, ngày, hạn; nút mở màn nội dung', () => {
    expect(contentReminder([missing()], NOW, TODAY)).toEqual({
      title: null,
      text:
        'Toán · T09 · Buổi 20 · T2 30/11 đã điểm danh xong nhưng chưa có nội dung buổi ' +
        'nên chưa tự hoàn tất được, hạn 01/12 03:30.',
      action: 'Nhập nội dung buổi',
      to: '/gv/buoi/a/noi-dung',
    });
    expect(contentReminder([session({})], NOW, TODAY)).toBeNull();
  });

  it('nhiều buổi: nêu hai buổi rồi «+n buổi», nút mở Lịch dạy Danh sách', () => {
    const rows = [
      missing(),
      missing({ session_id: 'b', session_no: 19, session_date: '2026-11-27' }),
      missing({ session_id: 'c', session_no: 18, session_date: '2026-11-26' }),
    ];
    expect(contentReminder(rows, NOW, TODAY)).toEqual({
      title: '3 buổi đã điểm danh xong nhưng chưa có nội dung buổi.',
      text: 'Toán · T09 · Buổi 20 · T2 30/11 · Toán · T09 · Buổi 19 · T6 27/11 · +1 buổi',
      action: 'Xem các buổi',
      to: '/gv/lich?kieu=ds&goc=no',
    });
  });
});
