import { describe, expect, it } from 'vitest';
import {
  askCskhUrl,
  prefillTitle,
  sessionLabel,
  ticketStageCurrent,
  categoryPath,
  scopeText,
  filterCount,
  groupByStatus,
  studentRequiredHint,
  groupsOf,
  natureText,
  statusName,
  statusTone,
  typeName,
  validateTicket,
  type TicketCategory,
} from './ticketLogic';

const cat = (over: Partial<TicketCategory>): TicketCategory => ({
  code: 'GV_01_05',
  name: 'Học sinh nghỉ nhiều',
  group_code: 'GV_01',
  group_name: 'Học sinh',
  nature_code: 'HO_TRO',
  requires_student: true,
  requires_class: true,
  ...over,
});

describe('GV-14 ticketLogic', () => {
  it('Sửa sau Hoàn thành (C-30-23): bắt buộc lớp, buổi, học sinh', () => {
    const e = validateTicket({
      groupCode: 'GV_11',
      category: cat({ code: 'GV_11_02', edit_target: 'NHAN_XET' }),
      classId: '',
      studentId: '',
      sessionId: '',
      title: 'x',
      description: 'x',
    });
    expect(Object.keys(e).sort()).toEqual(['class', 'session', 'student']);
  });

  it('câu bắt buộc học sinh lấy theo danh mục', () => {
    expect(
      studentRequiredHint([
        cat({ code: 'a', name: 'Học kém', requires_student: true }),
        cat({ code: 'b', name: 'Khác', requires_student: false }),
      ]),
    ).toBe('Bắt buộc với nhóm con «Học kém».');
  });

  it('tên loại, tình trạng, tính chất', () => {
    expect(typeName('GV')).toBe('Ticket giáo viên');
    expect(typeName('KN')).toBe('Khiếu nại');
    expect(statusName('DANG_XU_LY')).toBe('Đang xử lý');
    expect(statusName('LA')).toBe('LA');
    expect(statusTone('MOI')).toBe('brand');
    expect(statusTone('CHO_THONG_TIN')).toBe('info');
    expect(statusTone('DA_XU_LY')).toBe('success');
    expect(statusTone('DA_DONG')).toBe('neutral');
    expect(natureText('HO_TRO')).toBe('Cần hỗ trợ');
    expect(natureText('PHAN_ANH')).toBe('Phản ánh');
    expect(natureText(null)).toBe('Chưa xếp');
  });
  it('validateTicket: thiếu nhóm, nhóm con, tiêu đề, mô tả', () => {
    expect(
      validateTicket({
        groupCode: '',
        category: undefined,
        classId: '',
        studentId: '',
        title: ' ',
        description: '',
      }),
    ).toEqual({
      group: 'Chọn nhóm.',
      category: 'Chọn nhóm con.',
      title: 'Nhập tiêu đề.',
      description: 'Mô tả là bắt buộc.',
    });
  });
  it('validateTicket: lớp và học sinh bắt buộc theo nhóm con', () => {
    const base = { groupCode: 'GV_01', title: 't', description: 'd' };
    expect(validateTicket({ ...base, category: cat({}), classId: '', studentId: '' })).toEqual({
      class: 'Nhóm con này bắt buộc chọn lớp.',
      student: 'Nhóm con này bắt buộc chọn học sinh.',
    });
    expect(
      validateTicket({
        ...base,
        category: cat({ requires_student: false, requires_class: false }),
        classId: '',
        studentId: '',
      }),
    ).toEqual({});
    expect(validateTicket({ ...base, category: cat({}), classId: 'c', studentId: 's' })).toEqual(
      {},
    );
  });
  it('groupsOf: nhóm không trùng, giữ thứ tự', () => {
    expect(
      groupsOf([
        cat({}),
        cat({ code: 'GV_01_06' }),
        cat({ code: 'GV_02_01', group_code: 'GV_02', group_name: 'Phụ huynh' }),
      ]),
    ).toEqual([
      { code: 'GV_01', name: 'Học sinh' },
      { code: 'GV_02', name: 'Phụ huynh' },
    ]);
  });
});

describe('bảng Hỗ trợ GV2-06', () => {
  it('dòng Nhóm › Nhóm con, bỏ phần trống', () => {
    expect(categoryPath({ group_name: 'Học sinh', category_name: 'Nghỉ nhiều' })).toBe(
      'Học sinh › Nghỉ nhiều',
    );
    expect(categoryPath({ group_name: null, category_name: 'Khác' })).toBe('Khác');
    expect(categoryPath({ group_name: null, category_name: null })).toBeNull();
  });
  it('Lớp · Học sinh', () => {
    expect(scopeText({ class_code: 'K09', student_name: 'An' })).toBe('K09 · An');
    expect(scopeText({ class_code: null, student_name: null })).toBeNull();
  });
});

describe('Chip lọc, Kanban (GV2-06, migration 750)', () => {
  const counts = { MOI: 1, DA_GIAO: 2, DANG_XU_LY: 3, CHO_THONG_TIN: 4, DA_XU_LY: 5, DA_DONG: 6 };
  it('số trên chip = tổng các trạng thái của chip', () => {
    expect(filterCount('DANG_MO', counts)).toBe(10);
    expect(filterCount('CHO_THONG_TIN', counts)).toBe(4);
    expect(filterCount('CHO_XAC_NHAN', counts)).toBe(5);
    expect(filterCount('DANG_MO', undefined)).toBe(0);
  });
  it('gom dòng theo trạng thái, giữ thứ tự', () => {
    const rows = [
      { id: 'a', status_code: 'MOI' },
      { id: 'b', status_code: 'DA_XU_LY' },
      { id: 'c', status_code: 'MOI' },
    ] as Parameters<typeof groupByStatus>[0];
    const g = groupByStatus(rows);
    expect(g.MOI!.map((r) => r.id)).toEqual(['a', 'c']);
    expect(g.DA_XU_LY!.map((r) => r.id)).toEqual(['b']);
  });
  it('cột «Lớp, buổi, học sinh» có buổi khi yêu cầu gắn buổi', () => {
    expect(
      scopeText({
        class_code: 'K08',
        student_name: 'An',
        session: { session_id: 's', session_no: 1, session_date: '2026-11-30' },
      }),
    ).toBe('K08 · Buổi 1 · 30/11 · An');
  });
});

describe('GV2-06 chi tiết và Tạo yêu cầu (C-30-33)', () => {
  it('thanh 5 bước: Chờ thông tin tô ở Đang xử lý (nhánh phụ), trạng thái khác giữ nguyên', () => {
    expect(ticketStageCurrent('CHO_THONG_TIN')).toBe('DANG_XU_LY');
    expect(ticketStageCurrent('DA_XU_LY')).toBe('DA_XU_LY');
  });
  it('dòng Buổi: «Buổi 3 · 28/11/2026»; không có số buổi thì chỉ ngày', () => {
    expect(sessionLabel({ session_no: 3, session_date: '2026-11-28' })).toBe('Buổi 3 · 28/11/2026');
    expect(sessionLabel({ session_no: null, session_date: '2026-11-28' })).toBe('28/11/2026');
  });
  it('Nhờ CSKH liên hệ: đường dẫn điền sẵn lớp, học sinh, nhóm con', () => {
    expect(askCskhUrl('c1', 's1')).toBe(
      '/gv/ho-tro/tao?class_id=c1&student_id=s1&nhom_con=GV_01_10&tu=ho-so',
    );
  });
  it('câu điền sẵn theo màn đã mở; không rõ màn thì câu chung', () => {
    expect(prefillTitle('ho-so')).toBe('Điền sẵn từ Hồ sơ học sinh.');
    expect(prefillTitle('lop')).toBe('Điền sẵn từ Lớp học.');
    expect(prefillTitle(null)).toBe('Điền sẵn từ màn thầy cô vừa mở.');
  });
});
