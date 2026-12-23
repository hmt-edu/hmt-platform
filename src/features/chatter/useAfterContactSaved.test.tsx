import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { renderHook } from '@testing-library/react';
import type { ReactNode } from 'react';
import { describe, expect, it, vi } from 'vitest';
import { useAfterContactSaved } from './useAfterContactSaved';

// Tester 23/12 luồng 4: lưu liên hệ có «Hẹn lần sau» ở hồ sơ học sinh, khối «Hoạt động sắp tới (0)» không hiện hẹn vừa tạo.
describe('làm mới sau khi ghi nhận liên hệ', () => {
  it('làm mới cả khối «Hoạt động sắp tới», Việc của tôi, dòng thời gian và ô tóm tắt hồ sơ', async () => {
    const client = new QueryClient();
    const spy = vi.spyOn(client, 'invalidateQueries');
    const wrapper = ({ children }: { children: ReactNode }) => (
      <QueryClientProvider client={client}>{children}</QueryClientProvider>
    );
    const { result } = renderHook(() => useAfterContactSaved(['chatter', 'STUDENT', 's1']), {
      wrapper,
    });
    await result.current();
    const keys = spy.mock.calls.map(([f]) => JSON.stringify(f?.queryKey));
    expect(keys).toContain(JSON.stringify(['record-upcoming']));
    expect(keys).toContain(JSON.stringify(['my-work']));
    expect(keys).toContain(JSON.stringify(['chatter', 'STUDENT', 's1']));
  });
});
