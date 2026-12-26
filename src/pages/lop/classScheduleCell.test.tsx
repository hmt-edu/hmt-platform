// Soi UX Đào tạo dòng 14 (khung SOI2_LOP01_ds_thu_gon, _ds_re_chuot, _ds_mot_khung): cột Thứ và Giờ học ở danh sách Lớp.
// Trước khi sửa: lớp có 7 khung giờ làm dòng cao 7 hàng (mỗi khung một hàng, không giới hạn); cột Giáo viên rộng, không cắt.
// Sau khi sửa: tối đa 2 hàng, hai cột thẳng hàng; hơn 2 khung thì «+N» ở hàng 2 cột Giờ học, rê hoặc Tab tới ô thấy đủ khung.
import { act, fireEvent, render, screen } from '@testing-library/react';
import type { ReactNode } from 'react';
import { describe, expect, it } from 'vitest';
import { buildClassConfig, SLOT_LINES_SHOWN, slotFullText } from './classConfig';
import type { ClassRow } from './classTypes';

const config = buildClassConfig({
  branches: [],
  subjects: [],
  grades: [],
  types: [],
  statuses: [],
});
const col = (key: string) => {
  const c = config.columns.find((x) => x.key === key);
  if (!c) throw new Error(`thiếu cột ${key}`);
  return c;
};
const slot = (weekday: number, start: string, end: string, room: string | null = null) => ({
  weekday,
  start_time: `${start}:00`,
  end_time: `${end}:00`,
  teacher_name: 'GV Toán',
  room_name: room,
});
const row = (schedule: ClassRow['schedule'], extra: Partial<ClassRow> = {}) =>
  ({
    schedule,
    status_code: 'DA_DUYET',
    teacher_names: 'Trần Văn Bình',
    planned_teacher_name: null,
    ...extra,
  }) as unknown as ClassRow;
const cell = (node: ReactNode) => render(<>{node}</>).container;
const lines = (el: HTMLElement) =>
  [...el.querySelectorAll('span.h-\\[22px\\].gap-1\\.5')].map((x) => x.textContent ?? '');

// Lớp Toán 9 bảy khung, đưa vào lộn thứ tự: T7, CN, T2 hai ca, T4…
const seven = [
  slot(6, '08:00', '09:30'),
  slot(7, '08:00', '09:30'),
  slot(1, '19:00', '20:30'),
  slot(1, '17:30', '19:00', 'P201'),
  slot(3, '19:00', '20:30'),
  slot(4, '17:30', '19:00'),
  slot(5, '19:00', '20:30'),
];

describe('LOP-01 ô Thứ, Giờ học thu gọn (dòng 14)', () => {
  it('lớp 7 khung: mỗi cột đúng 2 hàng, xếp T2 → CN rồi theo giờ; «+5» ở hàng 2 cột Giờ học', () => {
    expect(SLOT_LINES_SHOWN).toBe(2);
    const day = cell(col('weekday').render(row(seven)));
    const time = cell(col('time').render(row(seven)));
    expect(lines(day)).toEqual(['Thứ 2', 'Thứ 2']);
    expect(lines(time)).toEqual(['17:30–19:00', '19:00–20:30+5']);
    // Cột Thứ không có nhãn +N, hai cột cùng số hàng nên thẳng hàng.
    expect(day.textContent).not.toContain('+');
  });

  it('lớp có hai ca cùng một thứ: mỗi ca một hàng', () => {
    const two = [slot(2, '19:00', '20:30'), slot(2, '17:30', '19:00')];
    expect(lines(cell(col('weekday').render(row(two))))).toEqual(['Thứ 3', 'Thứ 3']);
    expect(lines(cell(col('time').render(row(two))))).toEqual(['17:30–19:00', '19:00–20:30']);
  });

  it('lớp một khung, hai khung: không có «+N», ô không nhận Tab', () => {
    const one = cell(col('time').render(row([slot(2, '18:30', '20:00')])));
    expect(lines(one)).toEqual(['18:30–20:00']);
    expect(one.querySelector('[tabindex]')).toBeNull();
    const two = cell(
      col('time').render(row([slot(1, '19:00', '20:30'), slot(4, '19:00', '20:30')])),
    );
    expect(two.textContent).not.toContain('+');
  });

  it('lớp không có lịch (chưa duyệt): để trống, không vỡ hàng', () => {
    const r = row([], { status_code: 'NHAP' });
    expect(cell(col('weekday').render(r)).textContent).toBe('');
    expect(cell(col('time').render(r)).textContent).toBe('');
  });

  it('ô Giờ học nhận Tab, có tên đủ khung cho trình đọc màn hình; đưa phím tới thì hiện đủ 7 khung', async () => {
    render(<>{col('time').render(row(seven))}</>);
    const trigger = screen.getByLabelText(/Lịch học đủ 7 khung/);
    // Không mang vai «nút»: trình đọc màn hình không báo nút mà bấm không ra gì (soát chéo Code B 18:20).
    expect(trigger.getAttribute('role')).toBeNull();
    expect(screen.queryByRole('button')).toBeNull();
    expect(trigger.getAttribute('tabindex')).toBe('0');
    expect(trigger.getAttribute('aria-label')).toContain('Chủ nhật 08:00–09:30');
    act(() => {
      fireEvent.focus(trigger);
    });
    const tip = await screen.findAllByText('Thứ 6 19:00–20:30');
    expect(tip.length).toBeGreaterThan(0);
  });

  it('cột Thứ chỉ một điểm dừng bàn phím mỗi lớp (ở cột Giờ học)', () => {
    const day = cell(col('weekday').render(row(seven)));
    expect(day.querySelector('[tabindex]')).toBeNull();
  });

  it('chú thích nổi của cột Phòng có cả phòng', () => {
    expect(slotFullText({ day: 'Thứ 2', time: '17:30–19:00', room: 'P201' }, true)).toBe(
      'Thứ 2 17:30–19:00 · P201',
    );
    expect(slotFullText({ day: 'Thứ 2', time: '17:30–19:00', room: '\u00a0' }, true)).toBe(
      'Thứ 2 17:30–19:00',
    );
  });

  it('cột Giáo viên hẹp, cắt «…», rê chuột thấy đủ tên', () => {
    const el = cell(col('teacher').render(row(seven)));
    const name = el.querySelector('span.truncate');
    expect(name?.getAttribute('title')).toBe('Trần Văn Bình');
    expect(name?.className).toContain('max-w-[116px]');
  });
});
