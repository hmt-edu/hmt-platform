// Soi UX CSKH dòng 23 (khung SOI2_TT02_chi_tiet): dải L1–L8 phiếu tái tục cắt chữ «L2 Tổng …», «L3 Chưa l…»: phải rê, phải đoán.
// Rút gọn: bước hiện tại và bước kế ghi đủ «mã + tên»; bước khác chỉ mã, rê chuột (title) và trình đọc màn hình vẫn có đủ tên.
import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { StageBar } from './Stage';

const steps = [
  { code: 'L1', label: 'Chờ tái tục' },
  { code: 'L2', label: 'Đã liên hệ' },
  { code: 'L3', label: 'Đang tư vấn' },
  { code: 'L4', label: 'Đang cân nhắc' },
  { code: 'L5', label: 'Không tái tục' },
];

describe('StageBar rút gọn (abbreviate)', () => {
  it('chỉ bước hiện tại và bước kế hiện tên; bước khác chỉ mã, đủ tên khi rê và trong nhãn đọc', () => {
    render(<StageBar steps={steps} current="L3" abbreviate />);
    const step = (code: string) => screen.getByRole('button', { name: new RegExp(`^${code}`) });
    // Đủ tên ở nhãn đọc mọi bước (e2e và trình đọc màn hình tìm theo «L5 Không tái tục»).
    expect(step('L5').textContent).toBe('L5Không tái tục');
    expect(step('L5').getAttribute('title')).toBe('L5 Không tái tục');
    expect(step('L1').getAttribute('title')).toBe('L1 Chờ tái tục');
    // Tên hiện ra (không sr-only) chỉ ở L3 (hiện tại) và L4 (kế).
    const visible = (code: string) =>
      !step(code).querySelector('span:last-child')?.classList.contains('sr-only');
    expect(['L1', 'L2', 'L3', 'L4', 'L5'].filter(visible)).toEqual(['L3', 'L4']);
  });

  it('không bật rút gọn thì mọi bước hiện tên như cũ', () => {
    render(<StageBar steps={steps} current="L3" />);
    const spans = screen
      .getAllByRole('button')
      .map((b) => b.querySelector('span:last-child')?.classList.contains('sr-only'));
    expect(spans.every((x) => !x)).toBe(true);
  });

  // Kiểm staging 19:05 23/12: phiếu Không tái tục (nhánh đóng, không có trong dải) hiện đủ tên mọi bước, dải tràn ngang.
  it('bản ghi ở nhánh đóng ngoài dải: chỉ bước đầu hiện tên', () => {
    render(<StageBar steps={steps.slice(0, 4)} current="L5" abbreviate />);
    const visible = screen
      .getAllByRole('button')
      .filter((b) => !b.querySelector('span:last-child')?.classList.contains('sr-only'))
      .map((b) => b.getAttribute('title'));
    expect(visible).toEqual(['L1 Chờ tái tục']);
  });

  it('co vừa khung có mã: điện thoại bước chưa chọn chỉ ghi mã, tên vào nhãn đọc (soát 390, Chat 21:00)', () => {
    render(<StageBar steps={steps} current="L3" fit showCode />);
    const step = (code: string) => screen.getByRole('button', { name: new RegExp(`^${code}`) });
    expect(step('L1').querySelector('span:last-child')?.className).toContain('max-sm:sr-only');
    expect(step('L3').querySelector('span:last-child')?.className).not.toContain('max-sm:sr-only');
    expect(step('L1').getAttribute('title')).toBe('Chờ tái tục');
  });
});
