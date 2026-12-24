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

it('ô có dòng phụ chiếm hai cột ở màn rộng, chữ không bị cắt (Tester 24/12, Buổi học)', () => {
  render(
    <SmartButtons items={[item('a'), item('b', 'Báo cáo lớp: chưa xuất · hạn 01/12 09:15')]} />,
  );
  const cells = screen.getAllByRole('listitem');
  expect(cells[0]?.className).not.toContain('xl:col-span-2');
  expect(cells[1]?.className).toContain('xl:col-span-2');
});
