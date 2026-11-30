import { describe, expect, it } from 'vitest';
import { todoRows } from './homeTodoLogic';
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
  it('buổi đã hết giờ còn thiếu nhận xét: một dòng, mở thẳng buổi', () => {
    const rows = todoRows([session({})], NOW);
    expect(rows.map((r) => [r.title, r.count, r.to])).toEqual([
      ['Còn thiếu nhận xét', 1, '/gv/buoi/a'],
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

  it('nhiều buổi Done chưa xuất báo cáo lớp: mở Lịch dạy đã lọc sẵn', () => {
    const done = (id: string) =>
      session({ session_id: id, status_code: 'DONE', labels: [label('CHUA_GUI_PH')] });
    expect(todoRows([done('a'), done('b')], NOW)).toMatchObject([
      { title: 'Chưa xuất báo cáo lớp', count: 2, to: '/gv/lich?kieu=ds&goc=chua_xuat' },
    ]);
  });
});
