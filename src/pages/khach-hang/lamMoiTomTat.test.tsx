// Soi UX 22/12 (KH-L1 dòng 5): ghi nhận liên hệ xong, bấm làm mới hồ sơ phụ huynh vẫn «Chưa liên hệ» vì thẻ tóm tắt
// đầu hồ sơ không nằm trong các khoá được làm mới.
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { renderHook } from '@testing-library/react';
import type { ReactNode } from 'react';
import { describe, expect, it } from 'vitest';
import { recordSummaryKey } from '../../features/record360/useRecordSummary';
import { useRefreshCustomers } from './useCustData';

describe('làm mới hồ sơ khách hàng', () => {
  it('làm mới cả thẻ tóm tắt đầu hồ sơ (Lần liên hệ cuối)', async () => {
    const client = new QueryClient();
    const key = recordSummaryKey('PARENT', 'ph-gia-1');
    client.setQueryData(key, { last_contact: null });
    const wrapper = ({ children }: { children: ReactNode }) => (
      <QueryClientProvider client={client}>{children}</QueryClientProvider>
    );
    const { result } = renderHook(() => useRefreshCustomers(), { wrapper });
    await result.current();
    expect(client.getQueryState(key)?.isInvalidated).toBe(true);
  });
});
