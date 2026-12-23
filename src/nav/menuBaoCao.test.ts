// 14.6 (anh chốt 20:23 21/12): nhóm Báo cáo chỉ còn một mục «Báo cáo» mở khung Báo cáo Khối Kinh doanh ở tab mới;
// các báo cáo cũ chỉ ẩn khỏi menu, đường dẫn vẫn mở được.
import { describe, expect, it } from 'vitest';
import { ALL_BRANCHES, buildAccess } from './access';
import type { AccessData } from './accessData';
import { CRM_MENU, checkRoute, sidebarEntries, visibleMenu } from './crmMenu';

const CS5 = { id: 'b5', code: 'CS5', name: 'Cơ sở 5', is_office: false };

function accessFor(modules: string[]) {
  const data: AccessData = {
    permissions: modules.map((module_code) => ({
      role_code: 'R',
      module_code,
      action_code: 'XEM',
      scope_code: 'CO_SO',
    })),
    roles: [{ code: 'R', name: 'Vai trò thử', default_scope: 'CO_SO', portals: ['crm'] }],
    branches: [CS5],
    features: [{ module_code: 'BAO_CAO', branch_id: 'b5', enabled: true }],
  };
  return buildAccess(data, { roles: ['R'], branchCode: 'CS5' }, ALL_BRANCHES);
}

/** Dòng menu nhóm Báo cáo người dùng thấy trên thanh bên. */
function reportRows(modules: string[]) {
  const group = visibleMenu(CRM_MENU, accessFor(modules)).find((g) => g.id === 'bao-cao');
  return group ? sidebarEntries(group) : [];
}

describe('menu Báo cáo một mục, mở tab mới (14.6)', () => {
  it('Trưởng cơ sở (Tổng quan + Chi tiết cơ sở + Báo cáo cũ): chỉ một dòng «Báo cáo» mở tab mới', () => {
    const rows = reportRows(['BC_KD_TONG_QUAN', 'BC_KD_CO_SO', 'REPORT']);
    expect(rows.map((e) => e.label)).toEqual(['Báo cáo']);
    expect(rows[0]?.slug).toBe('bao-cao-kd');
    expect(rows[0]?.newTab).toBe(true);
  });

  it('nhân viên chỉ có Chi tiết cơ sở vẫn thấy mục «Báo cáo»', () => {
    expect(reportRows(['BC_KD_CO_SO']).map((e) => e.label)).toEqual(['Báo cáo']);
  });

  it('chặn: Kế toán (không có quyền Báo cáo Kinh doanh) không thấy mục, kể cả khi có quyền báo cáo cũ', () => {
    expect(reportRows([])).toEqual([]);
    expect(reportRows(['REPORT'])).toEqual([]);
  });

  it('báo cáo cũ chỉ ẩn khỏi menu: đường dẫn vẫn mở được với người có quyền', () => {
    const access = accessFor(['REPORT', 'BC_KD_TONG_QUAN', 'BC_KD_CO_SO']);
    for (const slug of [
      'bao-cao/tong-quan',
      'bao-cao/giao-vien-tre-han',
      'bao-cao/gio-day',
      'bao-cao-kd/tong-quan',
      'bao-cao-kd/co-so',
    ])
      expect(checkRoute(CRM_MENU, slug, access).status).toBe('ok');
  });
});
