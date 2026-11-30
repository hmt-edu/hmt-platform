import { describe, expect, it } from 'vitest';
import { changedEntry, clearDraft, getDraft, setDraftField } from './opsDraft';

const saved = { contact_reason_code: null, ops_note: null };

describe('nháp chung Lý do liên hệ và Ghi chú (Ra soát RS-30-06)', () => {
  it('chọn «Khác» khi đã gõ ghi chú: một lần Lưu gửi cả hai', () => {
    expect(changedEntry({ contact_reason_code: 'KHAC', note: ' Gọi lại ' }, saved)).toEqual({
      contact_reason_code: 'KHAC',
      note: 'Gọi lại',
    });
  });
  it('ô không đổi so với bản đã lưu thì không gửi', () => {
    expect(
      changedEntry(
        { contact_reason_code: 'KHAC', note: 'Mới' },
        { contact_reason_code: 'KHAC', ops_note: 'Cũ' },
      ),
    ).toEqual({ note: 'Mới' });
    expect(changedEntry({}, saved)).toEqual({});
  });
  it('nháp theo từng dòng, xoá sau khi lưu', () => {
    setDraftField('b:1', 'note', 'x');
    setDraftField('b:2', 'contact_reason_code', 'KHAC');
    expect(getDraft('b:1')).toEqual({ note: 'x' });
    clearDraft('b:1');
    expect(getDraft('b:1')).toEqual({});
    expect(getDraft('b:2')).toEqual({ contact_reason_code: 'KHAC' });
    setDraftField('b:2', 'contact_reason_code', undefined);
    expect(getDraft('b:2')).toEqual({});
  });
});
