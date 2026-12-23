import { describe, expect, it } from 'vitest';
import type { SessionOverview } from './sessionContent';
import {
  missingCounts,
  stepGate,
  buildMissing,
  buildOptional,
  doneItems,
  exportBlockers,
  stampOf,
  unmarkedNames,
} from './sessionCompletion';
import type { AttendanceStudent } from './attendanceLogic';

const full: SessionOverview = {
  session_id: 's1',
  status_code: 'DA_CHOT',
  type_code: 'CHINH',
  review_form: 'TIEU_CHI',
  type_name: null,
  exam: null,
  class_code: 'L1',
  subject_name: null,
  session_no: 2,
  session_date: '2026-11-10',
  start_time: '18:00:00',
  end_time: '19:30:00',
  lines: ['a'],
  homework_text: 'BTVN',
  content_version: 1,
  review_scored: 0,
  has_content: true,
  content_lines: 1,
  attendance_total: 4,
  attendance_marked: 4,
  grading_present: 3,
  grading_done: 3,
  grading_missing: [],
  prev_homework_state: 'CAN_CHAM',
  homework_present: 3,
  homework_done: 3,
  homework_missing: [],
  deadline_at: '2026-11-10T20:30:00Z',
  pending_reason: null,
};

describe('Hoàn tất buổi (GV-09): việc còn thiếu', () => {
  it('đủ hết: không còn mục nào', () => {
    expect(buildMissing(full, null)).toEqual([]);
  });

  it('thiếu điểm danh 1 em: liệt kê em đó, có đường Đi tới điểm danh', () => {
    const o = { ...full, attendance_marked: 3 };
    const items = buildMissing(o, ['Em An']);
    expect(items).toHaveLength(1);
    expect(items[0]).toMatchObject({
      key: 'attendance',
      summary: '1 em chưa điểm danh',
      names: ['Em An'],
      more: 0,
      path: '/gv/buoi/s1/diem-danh',
    });
  });

  it('chưa tải tên điểm danh: chỉ hiện số em, không báo «và n em nữa»', () => {
    const items = buildMissing({ ...full, attendance_marked: 2 }, null);
    expect(items[0]).toMatchObject({ summary: '2 em chưa điểm danh', names: [], more: 0 });
  });

  it('chưa chấm và thiếu BTVN: tên lấy từ máy chủ, phần quá 10 tên ghi «và n em nữa»', () => {
    const o = {
      ...full,
      grading_present: 12,
      grading_done: 1,
      grading_missing: ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J'],
      homework_done: 2,
      homework_missing: ['K'],
    };
    const items = buildMissing(o, null);
    expect(items.map((i) => i.key)).toEqual(['grading', 'homework']);
    expect(items[0]).toMatchObject({
      summary: '11 em có mặt chưa chấm đủ',
      more: 1,
      path: '/gv/buoi/s1/cham-nhan-xet',
    });
    expect(items[1]).toMatchObject({ names: ['K'], more: 0, path: '/gv/buoi/s1/cham-btvn' });
  });

  it('chưa điểm danh thì chấm ở trạng thái Chờ; BTVN mở tự do nên vẫn liệt kê (mig 888)', () => {
    const o = { ...full, attendance_marked: 0, grading_done: 0, homework_done: 0 };
    expect(buildMissing(o, ['A']).map((i) => i.key)).toEqual(['attendance', 'homework']);
    expect(buildMissing(o, ['A'])[1]?.summary).toBe('3 em chưa có trạng thái BTVN');
  });

  it('buổi Kiểm tra: không đòi nội dung; còn em chưa có điểm thì chặn hoàn tất dù tham số Tắt (Q-59)', () => {
    const exam = {
      ...full,
      review_form: 'DIEM',
      has_content: false,
      content_lines: 0,
      homework_text: null,
      grading_present: 3,
      grading_done: 1,
      grading_missing: ['A', 'B'],
    };
    expect(stepGate(exam, 3)).toEqual([]);
    expect(stepGate(exam, 5).map((i) => i.key)).toEqual(['grading']);
    expect(buildMissing(exam, null, false).map((i) => i.summary)).toEqual([
      '2 em làm bài chưa có điểm',
    ]);
    expect(buildOptional(exam, false)).toEqual([]);
    // Buổi thường giữ nguyên Q-198.
    expect(buildMissing({ ...full, grading_done: 1 }, null, false)).toEqual([]);
  });

  it('luồng buổi dạy: bước trước thiếu thì chặn bước sau, quay lại và Chấm BTVN cũ luôn mở', () => {
    const o = { ...full, has_content: false, content_lines: 0, homework_text: null };
    expect(stepGate(o, 3).map((i) => i.key)).toEqual(['content']);
    expect(stepGate(o, 2)).toEqual([]);
    expect(stepGate(o, 1)).toEqual([]);
    expect(stepGate({ ...o, attendance_marked: 0 }, 4)).toEqual([]);
    expect(stepGate({ ...full, homework_done: 0 }, 5).map((i) => i.key)).toEqual(['homework']);
    expect(stepGate(full, 5)).toEqual([]);
  });

  it('thanh bước: chấm đỏ đếm việc còn thiếu từng bước', () => {
    expect(missingCounts({ ...full, attendance_marked: 1, homework_done: 0 })).toMatchObject({
      1: 3,
      4: 3,
    });
    expect(missingCounts(full)).toEqual({});
  });

  it('buổi trước không giao BTVN: bước BTVN bỏ qua, không đòi', () => {
    const o = { ...full, prev_homework_state: 'KHONG_GIAO' as const, homework_done: 0 };
    expect(buildMissing(o, null)).toEqual([]);
  });

  it('chưa có nội dung: báo thiếu nội dung', () => {
    const items = buildMissing(
      { ...full, has_content: false, content_lines: 0, homework_text: null },
      null,
    );
    expect(items[0]).toMatchObject({ key: 'content', path: '/gv/buoi/s1/noi-dung' });
  });

  it('các bước đủ nhưng máy chủ còn lý do: hiện lý do, không có nút Đi tới', () => {
    const items = buildMissing({ ...full, pending_reason: 'Còn lý do khác.' }, null);
    expect(items).toEqual([
      {
        key: 'other',
        title: 'Việc khác',
        summary: 'Còn lý do khác.',
        names: [],
        more: 0,
        path: null,
      },
    ]);
  });

  it('unmarkedNames chỉ lấy em chưa có trạng thái', () => {
    const students = [
      { full_name: 'A', teacher_status_code: null },
      { full_name: 'B', teacher_status_code: 'CO_MAT' },
    ] as AttendanceStudent[];
    expect(unmarkedNames(students)).toEqual(['A']);
  });
});

describe('Hoàn tất buổi (GV-09): dấu hạn', () => {
  it('trước hạn: Đúng hạn', () => {
    expect(stampOf(full, new Date('2026-11-10T19:00:00Z'))).toEqual({
      kind: 'ON_TIME',
      text: 'Đúng hạn',
    });
  });
  it('quá hạn 3 giờ: Trễ hạn 3 giờ', () => {
    expect(stampOf(full, new Date('2026-11-10T23:30:00Z'))).toEqual({
      kind: 'LATE',
      text: 'Trễ hạn 3 giờ',
    });
  });
  it('buổi đã Hoàn thành: không đóng dấu (DB chưa có dấu lúc Hoàn thành)', () => {
    expect(stampOf({ ...full, status_code: 'DONE' }, new Date('2026-11-10T19:00:00Z'))).toBeNull();
  });
});

describe('Hoàn tất buổi theo tham số session_done_requires_review (E-30-40)', () => {
  const unGraded = { ...full, grading_done: 1, homework_done: 0 };

  it('tắt: chỉ thiếu nhận xét, BTVN thì không có việc chặn, hai việc đó nằm ở «Không chặn hoàn tất»', () => {
    expect(buildMissing(unGraded, null, false)).toEqual([]);
    expect(buildOptional(unGraded, false).map((i) => i.key)).toEqual(['grading', 'homework']);
  });

  it('tắt: điểm danh, nội dung vẫn chặn', () => {
    const o = { ...unGraded, attendance_marked: 3, has_content: false, content_lines: 0 };
    expect(buildMissing(o, null, false).map((i) => i.key)).toEqual(['attendance', 'content']);
  });

  it('tắt: máy chủ còn lý do (hai cột điểm danh lệch) thì vẫn chặn bằng câu của máy chủ', () => {
    const reason = 'Điểm danh giáo viên và vận hành chưa khớp ở 1 em.';
    const o = { ...unGraded, pending_reason: reason };
    expect(buildMissing(o, null, false)).toMatchObject([{ key: 'other', summary: reason }]);
  });

  it('bật hoặc chưa đọc được tham số: nhận xét, BTVN vẫn chặn, không có phần không chặn', () => {
    for (const requires of [true, null]) {
      expect(buildMissing(unGraded, null, requires).map((i) => i.key)).toEqual([
        'grading',
        'homework',
      ]);
      expect(buildOptional(unGraded, requires)).toEqual([]);
    }
  });

  it('buổi đã Hoàn thành: không mời chấm thêm', () => {
    expect(buildOptional({ ...unGraded, status_code: 'DONE' }, false)).toEqual([]);
  });
});

describe('GV09: mục đã xong kèm Đúng/Trễ từng mục', () => {
  const base = { done_at: null, due_at: null };
  it('chỉ lấy mục áp dụng và đã xong; on_time null thì không có dấu', () => {
    const rows = doneItems({
      deadline_at: null,
      items: [
        { code: 'DIEM_DANH', applicable: true, done: true, on_time: true, ...base },
        { code: 'NOI_DUNG', applicable: true, done: false, on_time: null, ...base },
        { code: 'NHAN_XET', applicable: false, done: true, on_time: true, ...base },
        { code: 'BTVN', applicable: true, done: true, on_time: false, ...base },
      ],
    });
    expect(rows.map((r) => [r.code, r.onTime])).toEqual([
      ['DIEM_DANH', true],
      ['BTVN', false],
    ]);
    expect(doneItems(undefined)).toEqual([]);
  });

  it('buổi Kiểm tra: mục chấm ghi «Điểm kiểm tra», không ghi «Nhận xét» (Ra soát 09:20 21/12)', () => {
    const d = {
      deadline_at: null,
      items: [{ code: 'NHAN_XET' as const, applicable: true, done: true, on_time: true, ...base }],
    };
    expect(doneItems(d, true)[0]?.title).toBe('Điểm kiểm tra');
    expect(doneItems(d)[0]?.title).toBe('Nhận xét');
  });
});

describe('Chặn xuất phiếu gửi phụ huynh (anh Trường 00:34 16/12)', () => {
  it('đủ bốn bước thì không chặn', () => {
    expect(exportBlockers(full)).toEqual([]);
  });

  it('chặn cả khi tham số không đòi nhận xét: thiếu nhận xét, thiếu BTVN thì liệt kê, có đường Mở bước', () => {
    const o = { ...full, grading_done: 2, grading_missing: ['An'], homework_done: 2 };
    const items = exportBlockers(o);
    expect(items.map((i) => i.key)).toEqual(['grading', 'homework']);
    expect(items[0]?.path).toBe('/gv/buoi/s1/cham-nhan-xet');
    expect(items[0]?.summary).toBe('1 em có mặt chưa chấm đủ');
  });

  it('bước Chờ (chưa điểm danh) là chưa đủ; bước Bỏ qua (buổi đầu lớp) không chặn', () => {
    const o = {
      ...full,
      attendance_marked: 0,
      prev_homework_state: 'DAU_LOP' as const,
    };
    expect(exportBlockers(o).map((i) => [i.key, i.summary])).toEqual([
      ['attendance', '4 em chưa điểm danh'],
      ['grading', 'Chờ điểm danh'],
    ]);
  });
});
