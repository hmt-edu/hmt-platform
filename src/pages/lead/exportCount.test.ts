// Tester 19:08 22/12 (#1656): hộp «Xuất N dòng» nói tổng khớp bộ lọc trong khi file bị cắt theo export_max_rows.
import { describe, expect, it } from 'vitest';
import { exportCount } from './exportCount';

describe('số dòng hộp Xuất', () => {
  it('quá tối đa thì nói số tối đa và báo đã cắt', () => {
    expect(exportCount(50_000, 10_000)).toEqual({ rows: 10_000, capped: true });
  });
  it('trong giới hạn hoặc chưa có tham số thì nói tổng', () => {
    expect(exportCount(183, 10_000)).toEqual({ rows: 183, capped: false });
    expect(exportCount(183, null)).toEqual({ rows: 183, capped: false });
  });
});
