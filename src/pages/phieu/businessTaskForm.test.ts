import { describe, expect, it } from 'vitest';
import {
  buildBusinessPayload,
  enrollmentSelectableFor,
  holdEnrollmentChoices,
  holdPreviewArgs,
  holdPreviewText,
  runningHold,
  classChoices,
  classOptionLabel,
  EMPTY_BUSINESS_DRAFT,
  validateBusinessDraft,
  type TaskOptions,
  ticketEnrollmentPrefill,
} from './businessTaskForm';

const full = {
  ...EMPTY_BUSINESS_DRAFT,
  enrollmentId: 'e1',
  reasonCode: 'BAN_THI',
  reason: 'Em tham gia đội tuyển.',
};

describe('phiếu Bảo lưu', () => {
  const dated = { ...full, holdStart: '2027-01-04', holdReturn: '2027-02-01' };
  it('968: thiếu ngày bắt đầu, ngày học lại thì báo lỗi, đủ thì qua', () => {
    const e = validateBusinessDraft('BAO_LUU', full, true);
    expect(e.holdStart).toBe('Chọn ngày bắt đầu.');
    expect(e.holdReturn).toBe('Chọn ngày học lại.');
    expect(validateBusinessDraft('BAO_LUU', dated, true)).toEqual({});
  });
  it('968: ngày học lại không sau ngày bắt đầu thì báo lỗi', () => {
    expect(
      validateBusinessDraft('BAO_LUU', { ...dated, holdReturn: '2027-01-04' }, true).holdReturn,
    ).toBe('Ngày học lại phải sau ngày bắt đầu.');
  });
  it('ticket chưa gắn học sinh thì chặn', () => {
    expect(validateBusinessDraft('BAO_LUU', dated, false).enrollmentId).toBeDefined();
  });
  it('payload đúng khoá của migration 262, 968 (ngày, không còn số tháng)', () => {
    expect(buildBusinessPayload('BAO_LUU', dated)).toEqual({
      enrollment_id: 'e1',
      start_date: '2027-01-04',
      return_date: '2027-02-01',
      reason_code: 'BAN_THI',
      note: 'Em tham gia đội tuyển.',
    });
  });
});

describe('phiếu Chuyển lớp', () => {
  it('thiếu lớp mới, buổi, loại chuyển thì báo lỗi', () => {
    const e = validateBusinessDraft('CHUYEN_LOP', full, true);
    expect(e.toClassId && e.startDate && e.kindCode).toBeTruthy();
  });
  it('payload dùng kind_code, start_date', () => {
    const p = buildBusinessPayload('CHUYEN_LOP', {
      ...full,
      toClassId: 'c2',
      startDate: '2026-11-17',
      kindCode: 'DOI_GIO',
    });
    expect(p).toMatchObject({ to_class_id: 'c2', start_date: '2026-11-17', kind_code: 'DOI_GIO' });
  });
  it('lớp gợi ý cùng môn, bỏ lớp hiện tại', () => {
    const o: TaskOptions = {
      enrollments: [
        {
          id: 'e1',
          code: 'GD1',
          status_code: 'DANG_HOC',
          subject_code: 'TOAN',
          class_id: 'c1',
          class_code: 'A',
          remaining_hours: 10,
        },
      ],
      hold_reasons: [],
      transfer_reasons: [],
      classes: [
        { id: 'c1', code: 'A', subject_code: 'TOAN', seats_left: 3, upcoming: [] },
        { id: 'c2', code: 'B', subject_code: 'TOAN', seats_left: 3, upcoming: [] },
        { id: 'c3', code: 'C', subject_code: 'ANH', seats_left: 3, upcoming: [] },
      ],
    };
    expect(classChoices(o, 'e1').map((c) => c.id)).toEqual(['c2']);
  });
  it('môn ghi danh để trống thì lấy môn của lớp đang học (khác môn không hiện)', () => {
    const o: TaskOptions = {
      enrollments: [
        {
          id: 'e1',
          code: 'GD1',
          status_code: 'DANG_HOC',
          subject_code: null,
          class_id: 'c1',
          class_code: 'A',
          remaining_hours: 10,
        },
      ],
      hold_reasons: [],
      transfer_reasons: [],
      classes: [
        { id: 'c1', code: 'A', subject_code: 'ANH', seats_left: 3, upcoming: [] },
        { id: 'c2', code: 'B', subject_code: 'ANH', seats_left: 3, upcoming: [] },
        { id: 'c3', code: 'C', subject_code: 'TOAN', seats_left: 3, upcoming: [] },
      ],
    };
    expect(classChoices(o, 'e1').map((c) => c.id)).toEqual(['c2']);
  });
});

describe('Gia hạn bảo lưu (CSN-06b, R-GD-09)', () => {
  const enr = (id: string, status: string) => ({
    id,
    code: id,
    status_code: status,
    subject_code: null,
    class_id: null,
    class_code: null,
    remaining_hours: 5,
  });
  const options = {
    enrollments: [enr('a', 'DANG_HOC'), enr('b', 'BAO_LUU')],
    holds: [{ id: 'h1', enrollment_id: 'b', start_date: '2026-11-01', end_date: '2027-01-01' }],
    hold_reasons: [],
    transfer_reasons: [],
    classes: [],
  };
  const full = {
    ...EMPTY_BUSINESS_DRAFT,
    enrollmentId: 'b',
    reasonCode: 'THI',
    reason: 'Chưa thi xong',
    holdReturn: '2027-02-01',
    holdMode: 'GIA_HAN' as const,
  };
  it('Gia hạn chỉ cho ghi danh có bảo lưu đang chạy, Bảo lưu mới loại ghi danh đang bảo lưu', () => {
    expect(holdEnrollmentChoices(options, 'GIA_HAN').map((x) => x.id)).toEqual(['b']);
    expect(holdEnrollmentChoices(options, 'MOI').map((x) => x.id)).toEqual(['a']);
  });
  it('Mig 990: ghi danh Bảo lưu theo dữ liệu cũ, chưa có bảo lưu nào, được Bảo lưu mới; có bảo lưu đang chạy thì không', () => {
    const withLegacy = { ...options, enrollments: [...options.enrollments, enr('c', 'BAO_LUU')] };
    const legacy = new Map<string, string | null>([
      ['c', null],
      ['b', '2026-10-01'],
    ]);
    expect(holdEnrollmentChoices(withLegacy, 'MOI', legacy).map((x) => x.id)).toEqual(['a', 'c']);
    expect(holdEnrollmentChoices(withLegacy, 'MOI').map((x) => x.id)).toEqual(['a']);
  });
  it('Gia hạn gửi extends_hold_id của bản đang chạy; bảo lưu mới thì không', () => {
    expect(runningHold(options, 'b')?.id).toBe('h1');
    const payload = buildBusinessPayload('BAO_LUU', full, 'h1');
    expect(payload).toMatchObject({ extends_hold_id: 'h1', return_date: '2027-02-01' });
    // Gia hạn: ngày bắt đầu nối tiếp bản đang chạy, không gửi.
    expect(payload).not.toHaveProperty('start_date');
    expect(buildBusinessPayload('BAO_LUU', { ...full, holdMode: 'MOI' }, 'h1')).not.toHaveProperty(
      'extends_hold_id',
    );
  });
  it('Gia hạn chỉ đòi ngày học lại mới, không đòi ngày bắt đầu', () => {
    expect(validateBusinessDraft('BAO_LUU', full, true)).toEqual({});
    expect(validateBusinessDraft('BAO_LUU', { ...full, holdReturn: '' }, true).holdReturn).toBe(
      'Chọn ngày học lại.',
    );
  });
  it('Tiếp tục học: gửi resume, không đòi ngày, chỉ ghi danh có bảo lưu đang chạy', () => {
    const draft = { ...full, holdMode: 'TIEP_TUC' as const, holdReturn: '' };
    expect(validateBusinessDraft('BAO_LUU', draft, true)).toEqual({});
    expect(buildBusinessPayload('BAO_LUU', draft, 'h1')).toEqual({
      enrollment_id: 'b',
      reason_code: 'THI',
      note: 'Chưa thi xong',
      resume: true,
    });
    expect(holdEnrollmentChoices(options, 'TIEP_TUC').map((x) => x.id)).toEqual(['b']);
  });
});

describe('Phiếu Dừng học (CS-14, R-GD-16)', () => {
  const draft = {
    ...EMPTY_BUSINESS_DRAFT,
    enrollmentId: 'e1',
    reasonCode: 'CHUYEN',
    reason: 'Chuyển nhà',
    stopDate: '2026-11-23',
    moneyMode: 'GIU_SO_DU' as const,
  };
  it('cần ghi danh, lý do, ngày dừng và cách xử lý tiền; không đòi số tháng hay lớp', () => {
    expect(validateBusinessDraft('DUNG_HOC', draft, true)).toEqual({});
    expect(
      validateBusinessDraft('DUNG_HOC', { ...draft, enrollmentId: '' }, true).enrollmentId,
    ).toBe('Chọn ghi danh.');
    expect(validateBusinessDraft('DUNG_HOC', { ...draft, reasonCode: '' }, true).reasonCode).toBe(
      'Chọn lý do.',
    );
    expect(validateBusinessDraft('DUNG_HOC', { ...draft, stopDate: '' }, true).stopDate).toBe(
      'Chọn ngày dừng.',
    );
    expect(validateBusinessDraft('DUNG_HOC', { ...draft, moneyMode: '' }, true).moneyMode).toBe(
      'Chọn cách xử lý tiền còn lại.',
    );
  });
  it('payload gửi ghi danh, lý do, ghi chú, ngày dừng và cách xử lý tiền', () => {
    expect(buildBusinessPayload('DUNG_HOC', { ...draft, moneyMode: 'HOAN_TIEN' })).toEqual({
      enrollment_id: 'e1',
      reason_code: 'CHUYEN',
      note: 'Chuyển nhà',
      stop_date: '2026-11-23',
      money_mode: 'HOAN_TIEN',
    });
  });
  it('Chuyển phí cần thêm kiểu chuyển; payload mang kiểu chuyển và đơn nhận nếu có', () => {
    const fee = { ...draft, stopDate: '', moneyMode: '' as const };
    expect(validateBusinessDraft('CHUYEN_PHI', fee, true).kindCode).toBe('Chọn kiểu chuyển.');
    const ok = { ...fee, kindCode: 'SANG_MON' };
    expect(validateBusinessDraft('CHUYEN_PHI', ok, true)).toEqual({});
    expect(buildBusinessPayload('CHUYEN_PHI', ok)).toEqual({
      enrollment_id: 'e1',
      reason_code: 'CHUYEN',
      note: 'Chuyển nhà',
      kind_code: 'SANG_MON',
    });
    expect(buildBusinessPayload('CHUYEN_PHI', { ...ok, orderId: 'o1' })).toMatchObject({
      order_id: 'o1',
    });
  });
});

describe('phiếu Chuyển cơ sở (R-GD-10, R-CS-07; migration 568)', () => {
  const cs = { ...full, kindCode: 'CHUYEN_CO_SO' };
  it('chưa chọn cơ sở mới thì chặn; không đòi lớp mới và buổi bắt đầu', () => {
    const e = validateBusinessDraft('CHUYEN_LOP', cs, true);
    expect(e.destBranchId).toBeDefined();
    expect(e.toClassId).toBeUndefined();
    expect(e.startDate).toBeUndefined();
  });
  it('đã chọn cơ sở mới thì qua', () => {
    expect(validateBusinessDraft('CHUYEN_LOP', { ...cs, destBranchId: 'b2' }, true)).toEqual({});
  });
  it('payload gửi cơ sở đích, không gửi lớp mới', () => {
    const p = buildBusinessPayload('CHUYEN_LOP', { ...cs, destBranchId: 'b2', toClassId: 'x' });
    expect(p).toEqual({
      enrollment_id: 'e1',
      kind_code: 'CHUYEN_CO_SO',
      dest_branch_id: 'b2',
      reason_code: 'BAN_THI',
      note: 'Em tham gia đội tuyển.',
    });
  });
});

describe('phiếu Hoàn học phí tạo từ ticket (CSN06c, L9)', () => {
  const base = {
    ...EMPTY_BUSINESS_DRAFT,
    enrollmentId: 'gd1',
    reasonCode: 'CHUYEN_NOI_O',
    reason: 'Gia đình chuyển nhà',
  };
  it('thiếu hình thức hoàn thì chặn; hoàn một phần phải có số giờ lớn hơn 0', () => {
    expect(validateBusinessDraft('HOAN_PHI', base, true).refundKind).toBeDefined();
    const part = { ...base, refundKind: 'MOT_PHAN' as const };
    expect(validateBusinessDraft('HOAN_PHI', part, true).refundHours).toBeDefined();
    expect(
      validateBusinessDraft('HOAN_PHI', { ...part, refundHours: '0' }, true).refundHours,
    ).toBeDefined();
    expect(validateBusinessDraft('HOAN_PHI', { ...part, refundHours: '2,5' }, true)).toEqual({});
  });
  it('hoàn toàn bộ không gửi số giờ; hoàn một phần gửi giờ dạng số', () => {
    expect(
      buildBusinessPayload('HOAN_PHI', { ...base, refundKind: 'TOAN_BO', refundHours: '9' }),
    ).toEqual({
      enrollment_id: 'gd1',
      reason_code: 'CHUYEN_NOI_O',
      note: 'Gia đình chuyển nhà',
      kind: 'TOAN_BO',
    });
    expect(
      buildBusinessPayload('HOAN_PHI', { ...base, refundKind: 'MOT_PHAN', refundHours: '2,5' }),
    ).toMatchObject({ kind: 'MOT_PHAN', hours: 2.5 });
  });
  it('không gắn học sinh thì chặn tạo phiếu', () => {
    expect(validateBusinessDraft('HOAN_PHI', base, false).enrollmentId).toBeDefined();
  });
});

describe('D-23-50, D-23-51: ghi danh Chờ xếp lớp chỉ chọn được ở phiếu Hoàn học phí, Dừng học, Chuyển phí', () => {
  it('Hoàn học phí, Dừng học, Chuyển phí nhận Chờ xếp lớp', () => {
    expect(enrollmentSelectableFor('HOAN_PHI', 'CHO_XEP_LOP')).toBe(true);
    expect(enrollmentSelectableFor('DUNG_HOC', 'CHO_XEP_LOP')).toBe(true);
    expect(enrollmentSelectableFor('CHUYEN_PHI', 'CHO_XEP_LOP')).toBe(true);
  });
  it('Bảo lưu, Chuyển lớp ẩn Chờ xếp lớp, tình trạng khác vẫn chọn được', () => {
    for (const t of ['BAO_LUU', 'CHUYEN_LOP']) {
      expect(enrollmentSelectableFor(t, 'CHO_XEP_LOP')).toBe(false);
      expect(enrollmentSelectableFor(t, 'DANG_HOC')).toBe(true);
    }
  });
});

describe('Nhãn lớp mới (mig 1035, Soi UX CSKH)', () => {
  it('ghép mã, lịch, giáo viên, số chỗ còn', () => {
    expect(
      classOptionLabel({
        id: 'c1',
        code: 'CS9-TOAN-K08-A',
        subject_code: 'TOAN',
        seats_left: 3,
        upcoming: [],
        schedule_text: 'Thứ 4 18:00–19:30',
        teacher_names: 'Giáo viên giả',
      }),
    ).toBe('CS9-TOAN-K08-A · Thứ 4 18:00–19:30 · Giáo viên giả · còn 3 chỗ');
  });
  it('thiếu lịch, giáo viên, sĩ số tối đa thì bỏ phần đó', () => {
    expect(
      classOptionLabel({
        id: 'c1',
        code: 'A',
        subject_code: 'TOAN',
        seats_left: null,
        upcoming: [],
      }),
    ).toBe('A');
  });
});

describe('Xem trước phiếu Bảo lưu (Soi UX CSKH dòng 29, mig 1055)', () => {
  const base = { ...EMPTY_BUSINESS_DRAFT, enrollmentId: 'e1', holdMode: 'MOI' as const };
  it('chưa đủ ghi danh hoặc hai ngày thì không gọi máy chủ', () => {
    expect(holdPreviewArgs({ ...base, holdStart: '2026-12-29' }, null)).toBeNull();
    expect(holdPreviewArgs({ ...base, holdReturn: '2027-01-19' }, null)).toBeNull();
    expect(
      holdPreviewArgs(
        { ...base, enrollmentId: '', holdStart: '2026-12-29', holdReturn: '2027-01-19' },
        null,
      ),
    ).toBeNull();
    expect(
      holdPreviewArgs({ ...base, holdStart: '2027-01-19', holdReturn: '2027-01-19' }, null),
    ).toBeNull();
    expect(
      holdPreviewArgs(
        { ...base, holdMode: 'TIEP_TUC', holdStart: '2026-12-29', holdReturn: '2027-01-19' },
        null,
      ),
    ).toBeNull();
  });
  it('bảo lưu mới lấy ngày bắt đầu đã nhập; gia hạn lấy ngày học lại của bảo lưu đang chạy', () => {
    expect(
      holdPreviewArgs({ ...base, holdStart: '2026-12-29', holdReturn: '2027-01-19' }, null),
    ).toEqual({
      enrollmentId: 'e1',
      start: '2026-12-29',
      ret: '2027-01-19',
    });
    expect(
      holdPreviewArgs(
        { ...base, holdMode: 'GIA_HAN', holdReturn: '2027-02-09' },
        { end_date: '2027-01-19' },
      ),
    ).toEqual({ enrollmentId: 'e1', start: '2027-01-19', ret: '2027-02-09' });
  });
  it('câu xem trước ghi giờ giữ, số buổi và khoảng ngày', () => {
    const p = {
      hours_kept: 40,
      sessions_skipped: 4,
      first_date: '2026-12-29',
      last_date: '2027-01-19',
      schedule_until: '2027-03-01',
    };
    expect(holdPreviewText(p, '2027-01-26')).toBe('Giữ 40 giờ, nghỉ 4 buổi 29/12–19/01.');
  });
  it('không có buổi nào và ngày học lại sau lịch đã có thì nói rõ', () => {
    const p = {
      hours_kept: 1.5,
      sessions_skipped: 0,
      first_date: null,
      last_date: null,
      schedule_until: '2027-01-05',
    };
    expect(holdPreviewText(p, '2027-02-01')).toBe(
      'Giữ 1,5 giờ, không có buổi nào trong khoảng này (lịch lớp mới có tới 05/01/2027, buổi sau ngày này chưa tính).',
    );
  });
});

describe('ticketEnrollmentPrefill (soi cskh 36: chọn sẵn ghi danh của ticket)', () => {
  it('ghi danh của ticket nằm trong danh sách chọn được thì chọn sẵn', () => {
    expect(ticketEnrollmentPrefill(['a', 'b'], 'b')).toBe('b');
  });
  it('ticket không gắn ghi danh, hoặc ghi danh không chọn được: để trống', () => {
    expect(ticketEnrollmentPrefill(['a'], null)).toBe('');
    expect(ticketEnrollmentPrefill(['a'], undefined)).toBe('');
    expect(ticketEnrollmentPrefill(['a'], 'z')).toBe('');
  });
});
