// Lô C4 Soi UX 22/12 (HMT-13, UX-G02): nút bị chặn theo trạng thái bấm được, bàn phím tới được, bấm thì hộp nêu lý do.
// Tái hiện lỗi: trước đây nút «Tạo cơ hội» ở lead C1 khoá cứng, lý do chỉ nằm trong title nên bấm không ra gì.
import { cleanup, fireEvent, render, screen } from '@testing-library/react';
import { afterEach, expect, it, vi } from 'vitest';
import { BlockedButton } from './BlockedButton';

afterEach(cleanup);

it('nút bị chặn không khoá cứng, không giấu lý do trong title, bàn phím tới được', () => {
  render(
    <BlockedButton dialogTitle="Chưa tạo được cơ hội" reasons={[{ text: 'Lead cần ở C4C.' }]}>
      Tạo cơ hội
    </BlockedButton>,
  );
  const button = screen.getByRole('button', { name: 'Tạo cơ hội' });
  expect(button).not.toHaveProperty('disabled', true);
  expect(button.getAttribute('aria-disabled')).toBeNull();
  expect(button.getAttribute('data-blocked')).toBe('true');
  expect(button.getAttribute('title')).toBeNull();
  button.focus();
  expect(document.activeElement).toBe(button);
});

it('bấm thì hộp nêu từng lý do; nút đi tới chỗ sửa đóng hộp rồi chạy', () => {
  const onGo = vi.fn();
  render(
    <BlockedButton
      dialogTitle="Chưa tạo được cơ hội"
      reasons={[{ text: 'Lead cần ở C4C.', goLabel: 'Chuyển sang C4C', onGo }]}
    >
      Tạo cơ hội
    </BlockedButton>,
  );
  fireEvent.click(screen.getByRole('button', { name: 'Tạo cơ hội' }));
  expect(screen.getByText('Chưa tạo được cơ hội')).toBeTruthy();
  expect(screen.getByText('Lead cần ở C4C.')).toBeTruthy();
  fireEvent.click(screen.getByRole('button', { name: 'Chuyển sang C4C' }));
  expect(onGo).toHaveBeenCalledTimes(1);
  expect(screen.queryByText('Lead cần ở C4C.')).toBeNull();
});

// Lỗi CI #1634: axe báo tương phản 3,31 (chữ màu nút khoá trên nền xám) vì nút bấm được không được miễn như nút khoá.
it('chữ nút bị chặn dùng màu xám đậm đủ tương phản, không dùng màu chữ nút khoá', () => {
  render(
    <BlockedButton dialogTitle="Chưa làm được" reasons={[{ text: 'Lý do.' }]}>
      Báo giá tái tục
    </BlockedButton>,
  );
  const cls = screen.getByRole('button', { name: 'Báo giá tái tục' }).className;
  expect(cls).toContain('text-fg-muted');
  expect(cls).not.toContain('text-fg-disabled');
});
