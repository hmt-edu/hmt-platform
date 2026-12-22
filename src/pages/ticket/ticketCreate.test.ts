import { describe, expect, it } from 'vitest';
import {
  EMPTY_TICKET_DRAFT,
  buildCreatePayload,
  groupsOf,
  subgroupsOf,
  validateTicketDraft,
} from './ticketCreate';
import type { TicketCategory } from './useTicketData';

const cat = (over: Partial<TicketCategory>): TicketCategory => ({
  code: 'C',
  name: 'C',
  kind: 'SUBGROUP',
  parent_code: 'G',
  ticket_type: 'DN',
  default_priority: null,
  requires_student: false,
  ...over,
});

describe('Tạo ticket: kiểm biểu mẫu (AS-02, AS-10)', () => {
  it('trống thì báo đủ ô bắt buộc', () => {
    const e = validateTicketDraft(EMPTY_TICKET_DRAFT, null);
    expect(Object.keys(e).sort()).toEqual([
      'categoryCode',
      'channel',
      'description',
      'parentId',
      'title',
    ]);
  });
  it('nhóm con cần học sinh thì chặn khi chưa chọn', () => {
    const d = {
      ...EMPTY_TICKET_DRAFT,
      title: 'a',
      channel: 'x',
      parentId: 'p',
      categoryCode: 'C',
      description: 'd',
    };
    expect(validateTicketDraft(d, cat({ requires_student: true })).studentId).toBeDefined();
    expect(validateTicketDraft({ ...d, studentId: 's' }, cat({ requires_student: true }))).toEqual(
      {},
    );
  });
  it('nhóm theo loại; nhóm con theo nhóm cha', () => {
    const all = [
      cat({ code: 'G', kind: 'GROUP', parent_code: null }),
      cat({ code: 'H', kind: 'GROUP', parent_code: null, ticket_type: 'KN' }),
      cat({ code: 'S1' }),
    ];
    expect(groupsOf(all, 'DN').map((c) => c.code)).toEqual(['G']);
    expect(subgroupsOf(all, 'G').map((c) => c.code)).toEqual(['S1']);
  });
  it('payload bỏ học sinh và mức độ khi để trống', () => {
    const p = buildCreatePayload({ ...EMPTY_TICKET_DRAFT, title: ' T ', description: ' D ' });
    expect(p).toMatchObject({ title: 'T', description: 'D' });
    expect(p).not.toHaveProperty('student_id');
    expect(p).not.toHaveProperty('priority_code');
  });
});

describe('Tạo ticket: nhóm con có nghiệp vụ trên ghi danh phải gắn ghi danh (soi UX CSKH 22/12, R-CS-09)', () => {
  const full = {
    ...EMPTY_TICKET_DRAFT,
    title: 'T',
    channel: 'GOI',
    parentId: 'p',
    categoryCode: 'C',
    description: 'M',
  };
  it('Chuyển lớp, Bảo lưu: thiếu học sinh và ghi danh thì chặn', () => {
    for (const business_type of ['CHUYEN_LOP', 'BAO_LUU']) {
      const e = validateTicketDraft(full, cat({ business_type }));
      expect(e.studentId).toBeDefined();
      expect(e.enrollmentId).toBe('Nhóm con có nghiệp vụ bắt buộc chọn ghi danh.');
    }
  });
  it('đủ học sinh và ghi danh thì qua; payload gửi enrollment_id, class_id', () => {
    const draft = { ...full, studentId: 's', enrollmentId: 'e', classId: 'l' };
    expect(validateTicketDraft(draft, cat({ business_type: 'BAO_LUU' }))).toEqual({});
    expect(buildCreatePayload(draft)).toMatchObject({
      student_id: 's',
      enrollment_id: 'e',
      class_id: 'l',
    });
  });
  it('Cập nhật hồ sơ, nhóm con thường: không bắt ghi danh; payload không có khoá ghi danh', () => {
    expect(validateTicketDraft(full, cat({ business_type: 'CAP_NHAT_HO_SO' }))).toEqual({});
    expect(validateTicketDraft(full, cat({}))).toEqual({});
    expect(buildCreatePayload(full)).not.toHaveProperty('enrollment_id');
  });
});
