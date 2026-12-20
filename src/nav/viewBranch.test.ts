import { describe, expect, it } from 'vitest';
import { withViewBranch } from './viewBranch';

describe('withViewBranch', () => {
  it('«Tất cả cơ sở»: giữ nguyên bộ lọc', () => {
    expect(withViewBranch({ q: 'a' }, null)).toEqual({ q: 'a' });
  });
  it('chọn một cơ sở: thêm branch_id', () => {
    expect(withViewBranch({ q: 'a' }, 'b5')).toEqual({ q: 'a', branch_id: 'b5' });
  });
  it('Filters chọn cơ sở khác ô trên: không khớp cơ sở nào', () => {
    const out = withViewBranch<Record<string, unknown>>({ branch_id: 'b1' }, 'b5');
    expect(out.branch_id).not.toBe('b1');
    expect(out.branch_id).not.toBe('b5');
  });
});
