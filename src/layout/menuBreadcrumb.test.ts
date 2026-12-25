// Đường dẫn dựng từ menu (tách khỏi CrmShell). Soi UX Đào tạo dòng 164: tab của Buổi học có mục cha «Buổi học»;
// trang Tạo yêu cầu củng cố có mục «Yêu cầu buổi».
import { describe, expect, it } from 'vitest';
import { CRM_MENU } from '../nav/crmMenu';
import { menuBreadcrumb } from './menuBreadcrumb';

const labels = (path: string, tail: string | null = null) =>
  menuBreadcrumb(CRM_MENU, tail, path).map((c) => c.label);

describe('menuBreadcrumb', () => {
  it('tab của Buổi học: Đào tạo › Buổi học › Yêu cầu buổi', () => {
    expect(labels('/crm/yeu-cau-buoi')).toEqual(['Đào tạo', 'Buổi học', 'Yêu cầu buổi']);
  });
  it('trang con: mục cha là Yêu cầu buổi, mục cuối là tên trang; không có mục trống', () => {
    const crumbs = labels('/crm/yeu-cau-buoi/tao-cung-co', 'Tạo yêu cầu buổi củng cố');
    expect(crumbs).toEqual(['Đào tạo', 'Yêu cầu buổi', 'Tạo yêu cầu buổi củng cố']);
    expect(crumbs.every((l) => l.trim() !== '')).toBe(true);
  });
  // Tester 18:25 25/12: đường dẫn trên cùng của /crm/thong-bao thiếu «Thông báo».
  it('danh sách Thông báo (ngoài menu): đường dẫn là «Thông báo», không phải «CRM»', () => {
    expect(labels('/crm/thong-bao')).toEqual(['Thông báo']);
  });
  it('Cấu hình › Thông báo vẫn theo menu', () => {
    expect(labels('/crm/cau-hinh/thong-bao').at(-1)).toBe('Thông báo');
    expect(labels('/crm/cau-hinh/thong-bao').length).toBeGreaterThan(1);
  });
});
