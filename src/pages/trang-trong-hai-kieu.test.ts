// Soát trạng thái trống (Chat 01:05 25/12, luật UX-I01): rỗng phải có tiêu đề, câu bước tiếp và một nút việc kế.
// Lọc không ra thì ListScreen tự hiện «Xoá bộ lọc»; còn trống lần đầu thì màn phải tự đưa nút.
// Lỗi cũ: mười danh sách có nút Tạo ở thanh trên nhưng khung trống không có nút. Lead chỉ ghi «Khi có lead, danh sách sẽ hiện ở đây».
// Lớp, Người dùng ghi «trong bộ lọc này» dù đang không lọc gì.
// Lịch dạy GV lọc không ra mà không có nút xoá lọc. Chấm bài nộp, mục Đã chấm rỗng chỉ có một dòng tiêu đề.
import { describe, expect, it } from 'vitest';
import lead from './lead/LeadListPage.tsx?raw';
import opportunity from './co-hoi/OpportunityListPage.tsx?raw';
import klass from './lop/ClassListPage.tsx?raw';
import user from './nguoi-dung/UserListPage.tsx?raw';
import profile from './ho-so-day/TeachingProfilePage.tsx?raw';
import frame from './khung-chuong-trinh/CurriculumFramePage.tsx?raw';
import pkg from './goi-ban/PackageListPage.tsx?raw';
import campaign from './chien-dich/CampaignPage.tsx?raw';
import upsale from './tai-tuc/UpsaleListPage.tsx?raw';
import holiday from './ngay-nghi/HolidayPage.tsx?raw';
import schedule from './gv/TeacherSchedulePage.tsx?raw';
import grading from './gv/LmsGradingListPage.tsx?raw';
import assignments from './hoc/StudentAssignmentsPage.tsx?raw';

/** Đoạn emptyMessage của màn (tới dấu đóng của prop, đủ để thấy title, hint, action). */
function emptyBlock(source: string): string {
  const at = source.indexOf('emptyMessage=');
  expect(at).toBeGreaterThan(-1);
  return source.slice(at, at + 900);
}

describe('Trống lần đầu: danh sách có nút Tạo thì khung trống cũng có nút', () => {
  const cases: [string, string, string][] = [
    ['Lead', lead, 'Tạo lead'],
    ['Cơ hội', opportunity, 'Tạo cơ hội'],
    ['Lớp', klass, 'Tạo lớp'],
    ['Người dùng', user, 'Tạo người dùng'],
    ['Hồ sơ dạy', profile, 'Tạo hồ sơ'],
    ['Khung chương trình', frame, 'Tạo bản mới'],
    ['Gói bán', pkg, 'Tạo gói'],
    ['Chiến dịch', campaign, 'Tạo chiến dịch'],
    ['Tái tục', upsale, 'Tạo phiếu tái tục'],
    ['Ngày nghỉ', holiday, 'Thêm ngày nghỉ'],
  ];
  it.each(cases)('%s', (_name, source, label) => {
    expect(emptyBlock(source)).toMatch(new RegExp(`action:[\\s\\S]*label: '${label}'`));
  });

  it('Lead không còn câu chung chung không nói bước tiếp', () => {
    expect(lead).not.toContain('Khi có lead, danh sách sẽ hiện ở đây.');
  });

  it('Lớp, Người dùng không ghi «trong bộ lọc này» ở trống lần đầu', () => {
    expect(emptyBlock(klass)).not.toContain('bộ lọc này');
    expect(emptyBlock(user)).not.toContain('bộ lọc này');
  });
});

describe('Lọc không ra ở màn tự vẽ khung trống: có nút gỡ lọc', () => {
  it('Lịch dạy (lịch ngày, tuần, tháng): Xoá bộ lọc giữ khoảng ngày đang xem', () => {
    expect(schedule).toContain(
      'setListState({ ...clearFilters(listState), datePreset: listState.datePreset })',
    );
  });

  it('Lịch dạy (danh sách tuần): ô tìm không ra có nút Xoá ô tìm', () => {
    expect(schedule).toMatch(/onClick=\{\(\) => onSearch\(''\)\}>\s*Xoá ô tìm/);
  });

  it('Chấm bài nộp: mục lọc rỗng có câu giải thích và nút về Tất cả', () => {
    expect(grading).not.toContain(
      '<StateView kind="empty" title="Không có em nào trong mục này" />',
    );
    expect(grading).toMatch(/setFilter\('TAT_CA'\)\}>Xem tất cả bài nộp/);
  });

  it('Bài tập (cổng Học tập): mỗi mục rỗng có câu bước tiếp', () => {
    expect(assignments.match(/hint: '/g)?.length).toBe(3);
    expect(assignments).toContain('{GROUPS.find((g) => g.value === group)?.hint}');
  });
});
