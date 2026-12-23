// Soi UX KH-02 d6 (Code F 10:11 23/12): Kênh, Kết quả có «*» vẽ bằng Field (đỏ), còn Nội dung ghi «*» trong chữ nhãn: hai kiểu.
// Nay mọi ô bắt buộc đều qua Field: nhãn không chứa «*», ô có aria-required.
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';

vi.mock('../../lib/db', () => {
  const chain = {
    schema: () => chain,
    from: () => chain,
    select: () => chain,
    in: () => chain,
    eq: () => chain,
    order: () => Promise.resolve({ data: [], error: null }),
  };
  return {
    useDb: () => chain,
    rpc: vi.fn(),
    errorOf: (e: unknown) => ({ message: String(e) }),
    toHmtError: (e: unknown) => e,
  };
});

import { LogContactDialog } from './LogContactDialog';

describe('hộp Ghi nhận liên hệ: dấu bắt buộc một kiểu', () => {
  it('Kênh, Kết quả, Nội dung đều bắt buộc qua Field, nhãn không ghi «*» trong chữ', () => {
    render(
      <QueryClientProvider client={new QueryClient()}>
        <LogContactDialog
          entityType="parent"
          entityId="p1"
          onClose={() => {}}
          onSaved={() => Promise.resolve()}
        />
      </QueryClientProvider>,
    );
    for (const name of ['Kênh', 'Kết quả', 'Nội dung']) {
      const label = screen.getByText(name, { selector: 'label' });
      expect(label.textContent).toBe(name);
      expect(label.className).toContain("after:content-['_*']");
    }
    expect(screen.getByText('Hẹn lần sau (không bắt buộc)', { selector: 'label' })).toBeTruthy();
  });
});
