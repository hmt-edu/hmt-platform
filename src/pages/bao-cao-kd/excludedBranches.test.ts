import { describe, expect, it } from 'vitest';
import { excludedNote, parseBranchCodes, withoutExcluded } from './excludedBranches';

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

describe('excludedNote (soi UX Báo cáo dòng 14)', () => {
  const list = [
    { code: 'CS1', name: 'Cơ sở 1' },
    { code: 'CS3', name: 'Hội sở' },
  ];
  it('nêu cơ sở được xem nhưng bị bỏ khỏi báo cáo', () => {
    expect(excludedNote(list, new Set(['CS3']), (b) => b.name)).toBe(
      'Không gồm Hội sở: không đưa vào báo cáo Kinh doanh theo Tham số.',
    );
  });
  it('không cơ sở nào bị bỏ, hoặc chưa tải tham số: không ghi', () => {
    expect(excludedNote(list, new Set(['CS9']), (b) => b.name)).toBeNull();
    expect(excludedNote(list, null, (b) => b.name)).toBeNull();
  });
});
