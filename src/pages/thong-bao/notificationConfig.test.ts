// Q-197 Cấu hình › Thông báo: luật của hộp Sửa (Chat 13:41 25/12).
import { describe, expect, it } from 'vitest';
import {
  draftChanged,
  draftError,
  draftOf,
  recipientLabels,
  type NotificationKindConfig,
} from './notificationConfig';

const base: NotificationKindConfig = {
  kind: 'CO_HOI_MOI',
  name: 'Cơ hội mới',
  is_enabled: true,
  recipient_rule: 'NGUOI_PHU_TRACH',
  recipient_rule_name: 'Người phụ trách',
  recipient_roles: ['BRANCH_MANAGER', 'SALES'],
  recipient_role_names: ['Quản lý cơ sở', 'Tư vấn tuyển sinh'],
  roles_editable: true,
  play_sound: true,
  sound_code: 'CHUONG',
  sound_name: 'Chuông',
  is_mandatory: false,
  updated_at: '2026-12-25T06:00:00Z',
  updated_by_name: 'Quản trị (giả)',
};
const assigned: NotificationKindConfig = {
  ...base,
  kind: 'GIAO_CO_HOI',
  name: 'Được giao cơ hội',
  recipient_rule: 'NGUOI_DUOC_GIAO',
  recipient_rule_name: 'Người được giao',
  recipient_roles: [],
  recipient_role_names: [],
  roles_editable: false,
};

describe('hộp Sửa loại thông báo', () => {
  it('chưa đổi gì: chưa cho Lưu', () => {
    expect(draftChanged(base, draftOf(base))).toBe(false);
  });
  it('đổi tiếng, tắt kêu, đổi vai: có thay đổi; thứ tự vai không tính', () => {
    expect(draftChanged(base, { ...draftOf(base), sound_code: 'GAP' })).toBe(true);
    expect(draftChanged(base, { ...draftOf(base), play_sound: false })).toBe(true);
    expect(draftChanged(base, { ...draftOf(base), recipient_roles: ['SALES'] })).toBe(true);
    expect(
      draftChanged(base, { ...draftOf(base), recipient_roles: ['SALES', 'BRANCH_MANAGER'] }),
    ).toBe(false);
  });
  it('loại gửi theo vai mà bỏ hết vai: bị chặn', () => {
    expect(draftError(base, { ...draftOf(base), recipient_roles: [] })).toBe(
      'Chọn ít nhất một vai nhận.',
    );
  });
  it('loại gửi đích danh không có vai: lưu được', () => {
    expect(draftError(assigned, { ...draftOf(assigned), play_sound: false })).toBeNull();
  });
  it('loại bắt buộc không tắt được', () => {
    const mandatory = { ...base, is_mandatory: true };
    expect(draftError(mandatory, { ...draftOf(mandatory), is_enabled: false })).toBe(
      'Loại bắt buộc không tắt được.',
    );
  });
  it('đổi Bắt buộc là có thay đổi (Chat 14:42: Quản trị sửa được)', () => {
    expect(draftChanged(base, { ...draftOf(base), is_mandatory: true })).toBe(true);
  });
});

describe('cột Vai nhận', () => {
  it('loại gửi theo vai: tên các vai', () => {
    expect(recipientLabels(base)).toEqual(['Quản lý cơ sở', 'Tư vấn tuyển sinh']);
  });
  it('loại gửi đích danh: chữ cố định của luật nhận', () => {
    expect(recipientLabels(assigned)).toEqual(['Người được giao']);
  });
});
