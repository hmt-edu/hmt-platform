import { describe, expect, it } from 'vitest';
import {
  APPROVED_EDIT_SHORT,
  APPROVED_EDIT_TEXT,
  classNotes,
  classTeacherText,
  classStageCodes,
  recordSlotSummary,
  sessionCountText,
  totalSessionsText,
} from './classLabels';

describe('classNotes (câu theo tình trạng duyệt, LOP-02)', () => {
  it('Nháp chưa có khung giờ: báo chưa trình được và chỉ cách thêm', () => {
    const n = classNotes('NHAP', 0);
    expect(n.top?.tone).toBe('warning');
    expect(n.top?.text).toMatch(/chưa trình được/);
    expect(n.bottom).toMatch(/Thêm, sửa khung giờ ở màn Sửa lớp/);
    expect(n.bottom).not.toMatch(/R-LOP-/);
  });
  it('Nháp đã có khung giờ: chỉ nhắc sửa được thông tin', () => {
    expect(classNotes('NHAP', 2).top?.text).toBe('Lớp ở Nháp: sửa được thông tin.');
  });
  it('Đã trình: chỉ sửa Time Table (R-LOP-02)', () => {
    expect(classNotes('DA_TRINH', 1).top?.text).toMatch(/Lớp đã trình, đang chờ/);
  });
  it('Đã duyệt: câu R-LOP-11 dưới Time Table, không có dòng trên đầu', () => {
    const n = classNotes('DA_DUYET', 3);
    expect(n.bottom).toMatch(/Lớp đã duyệt: bấm Sửa/);
    expect(n.top).toBeUndefined();
  });
  it('Đã duyệt chưa có Time Table: cảnh báo đầu trang chưa sinh buổi (Soi UX vòng 2 dòng 140)', () => {
    const n = classNotes('DA_DUYET', 0);
    expect(n.top?.tone).toBe('warning');
    expect(n.top?.text).toMatch(/chưa có Time Table nên chưa sinh buổi/);
    expect(n.bottom).toMatch(/Lớp đã duyệt: bấm Sửa/);
  });
  it('Đã đóng, Huỷ: chỉ còn xem', () => {
    expect(classNotes('DA_DONG', 3).top?.text).toBe('Lớp đã đóng, chỉ còn xem.');
    expect(classNotes('HUY', 0).top?.text).toBe('Lớp đã huỷ, chỉ còn xem.');
  });
  it('Đã xác nhận: câu trên đầu chờ duyệt; Từ chối có khung giờ: nhắc Đưa về Nháp', () => {
    expect(classNotes('DA_XAC_NHAN', 1).top?.text).toMatch(/chờ quản lý cơ sở duyệt/);
    expect(classNotes('TU_CHOI', 1).top?.text).toMatch(/Đưa về Nháp/);
  });
});

describe('recordSlotSummary (bốn ô tự sinh từ Time Table, LOP-02)', () => {
  it('gom lịch, phòng, giáo viên, trợ giảng không trùng, sắp theo thứ rồi giờ', () => {
    const r = recordSlotSummary([
      {
        weekday: 5,
        start_time: '18:00:00',
        end_time: '19:30:00',
        teacher_name: 'An',
        room_name: 'P201',
      },
      {
        weekday: 2,
        start_time: '18:00:00',
        end_time: '19:30:00',
        teacher_name: 'An',
        assistant_name: 'Bình',
        room_name: 'P201',
      },
    ]);
    expect(r.schedule).toBe('Thứ 3 18:00–19:30 · Thứ 6 18:00–19:30');
    expect(r.rooms).toBe('P201');
    expect(r.teachers).toBe('An');
    expect(r.assistants).toBe('Bình');
  });
  it('chưa có khung giờ: câu theo canvas, không có giáo viên thì Chưa phân công', () => {
    const r = recordSlotSummary([]);
    expect(r.schedule).toBe('Chưa có lịch học (chưa có Time Table)');
    expect(r.teachers).toBe('Chưa phân công');
    expect(r.assistants).toBe('Không có');
    expect(r.rooms).toBe('');
  });
});

describe('Soi UX Đào tạo dòng 113: lớp đã huỷ', () => {
  it('thanh tình trạng có bước Huỷ khi lớp đã huỷ, lớp khác không', () => {
    expect(classStageCodes('HUY').at(-1)).toBe('HUY');
    expect(classStageCodes('DA_DUYET')).not.toContain('HUY');
  });
  it('ô đếm buổi tách buổi huỷ: «10 + 1 huỷ», số lớn vẫn là mọi buổi', () => {
    expect(sessionCountText({ DA_CHOT: 9, DONE: 1, HUY_KHONG_PHI: 1 })).toEqual({
      total: 11,
      text: '10 + 1 huỷ',
    });
    expect(sessionCountText({ HUY_CO_PHI: 11 })).toEqual({ total: 11, text: '0 + 11 huỷ' });
    expect(sessionCountText({ DA_CHOT: 4 })).toEqual({ total: 4, text: undefined });
  });
});

describe('Soi UX Đào tạo dòng 118: đầu màn Sửa lớp Đã duyệt gọn một câu', () => {
  it('câu ngắn một dòng, chi tiết trường mở/khoá để trong (i)', () => {
    expect(APPROVED_EDIT_SHORT.length).toBeLessThan(APPROVED_EDIT_TEXT.length / 3);
    expect(APPROVED_EDIT_SHORT).toMatch(/^Lớp đã duyệt/);
    expect(APPROVED_EDIT_TEXT).toMatch(/Vẫn khoá/);
  });
});

describe('Tổng số buổi khi file cũ không ghi số buổi đã học (mig 1069)', () => {
  it('lớp có cờ: hiện «Chưa rõ số buổi đã học», không hiện 0', () => {
    expect(totalSessionsText({ total_sessions: 0, legacy_sessions_unknown: true })).toBe(
      'Chưa rõ số buổi đã học',
    );
  });
  it('lớp thường hoặc máy chủ cũ không trả cờ: hiện số', () => {
    expect(totalSessionsText({ total_sessions: 24, legacy_sessions_unknown: false })).toBe(24);
    expect(totalSessionsText({ total_sessions: 24 })).toBe(24);
  });
});

describe('classTeacherText (mig 1080: giáo viên phụ trách khi lớp chưa có lịch)', () => {
  it('có giáo viên ở khung giờ thì hiện như cũ', () => {
    expect(classTeacherText('Cô An', 'Thầy Bình', '')).toBe('Cô An');
  });
  it('lớp chưa có khung giờ mà có giáo viên phụ trách thì ghi kèm «chưa có lịch»', () => {
    expect(classTeacherText(null, 'Thầy Bình', 'Chưa phân công')).toBe('Thầy Bình (chưa có lịch)');
  });
  it('không có ai thì giữ chữ cũ', () => {
    expect(classTeacherText(null, null, 'Chưa phân công')).toBe('Chưa phân công');
    expect(classTeacherText('', undefined, '')).toBe('');
  });
});
