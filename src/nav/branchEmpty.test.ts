import { describe, expect, it, vi } from 'vitest';
import { ALL_BRANCHES } from './access';
import { branchAwareEmpty } from './branchEmpty';

const BASE = { title: 'Chưa có lead', hint: 'Khi có lead, danh sách sẽ hiện ở đây.' };
const BRANCHES = [{ id: 'b9', code: 'CS9', name: 'Thử nghiệm', is_office: false }];

// Rà dữ liệu thật 23/12: lọc một cơ sở mà bảng trống ghi «Chưa có lead», người dùng tưởng mất dữ liệu.
describe('bảng trống khi đang lọc cơ sở', () => {
  it('xem tất cả cơ sở: giữ câu của màn', () => {
    expect(branchAwareEmpty(BASE, 'lead', null, BRANCHES, () => undefined)).toBe(BASE);
  });
  it('đang xem một cơ sở: nói rõ cơ sở và có nút về Tất cả cơ sở', () => {
    const set = vi.fn();
    const msg = branchAwareEmpty(BASE, 'lead', 'b9', BRANCHES, set);
    expect(msg.title).toBe('Không có lead ở CS9 Thử nghiệm');
    expect(msg.action?.label).toBe('Xem tất cả cơ sở');
    msg.action?.onClick();
    expect(set).toHaveBeenCalledWith(ALL_BRANCHES);
  });
});
