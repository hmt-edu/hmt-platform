// Soi UX báo cáo Lô 1 (Chat 16:02 22/12): đổi cơ sở, kỳ thì không hiện số của lựa chọn cũ trong lúc chờ số mới.
import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { keepWithin } from './useT2Data';

const prev = { metrics: 'số của CS1' };

describe('Chi tiết cơ sở: không hiện số tạm khi đổi cơ sở hay kỳ', () => {
  const key = ['bc-kd', 'T2', 'KET_QUA', 'cs4', '2026-11-01', '2026-11-30', 'PREV', false, 0];
  const keep = keepWithin(key, [2, 3, 4, 5, 6, 7]);
  it('chặn: đổi cơ sở thì không giữ số cũ', () => {
    const old = ['bc-kd', 'T2', 'KET_QUA', 'cs1', '2026-11-01', '2026-11-30', 'PREV', false, 0];
    expect(keep(prev, { queryKey: old })).toBeUndefined();
  });
  it('chặn: đổi kỳ thì không giữ số cũ', () => {
    const old = ['bc-kd', 'T2', 'KET_QUA', 'cs4', '2026-10-01', '2026-10-31', 'PREV', false, 0];
    expect(keep(prev, { queryKey: old })).toBeUndefined();
  });
  it('bấm Làm mới (chỉ đổi refreshKey) thì giữ số đang xem tới khi số mới về', () => {
    const old = ['bc-kd', 'T2', 'KET_QUA', 'cs4', '2026-11-01', '2026-11-30', 'PREV', false, 1];
    expect(keep(prev, { queryKey: old })).toBe(prev);
  });
  it('lần tải đầu (chưa có truy vấn trước) không có số tạm', () => {
    expect(keep(prev, undefined)).toBeUndefined();
  });
  it('các hook Tầng 2 không còn dùng keepPreviousData', () => {
    expect(readFileSync('src/pages/bao-cao-kd/t2/useT2Data.ts', 'utf8')).not.toContain(
      'keepPreviousData',
    );
  });
});

describe('Báo cáo không lộ chữ kỹ thuật', () => {
  it('không còn «mig 910», «concept mục», «nạp từ Sheet» trong chữ hiển thị', () => {
    for (const f of [
      'src/pages/bao-cao-kd/tong-quan/CompanyOverview.tsx',
      'src/pages/bao-cao-kd/t2/TuyenSinhSection.tsx',
    ]) {
      const shown = readFileSync(f, 'utf8')
        .split('\n')
        .filter((l) => !/^\s*(\/\/|\/?\*|\{\/\*)/.test(l))
        .join('\n');
      expect(shown).not.toMatch(/mig 910|concept mục|nạp từ Sheet/);
    }
  });
});
