// Soi UX Bán hàng BH-L3 (dòng 7, mig 984): hộp chọn ưu đãi hiện «Điều kiện: …» Admin ghi; để trống thì không hiện gì.
import { render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';

vi.mock('../../lib/db', async (orig) => ({
  ...(await orig<typeof import('../../lib/db')>()),
  rpc: vi.fn(() => new Promise(() => undefined)),
  useDb: () => ({}),
}));

import { QuotePolicyDialog } from './QuotePolicyDialog';
import type { DiscountPolicy } from './useQuoteData';

const policy = (id: string, name: string, condition_note: string | null): DiscountPolicy => ({
  id,
  code: id,
  name,
  kind: 'PERCENT',
  max_value: 5,
  fixed_value: true,
  requires_approval: false,
  package_type_codes: [],
  condition_note,
});

describe('điều kiện áp dụng ở hộp chọn ưu đãi', () => {
  it('có chữ thì hiện dưới tên, không có thì không hiện', () => {
    render(
      <QuotePolicyDialog
        open
        onOpenChange={() => undefined}
        policies={[
          policy('p1', 'Ưu đãi giả anh chị em', 'Cơ hội có từ hai em cùng học'),
          policy('p2', 'Ưu đãi giả khác', null),
        ]}
        selected={[]}
        // Props hộp ưu đãi theo #1688 (tổng xem trước từ máy chủ); row undefined nên không gọi xem trước.
        opportunityId="co-hoi-gia"
        row={undefined}
        cap={null}
        onApply={() => undefined}
      />,
    );
    expect(screen.getByText('Điều kiện: Cơ hội có từ hai em cùng học')).toBeTruthy();
    expect(screen.getAllByText(/^Điều kiện:/)).toHaveLength(1);
  });
});
