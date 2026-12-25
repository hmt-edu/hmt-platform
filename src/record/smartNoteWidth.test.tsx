import { render, screen } from '@testing-library/react';
import { expect, it } from 'vitest';
import { SmartButtons, type SmartItem } from './Detail';

const item = (key: string, note?: string): SmartItem => ({
  key,
  label: `Nhãn ${key}`,
  icon: 'file',
  count: 0,
  ...(note ? { note } : {}),
  onOpen: () => undefined,
});

it('ô có dòng phụ chiếm hai cột, chữ không bị cắt (Tester 24/12, Buổi học)', () => {
  render(
    <SmartButtons items={[item('a'), item('b', 'Báo cáo lớp: chưa xuất · hạn 01/12 09:15')]} />,
  );
  const cells = screen.getAllByRole('listitem');
  expect(cells[0]?.className).not.toContain('col-span-2');
  expect(cells[1]?.className).toContain('col-span-2');
});

// Soát khổ 1280 (Chat 11:52 25/12): lưới chia 6 cột theo màn làm ô ~97px trong cột trái hồ sơ, nhãn «Lịch hẹn» gãy hai dòng.
it('lưới thẻ đếm chia cột theo bề rộng khung (ô tối thiểu 8,5rem), không theo khổ màn', () => {
  render(<SmartButtons items={[item('a'), item('b')]} />);
  const list = screen.getByRole('list', { name: 'Bản ghi liên quan' });
  expect(list.className).toContain('grid-cols-[repeat(auto-fill,minmax(8.5rem,1fr))]');
  expect(list.className).not.toContain('xl:grid-cols-6');
});
