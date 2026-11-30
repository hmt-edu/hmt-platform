import { describe, expect, it } from 'vitest';
import type { SessionOverview } from './sessionContent';
import {
  editTicketPayload,
  isEditDraftComplete,
  needsOpsReport,
  subjectLine,
  whenLine,
  type EditOptions,
} from './sessionTicket';

const overview = {
  session_id: 'buoi-1',
  status_code: 'NHAP',
  class_code: 'LOP-GIA',
  subject_name: 'Toán K08',
  session_no: 2,
  session_date: '2026-11-30',
  start_time: '19:45:00',
  end_time: '21:15:00',
} as SessionOverview;

const options: EditOptions = {
  categories: [{ code: 'NHOM_GIA', name: 'Sửa nhận xét', edit_target: 'NHAN_XET' }],
  reasons: [{ code: 'KHAC', name: 'Khác' }],
  students: [],
};

const draft = {
  categoryCode: 'NHOM_GIA',
  studentId: 'em-1',
  reasonCode: 'KHAC',
  description: '  Xin sửa  ',
};

describe('hộp thoại ticket của màn Buổi dạy', () => {
  it('đủ bốn ô mới gửi được, Lý do bắt buộc ở giao diện', () => {
    expect(isEditDraftComplete(draft)).toBe(true);
    expect(isEditDraftComplete({ ...draft, reasonCode: '' })).toBe(false);
    expect(isEditDraftComplete({ ...draft, description: '   ' })).toBe(false);
    expect(isEditDraftComplete({ ...draft, studentId: '' })).toBe(false);
  });

  it('dòng đầu hộp: môn, buổi, thứ ngày giờ', () => {
    expect(subjectLine(overview)).toBe('Toán K08 · Buổi 2');
    expect(whenLine(overview)).toBe('Thứ Hai 30/11/2026 · 19:45–21:15');
  });

  it('dữ liệu gửi máy chủ gắn lớp, buổi, em, lý do', () => {
    expect(editTicketPayload(overview, 'lop-1', options, draft)).toEqual({
      category_code: 'NHOM_GIA',
      class_id: 'lop-1',
      session_id: 'buoi-1',
      student_id: 'em-1',
      reason_code: 'KHAC',
      title: 'Sửa nhận xét · LOP-GIA · Buổi 2',
      description: 'Xin sửa',
    });
  });

  it('Báo vận hành chỉ cho buổi Nháp đã tới giờ học (giờ Việt Nam)', () => {
    expect(needsOpsReport(overview, new Date('2026-11-30T12:44:00Z'))).toBe(false);
    expect(needsOpsReport(overview, new Date('2026-11-30T12:45:00Z'))).toBe(true);
    expect(
      needsOpsReport({ ...overview, status_code: 'DA_CHOT' }, new Date('2026-12-01T00:00:00Z')),
    ).toBe(false);
  });
});
