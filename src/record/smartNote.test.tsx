import { render, screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { SmartButtons } from './Detail';

describe('SmartButtons: dòng phụ không bị cắt (Soi UX Đào tạo 54, tester 24/12)', () => {
  it('dòng phụ dài hiện đủ chữ, không line-clamp', () => {
    const note = 'Báo cáo lớp: chưa xuất · hạn 01/12 09:15';
    render(
      <SmartButtons
        items={[
          { key: 'r', label: 'Phiếu từng em', icon: 'file', count: 2, note, onOpen: () => {} },
        ]}
      />,
    );
    const el = screen.getByText(note);
    expect(el.className).not.toMatch(/line-clamp/);
    expect(el.getAttribute('title')).toBe(note);
  });
});
