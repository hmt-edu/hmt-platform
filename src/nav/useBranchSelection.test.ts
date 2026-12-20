import { act, renderHook } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { useBranchSelection } from './useBranchSelection';

describe('useBranchSelection', () => {
  it('đổi cơ sở đang xem thì bỏ chọn hết; dựng lại cùng cơ sở thì giữ', () => {
    const initialProps: { branch: string | null } = { branch: 'b1' };
    const { result, rerender } = renderHook(
      ({ branch }: { branch: string | null }) => useBranchSelection<string>(branch),
      { initialProps },
    );
    act(() => {
      result.current.setSelected(new Set(['x']));
      result.current.setSelectedInfo(new Map([['x', 'L-1']]));
    });
    rerender({ branch: 'b1' });
    expect([...result.current.selected]).toEqual(['x']);
    rerender({ branch: 'b5' });
    expect(result.current.selected.size).toBe(0);
    expect(result.current.selectedInfo.size).toBe(0);
  });
});
