import { describe, expect, it } from 'vitest';
import {
  priorityPlaceholder,
  EMPTY_TICKET_DRAFT,
  buildCreatePayload,
  groupsOf,
  needsEnrollment,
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

describe('Tạo ticket: ghi danh nhắc, không chặn (soi UX CSKH 22/12, Chat 23:18 phương án b)', () => {
  const full = {
    ...EMPTY_TICKET_DRAFT,
    title: 'T',
    channel: 'GOI',
    parentId: 'p',
    categoryCode: 'C',
    description: 'M',
    studentId: 's',
  };
  it('nhóm con Chuyển lớp, Bảo lưu: thiếu ghi danh vẫn qua kiểm form', () => {
    expect(validateTicketDraft(full, cat({ business_type: 'CHUYEN_LOP' }))).toEqual({});
    expect(validateTicketDraft(full, cat({ business_type: 'BAO_LUU' }))).toEqual({});
  });
  it('nhắc ghi danh chỉ với nghiệp vụ trên ghi danh', () => {
    expect(needsEnrollment(cat({ business_type: 'HOAN_PHI' }))).toBe(true);
    expect(needsEnrollment(cat({ business_type: 'CAP_NHAT_HO_SO' }))).toBe(false);
    expect(needsEnrollment(cat({}))).toBe(false);
  });
  it('có ghi danh thì payload gửi enrollment_id, class_id; không có thì không gửi', () => {
    expect(buildCreatePayload({ ...full, enrollmentId: 'e', classId: 'l' })).toMatchObject({
      enrollment_id: 'e',
      class_id: 'l',
    });
    expect(buildCreatePayload(full)).not.toHaveProperty('enrollment_id');
  });
});

// Soi UX CS-03 dòng 15: ô Mức độ ghi «Theo nhóm con» mà không nói mức gì.
describe('chữ mờ ô Mức độ', () => {
  it('có mức mặc định của nhóm con thì ghi tên mức; chưa chọn nhóm con thì «Chọn nhóm con trước»', () => {
    expect(priorityPlaceholder('Thường')).toBe('Thường (theo nhóm con)');
    // Soi UX CSKH 15: chưa chọn nhóm con thì không để «Theo nhóm con» trống nghĩa.
    expect(priorityPlaceholder(null)).toBe('Chọn nhóm con trước');
  });
});
