import type { DraftError } from './requestLogic';
import { describe, expect, it } from 'vitest';
import {
  lastAbsenceMap,
  roomApproveStep,
  kindName,
  shiftedSessions,
  statusName,
  statusTone,
  targetText,
  validateDraft,
  validateMakeup,
  validateSupport,
  whenText,
  clearFieldErrors,
} from './requestLogic';

describe('yêu cầu buổi (BUOI-08, BUOI-10)', () => {
  it('statusName, statusTone', () => {
    expect(statusName('CHO_DUYET')).toBe('Chờ duyệt');
    expect(statusTone('CHO_DUYET')).toBe('warning');
    expect(statusTone('DA_DUYET')).toBe('success');
    expect(statusTone('TU_CHOI')).toBe('danger');
    expect(statusTone('NHAP')).toBe('neutral');
  });
  it('targetText: cả lớp kèm số em', () => {
    expect(
      targetText({
        kind: 'CUNG_CO',
        subject_name: 'Đại số 9',
        class_code: 'C1',
        student_count: 4,
        student_names: [],
      }),
    ).toBe('Cả lớp Đại số 9 (4 học sinh)');
    expect(
      targetText({
        kind: 'CUNG_CO',
        subject_name: null,
        class_code: 'C1',
        student_count: 0,
        student_names: [],
      }),
    ).toBe('Cả lớp C1 (0 học sinh)');
  });
  it('whenText: ngày có thứ dd/mm/yyyy và giờ hh:mm (dòng 161)', () => {
    expect(
      whenText({ session_date: '2026-11-17', start_time: '18:00:00', end_time: '19:30:00' }),
    ).toBe('T3 17/11/2026 · 18:00–19:30');
  });
  it('validateDraft: thiếu ô, giờ kết thúc không sau giờ bắt đầu', () => {
    expect(validateDraft({ classId: '', date: '', start: '', end: '' })).toEqual({
      class: 'Chọn lớp.',
      date: 'Chọn ngày buổi củng cố.',
      start: 'Nhập giờ bắt đầu.',
      end: 'Nhập giờ kết thúc.',
    });
    expect(
      validateDraft({ classId: 'x', date: '2026-11-17', start: '19:30', end: '18:00' }).end,
    ).toBe('Giờ kết thúc phải sau giờ bắt đầu.');
    expect(
      validateDraft({ classId: 'x', date: '2026-11-17', start: '18:00', end: '19:30' }),
    ).toEqual({});
  });
  it('kindName và targetText của bổ trợ: tên các em được chọn', () => {
    expect(kindName('CUNG_CO')).toBe('Củng cố');
    expect(kindName('BO_TRO')).toBe('Bổ trợ');
    expect(
      targetText({
        kind: 'BO_TRO',
        subject_name: 'Đại số 9',
        class_code: 'C1',
        student_count: 2,
        student_names: ['An', 'Bình'],
      }),
    ).toBe('An, Bình');
  });
  it('validateSupport: thiếu em, ngày, giờ, giáo viên; giờ kết thúc không sau giờ bắt đầu', () => {
    expect(
      validateSupport({ studentIds: [], date: '', start: '', end: '', teacherId: '' }),
    ).toEqual({
      students: 'Chọn ít nhất một học sinh cần bổ trợ.',
      date: 'Chọn ngày buổi bổ trợ.',
      start: 'Nhập giờ bắt đầu.',
      end: 'Nhập giờ kết thúc.',
      teacher: 'Chọn giáo viên.',
    });
    expect(
      validateSupport({
        studentIds: ['a'],
        date: '2026-11-17',
        start: '19:00',
        end: '18:00',
        teacherId: 't',
      }).end,
    ).toBe('Giờ kết thúc phải sau giờ bắt đầu.');
    expect(
      validateSupport({
        studentIds: ['a'],
        date: '2026-11-17',
        start: '18:00',
        end: '19:30',
        teacherId: 't',
      }),
    ).toEqual({});
  });
  it('validateMakeup: lý do bắt buộc, giáo viên không bắt buộc', () => {
    expect(validateMakeup({ studentIds: [], date: '', start: '', end: '', reason: ' ' })).toEqual({
      students: 'Chọn ít nhất một học sinh học bù.',
      date: 'Chọn ngày buổi học bù.',
      start: 'Nhập giờ bắt đầu.',
      end: 'Nhập giờ kết thúc.',
      reason: 'Nhập lý do học bù.',
    });
    expect(
      validateMakeup({
        studentIds: ['a'],
        date: '2026-11-17',
        start: '18:00',
        end: '19:00',
        reason: 'Ốm',
      }),
    ).toEqual({});
    expect(kindName('HOC_BU')).toBe('Học bù');
  });
});

describe('BUOI-08 xem trước dời số buổi (R-BUOI-04)', () => {
  const s = (session_no: number | null, session_date: string, status_code = 'NHAP') => ({
    session_no,
    session_date,
    start_time: '18:00:00',
    status_code,
  });
  const all = [s(1, '2026-11-03'), s(2, '2026-11-10'), s(null, '2026-11-12'), s(3, '2026-11-17')];

  it('chỉ buổi có số đứng sau giờ chèn mới dời', () => {
    expect(shiftedSessions(all, '2026-11-05', '18:00').map((x) => x.session_no)).toEqual([2, 3]);
  });

  it('chưa chọn đủ ngày giờ, hoặc buổi đã huỷ không tính phí: không liệt kê', () => {
    expect(shiftedSessions(all, '2026-11-05', '')).toEqual([]);
    expect(shiftedSessions([s(4, '2026-11-24', 'HUY')], '2026-11-05', '18:00')).toEqual([]);
  });
});

describe('Buổi vắng gần nhất (mig 1065)', () => {
  it('tra theo id học sinh; chưa có dữ liệu thì bảng rỗng', () => {
    const m = lastAbsenceMap([{ student_id: 'a', session_date: '2026-12-01' }]);
    expect(m.get('a')).toBe('2026-12-01');
    expect(m.get('b')).toBeUndefined();
    expect(lastAbsenceMap(undefined).size).toBe(0);
  });
});

describe('Soi UX Đào tạo dòng 169: điền ô thì bỏ lỗi cũ của ô đó', () => {
  it('chọn ngày từ lịch bỏ lỗi ngày, giữ lỗi ô khác', () => {
    const errs = validateDraft({ classId: 'x', date: '', start: '', end: '' });
    expect(errs.date).toBeDefined();
    const next = clearFieldErrors(errs, ['date']);
    expect(next.date).toBeUndefined();
    expect(next.start).toBe(errs.start);
  });
  it('không có lỗi nào bị bỏ thì trả lại chính đối tượng cũ', () => {
    const errs: DraftError = { start: 'Nhập giờ bắt đầu.' };
    expect(clearFieldErrors(errs, ['date'])).toBe(errs);
  });
});

describe('roomApproveStep: bước phòng trước khi duyệt (mig 1093)', () => {
  it('có câu chặn luật phòng: không duyệt, báo kèm câu của máy chủ', () => {
    const r = roomApproveStep({
      room_clash: ['Phòng A đã có lớp nhóm X.', 'Lớp có 9 học sinh, phòng A có 8 chỗ.'],
      room_block: ['Phòng A đã có lớp nhóm X.'],
      room_note: ['Lớp có 9 học sinh, phòng A có 8 chỗ.'],
    });
    expect(r.kind).toBe('block');
    expect(r.kind === 'block' && r.text).toBe('Phòng A đã có lớp nhóm X. Không duyệt được.');
  });
  it('câu chặn đã có «Chọn phòng khác.»: không nối thêm câu hướng dẫn lặp ý (Tester #1952)', () => {
    const r = roomApproveStep({
      room_clash: ['Phòng N chỉ dùng cho lớp nhóm. Chọn phòng khác.'],
      room_block: ['Phòng N chỉ dùng cho lớp nhóm. Chọn phòng khác.'],
      room_note: [],
    });
    expect(r.kind === 'block' && r.text).toBe(
      'Phòng N chỉ dùng cho lớp nhóm. Chọn phòng khác. Không duyệt được.',
    );
  });
  it('chỉ nhắc sĩ số: hỏi lại, vẫn duyệt được', () => {
    expect(roomApproveStep({ room_clash: ['n'], room_block: [], room_note: ['n'] })).toEqual({
      kind: 'confirm',
      lines: ['n'],
    });
  });
  it('không có câu nào: duyệt luôn', () => {
    expect(roomApproveStep({ room_clash: [], room_block: [], room_note: [] })).toEqual({
      kind: 'ok',
    });
  });
  it('máy chủ cũ (thiếu room_block): giữ cách cũ, hỏi lại', () => {
    expect(roomApproveStep({ room_clash: ['c'] })).toEqual({ kind: 'confirm', lines: ['c'] });
  });
});
