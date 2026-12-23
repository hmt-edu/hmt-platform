// Soi UX Bán hàng BH-L5 (dòng 18): duyệt kế toán xong, ô «Ghi danh» của phiếu thu vẫn «0» tới khi mở đơn.
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { renderHook } from '@testing-library/react';
import type { ReactNode } from 'react';
import { describe, expect, it } from 'vitest';
import { useRefreshReceipt } from './useReceiptData';

describe('làm mới sau thao tác trên phiếu thu', () => {
  it('làm mới cả ô đếm ghi danh của đơn', async () => {
    const client = new QueryClient();
    client.setQueryData(['order-enrollments', 'don-gia-1'], { rows: [], total: 0 });
    client.setQueryData(['order-enrollments', 'don-khac'], { rows: [], total: 0 });
    const wrapper = ({ children }: { children: ReactNode }) => (
      <QueryClientProvider client={client}>{children}</QueryClientProvider>
    );
    const { result } = renderHook(() => useRefreshReceipt('pt-gia-1', 'don-gia-1'), { wrapper });
    await result.current();
    expect(client.getQueryState(['order-enrollments', 'don-gia-1'])?.isInvalidated).toBe(true);
    expect(client.getQueryState(['order-enrollments', 'don-khac'])?.isInvalidated).toBe(false);
  });
});
