import { describe, expect, it } from 'vitest';
import {
  CRM_MENU,
  checkRoute,
  routeModes,
  routeTabs,
  sidebarEntries,
  visibleMenu,
  type MenuAccess,
} from './crmMenu';
import { activeSlug } from './menuTree';

const admin: MenuAccess = { can: () => true, canAnyModule: () => true, featureOn: () => true };
const group = (access: MenuAccess, id: string) => {
  const found = visibleMenu(CRM_MENU, access).find((g) => g.id === id);
  if (!found) throw new Error(`Không thấy nhóm ${id}`);
  return found;
};
const sidebar = (id: string) => sidebarEntries(group(admin, id)).map((e) => e.slug);

describe('menu đợt 1 (A-26-11)', () => {
  it('tách Bán hàng và Kế toán', () => {
    expect(sidebar('ban-hang')).toEqual(['bao-gia', 'don-hang']);
    expect(sidebar('ke-toan')).toEqual([
      'phieu-thu',
      'khoan-tien-vao',
      'cong-no',
      'phieu-chi',
      'so-du-khach-hang',
      'doi-soat-thu-tien',
    ]);
  });

  it.each([
    ['quan-tri/nhat-ky', 'quan-tri/nhat-ky-dang-nhap'],
    ['phieu-thu', 'cho-ke-toan-duyet'],
    ['tai-tuc', 'doi-chieu-tai-tuc'],
    ['phieu-nghiep-vu', 'phieu-chuyen-co-so-den'],
  ])('%s có tab %s; đường dẫn cũ vẫn mở được', (parent, child) => {
    const menu = visibleMenu(CRM_MENU, admin);
    expect(routeTabs(menu, parent).map((t) => t.slug)).toEqual([parent, child]);
    expect(routeTabs(menu, child).map((t) => t.slug)).toEqual([parent, child]);
    expect(checkRoute(CRM_MENU, child, admin).status).toBe('ok');
    expect(menu.flatMap(sidebarEntries).map((e) => e.slug)).not.toContain(child);
  });

  it('Đào tạo còn 5 mục; Buổi học và Điểm danh gom tab, đường dẫn cũ vẫn mở được (C-27-06)', () => {
    const menu = visibleMenu(CRM_MENU, admin);
    expect(sidebar('dao-tao')).toEqual(['ghi-danh', 'lop', 'buoi-hoc', 'diem-danh', 'sap-het-gio']);
    // 27/11 (A-27-17): bỏ tab Yêu cầu buổi, Chưa hoàn tất, Chờ xếp lớp; hai đường dẫn buổi vẫn mở được.
    for (const slug of ['ghi-danh', 'buoi-hoc', 'lich-tuan', 'yeu-cau-buoi', 'buoi-chua-done']) {
      expect(routeTabs(menu, slug)).toEqual([]);
    }
    for (const slug of ['yeu-cau-buoi', 'buoi-chua-done']) {
      expect(menu.flatMap(sidebarEntries).map((e) => e.slug)).not.toContain(slug);
    }
    // Lịch tuần là chế độ xem của Buổi học (C-27-07 3a), giữ đường dẫn và quyền riêng.
    for (const slug of ['buoi-hoc', 'lich-tuan']) {
      expect(routeModes(menu, slug).map((t) => t.label)).toEqual(['Danh sách', 'Lịch tuần']);
    }
    expect(routeModes(menu, 'yeu-cau-buoi')).toEqual([]);
    const noClass: MenuAccess = { ...admin, isAdmin: false, can: (m) => m !== 'CLASS' };
    expect(routeModes(visibleMenu(CRM_MENU, noClass), 'buoi-hoc')).toEqual([]);
    // Một màn «Điểm danh» (C-27-07 4c), tab trong màn.
    expect(routeTabs(menu, 'diem-danh')).toEqual([]);
    for (const slug of ['lich-tuan', 'yeu-cau-buoi', 'buoi-chua-done', 'diem-danh']) {
      expect(checkRoute(CRM_MENU, slug, admin).status).toBe('ok');
    }
  });

  it('thiếu quyền tab con thì không có thanh tab', () => {
    const viewOnly: MenuAccess = { ...admin, can: (_m, action) => action === 'XEM' };
    expect(routeTabs(visibleMenu(CRM_MENU, viewOnly), 'phieu-thu')).toEqual([]);
  });

  it('không thấy mục cha thì mục con hiện thành dòng menu', () => {
    const approverOnly: MenuAccess = {
      ...admin,
      can: (module, action) => module === 'TICKET' && action === 'DUYET',
    };
    const slugs = sidebarEntries(group(approverOnly, 'cham-soc')).map((e) => e.slug);
    expect(slugs).toContain('phieu-chuyen-co-so-den');
  });

  it('mục ẩn vẫn theo công tắc riêng: tắt Yêu cầu buổi thì đường dẫn bị chặn', () => {
    const off: MenuAccess = { ...admin, isAdmin: false, featureOn: (f) => f !== 'YEU_CAU_BUOI' };
    expect(checkRoute(CRM_MENU, 'yeu-cau-buoi', off).status).toBe('feature-off');
  });

  it('Sắp hết giờ ở cả Đào tạo và Chăm sóc khách hàng, vẫn theo công tắc Vận hành lớp', () => {
    expect(sidebar('cham-soc')).toContain('sap-het-gio');
    expect(sidebar('dao-tao')).toContain('sap-het-gio');
    const off: MenuAccess = { ...admin, featureOn: (f) => f !== 'VAN_HANH_LOP' };
    expect(checkRoute(CRM_MENU, 'sap-het-gio', off).status).toBe('feature-off');
  });

  it('Soi UX GD-07: đang ở Sắp hết giờ thì chỉ nhóm gốc (Chăm sóc khách hàng) sáng, lối tắt ở Đào tạo không sáng', () => {
    expect(activeSlug(group(admin, 'cham-soc'), '/crm/sap-het-gio')).toBe('sap-het-gio');
    expect(activeSlug(group(admin, 'dao-tao'), '/crm/sap-het-gio')).toBeNull();
  });

  it('Cấu hình và Quản trị chia nhóm con liền nhau; Lên khối ẩn khỏi menu (Q-124)', () => {
    const subs = (id: string) =>
      group(admin, id)
        .entries.map((e) => e.sub)
        .filter((s, i, all) => s !== all[i - 1]);
    // Q-197: Thông báo (CH-11) ở nhóm con Hệ thống cuối Cấu hình.
    expect(subs('cau-hinh')).toEqual(['Bán hàng', 'Đào tạo', 'Chăm sóc', 'Hệ thống']);
    expect(subs('quan-tri')).toEqual(['Tài khoản', 'Quyền', 'Hệ thống', 'Nhật ký', undefined]);
    expect(sidebar('quan-tri')).not.toContain('len-khoi-dau-nam');
    expect(sidebar('khach-hang')).toEqual(['phu-huynh', 'hoc-sinh']);
  });
});
