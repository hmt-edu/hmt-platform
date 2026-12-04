import { describe, expect, it } from 'vitest';
import { approvalRows, taskStageNote } from './approvalRows';
import type { TaskEvent } from './phieuTypes';

const ev = (event_type: TaskEvent['event_type'], by: string | null, at: string): TaskEvent => ({
  id: `${event_type}${at}`,
  event_type,
  from_status: null,
  to_status: null,
  note: null,
  created_at: at,
  created_by_name: by,
});
const role = (l: string) => (l === 'KE_TOAN' ? 'Kế toán' : 'Quản lý cơ sở');
const levels = ['QUAN_LY_CO_SO', 'KE_TOAN'];

describe('approvalRows (bảng Duyệt CSN-06)', () => {
  it('cấp 1 đã duyệt, cấp 2 đang chờ', () => {
    const rows = approvalRows(
      levels,
      'CHO_DUYET',
      [ev('TRINH', 'Lan', '1'), ev('DUYET', 'Phúc', '2')],
      role,
    );
    expect(rows.map((r) => r.result)).toEqual(['Đã duyệt', 'Đang chờ']);
    expect(rows[0]).toMatchObject({ approver: 'Phúc', at: '2', role: 'Quản lý cơ sở' });
  });
  it('phiếu Nháp (chưa gửi duyệt): mọi cấp là Chưa gửi', () => {
    expect(
      approvalRows(levels, 'NHAP', [ev('TAO', 'Lan', '0')], role).map((r) => r.result),
    ).toEqual(['Chưa gửi', 'Chưa gửi']);
  });
  it('từ chối ở cấp 2: cấp 1 Đã duyệt, cấp 2 Từ chối kèm người từ chối', () => {
    const rows = approvalRows(
      levels,
      'TU_CHOI',
      [ev('TRINH', 'Lan', '1'), ev('DUYET', 'Phúc', '2'), ev('TU_CHOI', 'Thuỷ', '3')],
      role,
    );
    expect(rows.map((r) => r.result)).toEqual(['Đã duyệt', 'Từ chối']);
    expect(rows[1]).toMatchObject({ approver: 'Thuỷ', at: '3' });
  });
  it('trình lại sau từ chối: đếm lại từ cấp 1, không lấy duyệt của lần trước', () => {
    const rows = approvalRows(
      levels,
      'CHO_DUYET',
      [
        ev('TRINH', 'Lan', '1'),
        ev('DUYET', 'Phúc', '2'),
        ev('TU_CHOI', 'Thuỷ', '3'),
        ev('TRINH', 'Lan', '4'),
      ],
      role,
    );
    expect(rows.map((r) => r.result)).toEqual(['Đang chờ', 'Chưa tới']);
  });
  it('phiếu huỷ (DA_HUY): cấp chưa duyệt ghi «—», cấp đã duyệt giữ Đã duyệt', () => {
    const rows = approvalRows(levels, 'DA_HUY', [ev('TRINH', 'Lan', '1')], role);
    expect(rows.map((r) => r.result)).toEqual(['—', '—']);
    const half = approvalRows(
      levels,
      'DA_HUY',
      [ev('TRINH', 'Lan', '1'), ev('DUYET', 'Phúc', '2')],
      role,
    );
    expect(half.map((r) => r.result)).toEqual(['Đã duyệt', '—']);
  });
  it('cấp đang chờ hiện tên người duyệt dự kiến khi có', () => {
    const rows = approvalRows(
      levels,
      'CHO_DUYET',
      [ev('TRINH', 'Lan', '1')],
      role,
      'Nguyễn Văn Phúc',
    );
    expect(rows[0]).toMatchObject({ result: 'Đang chờ', approver: 'Nguyễn Văn Phúc' });
    expect(rows[1]).toMatchObject({ result: 'Chưa tới', approver: null });
  });
});

describe('dòng chú thanh trạng thái phiếu (CSN-06)', () => {
  const label = (l: string) => ({ QUAN_LY_CO_SO: 'Quản lý cơ sở', KE_TOAN: 'Kế toán' })[l] ?? l;
  it('hai cấp: theo thứ tự cấu hình', () => {
    expect(taskStageNote(['QUAN_LY_CO_SO', 'KE_TOAN'], label)).toBe(
      'Nhánh khác: Từ chối (bắt buộc lý do), Huỷ. Hai cấp duyệt: quản lý cơ sở, rồi kế toán.',
    );
  });
  it('một cấp, không cấp', () => {
    expect(taskStageNote(['QUAN_LY_CO_SO'], label)).toBe(
      'Nhánh khác: Từ chối (bắt buộc lý do), Huỷ. Một cấp duyệt: quản lý cơ sở.',
    );
    expect(taskStageNote([], label)).toBe(
      'Nhánh khác: Từ chối (bắt buộc lý do), Huỷ. Loại phiếu này không cần duyệt.',
    );
  });
});
