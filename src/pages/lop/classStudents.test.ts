import { describe, expect, it } from 'vitest';
import {
  EMPTY_CLASS_STUDENT_STATE,
  buildClassStudentFilters,
  classStudentSortParam,
  classTitleLabel,
} from './classStudents';
import { hasLeftClass, studentStateLabel } from './classStudentsConfig';

describe('LOP-09 học sinh của lớp', () => {
  it('bộ lọc: tìm, tình trạng, hình thức học', () => {
    expect(buildClassStudentFilters(EMPTY_CLASS_STUDENT_STATE)).toEqual({});
    expect(
      buildClassStudentFilters({
        ...EMPTY_CLASS_STUDENT_STATE,
        search: '  Hân ',
        quick: { state: ['DA_ROI'], delivery: ['OFF'] },
      }),
    ).toEqual({ search: 'Hân', state: ['DA_ROI'], delivery: ['OFF'] });
  });
  it('sắp xếp: mặc định theo tên; ngày vào mới nhất; giờ còn ít nhất', () => {
    expect(classStudentSortParam(null, null)).toBe('name_asc');
    expect(classStudentSortParam('start', 'desc')).toBe('start_desc');
    expect(classStudentSortParam('hours', 'asc')).toBe('hours_asc');
    expect(classStudentSortParam('start', 'asc')).toBe('name_asc');
  });
  it('tình trạng: đã rời thì Đã rời lớp (nhãn chung dòng 152), còn thì theo ngày vào lớp hoặc tình trạng ghi danh', () => {
    const name = (c: string) => (c === 'DANG_HOC' ? 'Đang học' : undefined);
    const start = '2026-01-05';
    expect(
      studentStateLabel(
        { start_date: start, end_date: '2026-10-01', enrollment_status: 'DANG_HOC' },
        name,
      ),
    ).toBe('Đã rời lớp');
    expect(
      studentStateLabel({ start_date: start, end_date: null, enrollment_status: 'DANG_HOC' }, name),
    ).toBe('Đang học');
    expect(
      studentStateLabel({ start_date: start, end_date: null, enrollment_status: 'X' }, name),
    ).toBe('X');
  });
  it('ghi danh Dừng nạp thiếu ngày dừng (left, không ngày rời) hiện Đã rời lớp, nhóm Đã rời (Tester 18:57 26/12)', () => {
    const row = { start_date: null, end_date: null, enrollment_status: 'DUNG', left: true };
    expect(studentStateLabel(row, () => 'Dừng học')).toBe('Đã rời lớp');
    expect(hasLeftClass(row)).toBe(true);
    expect(hasLeftClass({ end_date: null })).toBe(false);
  });
});

describe('classTitleLabel (tiêu đề LOP-09)', () => {
  const base = {
    subject_name: 'Đại số',
    subject_code: 'DAI',
    grade_code: 'K09',
    class_type_name: 'Cơ bản',
    level_name: 'A',
  };
  // Soi UX LOP-01 dòng 16 (khung SOI2_LOP01_*): một tên hiển thị cho danh sách, Kanban, trang Học sinh của lớp.
  it('«Đại số 9 Cơ bản A», cùng tên với danh sách và Kanban', () => {
    expect(classTitleLabel(base)).toBe('Đại số 9 Cơ bản A');
  });
  it('lớp riêng không có trình độ, có Cơ bản/Nâng cao của lớp riêng', () => {
    expect(classTitleLabel({ ...base, class_type_name: 'Lớp riêng', level_name: null })).toBe(
      'Đại số 9 Lớp riêng',
    );
    expect(
      classTitleLabel({
        ...base,
        class_type_name: 'Lớp riêng',
        private_type_name: 'Nâng cao',
        level_name: null,
      }),
    ).toBe('Đại số 9 Lớp riêng Nâng cao');
  });
  it('thiếu tên môn thì dùng mã môn', () => {
    expect(classTitleLabel({ ...base, subject_name: null })).toBe('DAI 9 Cơ bản A');
  });
});

describe('Tình trạng Bảo lưu theo dữ liệu cũ (mig 990)', () => {
  const name = () => 'Bảo lưu';
  it('có ngày dữ liệu cũ: «Bảo lưu (dữ liệu cũ) từ … · chưa có ngày học lại»', () => {
    expect(
      studentStateLabel(
        { start_date: '2026-01-05', end_date: null, enrollment_status: 'BAO_LUU' },
        name,
        '2026-11-02',
      ),
    ).toBe('Bảo lưu (dữ liệu cũ) từ 02/11/2026 · chưa có ngày học lại');
  });
  it('dữ liệu cũ không có ngày (Chat 00:23)', () => {
    expect(
      studentStateLabel(
        { start_date: '2026-01-05', end_date: null, enrollment_status: 'BAO_LUU' },
        name,
        null,
      ),
    ).toBe('Bảo lưu (dữ liệu cũ) · chưa có ngày bắt đầu và ngày học lại');
  });
  it('không phải dữ liệu cũ: tên tình trạng như cũ', () => {
    expect(
      studentStateLabel(
        { start_date: '2026-01-05', end_date: null, enrollment_status: 'BAO_LUU' },
        name,
      ),
    ).toBe('Bảo lưu');
  });
});

describe('LOP-09 lọc «Cần kiểm giờ» (mig 1112, Q-192)', () => {
  it('chip «Cần kiểm giờ» gửi hours_check = true', () => {
    expect(
      buildClassStudentFilters({ ...EMPTY_CLASS_STUDENT_STATE, quick: { hcheck: ['1'] } }),
    ).toEqual({ hours_check: true });
  });
  it('không chọn chip thì không gửi lọc', () => {
    expect(
      buildClassStudentFilters({ ...EMPTY_CLASS_STUDENT_STATE, quick: { hcheck: [] } }),
    ).toEqual({});
  });
});
