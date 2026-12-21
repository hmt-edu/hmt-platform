import { describe, expect, it } from 'vitest';
import { parseBranchCodes, withoutExcluded } from './excludedBranches';

describe('Cơ sở không đưa vào báo cáo KD (mig 926)', () => {
  it('tách tham số: bỏ khoảng trắng, ô rỗng, không phân biệt hoa thường', () => {
    expect([...parseBranchCodes(' cs3 , CS5,,')]).toEqual(['CS3', 'CS5']);
    expect(parseBranchCodes(null).size).toBe(0);
  });
  it('bỏ cơ sở có mã trong tập, giữ thứ tự', () => {
    const list = [{ code: 'CS1' }, { code: 'CS3' }, { code: 'CS5' }];
    expect(withoutExcluded(list, new Set(['CS3'])).map((b) => b.code)).toEqual(['CS1', 'CS5']);
  });
});
