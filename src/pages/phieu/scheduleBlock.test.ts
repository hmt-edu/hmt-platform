import { describe, expect, it } from 'vitest';
import { scheduleRows } from './scheduleBlock';

const fmt = (iso: string) => iso.split('-').reverse().join('/');
const sessions = [
  {
    id: 's1',
    class_code: 'LOP1',
    session_no: 3,
    date: '2027-01-05',
    start: '18:00:00',
    end: '19:30:00',
  },
];
const classes = new Map([['c1', 'LOP1']]);

describe('Khối nội dung phiếu Đổi lịch trên màn phiếu', () => {
  it('Dời một buổi: ghi buổi cần dời và ngày giờ mới', () => {
    expect(
      scheduleRows(
        {
          action: 'DOI_BUOI',
          session_id: 's1',
          date: '2027-01-08',
          start: '19:00:00',
          end: '20:30:00',
        },
        sessions,
        classes,
        fmt,
      ),
    ).toEqual([
      { label: 'Hành động', value: 'Dời một buổi' },
      { label: 'Buổi cần dời', value: 'LOP1 · Buổi 3 · 05/01/2027 18:00–19:30' },
      { label: 'Ngày giờ mới', value: '08/01/2027 19:00–20:30' },
    ]);
  });
  it('Xin học bù: ghi lớp và ngày giờ học bù', () => {
    expect(
      scheduleRows(
        { action: 'HOC_BU', class_id: 'c1', date: '2027-01-09', start: '08:00', end: '09:30' },
        sessions,
        classes,
        fmt,
      ),
    ).toEqual([
      { label: 'Hành động', value: 'Xin học bù' },
      { label: 'Lớp học bù', value: 'LOP1' },
      { label: 'Ngày giờ học bù', value: '09/01/2027 08:00–09:30' },
    ]);
  });
  it('Đổi ca cố định: chỉ có hành động (phiếu chỉ ghi nhận)', () => {
    expect(scheduleRows({ action: 'DOI_CA' }, sessions, classes, fmt)).toEqual([
      { label: 'Hành động', value: 'Đổi ca cố định' },
    ]);
  });
  it('không đọc được buổi: bỏ dòng buổi, vẫn ghi ngày giờ mới, không ghi trống', () => {
    const rows = scheduleRows(
      { action: 'DOI_BUOI', session_id: 'khac', date: '2027-01-08', start: '19:00', end: '20:30' },
      [],
      classes,
      fmt,
    );
    expect(rows.map((r) => r.label)).toEqual(['Hành động', 'Ngày giờ mới']);
  });
});
