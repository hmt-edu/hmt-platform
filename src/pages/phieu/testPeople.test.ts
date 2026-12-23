import { describe, expect, it } from 'vitest';
import type { ProspectStudent } from '../../features/prospect/prospectLogic';
import { studentOfTest } from './testPeople';

const em = (over: Partial<ProspectStudent>): ProspectStudent => ({
  id: 'e1',
  position: 1,
  student_id: 's1',
  student_code: 'HS000001',
  full_name: 'Em Giả A',
  birth_date: null,
  birth_year: 2014,
  school: 'THCS Giả A',
  self_rating: 'Khá',
  goal: 'Nắm chắc Hình học',
  ...over,
});
const opp = {
  students: [em({}), em({ id: 'e2', student_id: 's2', school: 'THCS Giả B' })],
  student_id: 's1',
  student_birth_date: null,
  student_birth_year: 2013,
  school: 'Trường ghi ở cơ hội',
  self_rating: null,
  goal: null,
};

describe('học sinh của phiếu trong cơ hội', () => {
  it('cơ hội nhiều em: lấy đúng em của phiếu, không lấy em đầu', () => {
    expect(studentOfTest(opp, 's2')?.school).toBe('THCS Giả B');
  });
  it('khối đang học theo đúng em của phiếu', () => {
    const students = [em({ grade: 7 }), em({ id: 'e2', student_id: 's2', grade: 9 })];
    expect(studentOfTest({ ...opp, students }, 's2')?.grade).toBe(9);
  });
  it('không có danh sách em: dùng ô của cơ hội khi đúng em', () => {
    expect(studentOfTest({ ...opp, students: [] }, 's1')?.birth_year).toBe(2013);
  });
  it('không khớp em nào thì không lấy thông tin của em khác', () => {
    expect(studentOfTest(opp, 's9')).toBeNull();
  });
});
