// Soi UX CSKH dòng 30 (tester 24/12): phiếu Bảo lưu chỉ hiện «Số tháng bảo lưu: 1», người duyệt không thấy ngày, giờ còn giữ.
import { expect, it } from 'vitest';
import { holdSummaryFields } from './holdSummary';

const labels = (rows: { label: string }[]) => rows.map((r) => r.label);

it('phiếu cũ chỉ có số tháng: vẫn nói ngày bắt đầu và giờ còn giữ', () => {
  const rows = holdSummaryFields(
    {
      source: 'SO_THANG',
      start_date: null,
      return_date: null,
      hold_status: null,
      months: 1,
      remaining_hours: 18,
    },
    { months: 1 },
  );
  expect(labels(rows)).toEqual(['Số tháng bảo lưu', 'Ngày bắt đầu', 'Giờ còn giữ']);
  expect(rows[1]?.value).toBe('Ngày thực hiện phiếu');
  expect(rows[2]?.value).toContain('18');
  expect(rows[2]?.value).toContain('giờ');
});

it('phiếu đã thực hiện: ngày lấy từ bản ghi, không từ phiếu', () => {
  const rows = holdSummaryFields(
    {
      source: 'BAN_GHI',
      start_date: '2027-02-01',
      return_date: '2027-03-01',
      hold_status: 'DANG_BAO_LUU',
      months: 1,
      remaining_hours: 6,
    },
    { months: 1 },
  );
  expect(labels(rows)).toEqual(['Ngày bắt đầu', 'Ngày học lại', 'Giờ còn giữ']);
  expect(rows[0]?.value).toContain('2027');
  expect(rows[1]?.value).toContain('2027');
});

it('gia hạn không có ngày bắt đầu: nói nối tiếp bản đang chạy', () => {
  const rows = holdSummaryFields(undefined, { return_date: '2027-04-05' });
  expect(rows[0]).toEqual({ label: 'Ngày bắt đầu', value: 'Nối tiếp bảo lưu đang chạy' });
  expect(labels(rows)).not.toContain('Giờ còn giữ');
});
