import { describe, expect, it } from 'vitest';
import { applyFilters, buildGroupTree } from '../../list/state';
import type { ListState } from '../../list/types';
import { scheduleListConfig, scheduleSearchText } from './scheduleListFilters';
import { initialScheduleState } from './scheduleListLogic';
import type { MySession } from './todayLogic';

const session = (over: Partial<MySession>): MySession => ({
  session_id: 's1',
  class_id: 'c1',
  class_code: 'TOAN-K08',
  subject_name: 'Toán',
  session_no: 1,
  session_date: '2026-11-30',
  start_time: '18:00:00',
  end_time: '19:30:00',
  type_code: 'CHINH',
  session_type_name: 'Buổi chính',
  status_code: 'DA_CHOT',
  my_role: 'GIAO_VIEN',
  has_content: false,
  deadline_at: '2026-12-01T05:00:00+07:00',
  pending_reason: null,
  ...over,
});

const rows = [
  session({
    labels: [{ code: 'CON_THIEU', text: 'Còn thiếu', tone: 'warning' }],
    fields: {
      work: { code: 'CON_THIEU', text: 'Còn thiếu: Nhận xét 1/5', tone: 'warning' },
      deadline: { code: 'QUA_HAN', text: 'Quá hạn', tone: 'danger' },
      class_report: { code: 'CHUA_XUAT', text: 'Chưa xuất', tone: 'warning' },
      attendance_match: { code: 'LECH', text: 'Lệch 2 em', tone: 'warning' },
      substitute: true,
    },
  }),
  session({
    session_id: 's2',
    class_code: 'ANH-K07',
    subject_name: 'Tiếng Anh',
    status_code: 'NHAP',
    my_role: 'TRO_GIANG',
    room_name: 'P201',
    teacher_name: 'Cô Lan',
    branch_name: 'Cơ sở A',
    delivery_mode_code: 'ONL',
    delivery_mode_name: 'Online',
    class_type_code: 'LR',
  }),
];

const EMPTY: ListState = {
  search: '',
  quick: {},
  conditions: [],
  group: [],
  columns: [],
  dateField: '',
  datePreset: '',
};

const run = (patch: Partial<ListState>) => {
  const state = { ...EMPTY, ...patch };
  const config = scheduleListConfig([], rows, state);
  return {
    config,
    ids: applyFilters(rows, state, config, scheduleSearchText).map((r) => r.session_id),
  };
};

describe('Lọc mở rộng Lịch dạy (GV2-03_loc_mo_rong)', () => {
  it('cùng nhóm là HOẶC, khác nhóm là VÀ', () => {
    expect(run({ quick: { class: ['TOAN-K08', 'ANH-K07'] } }).ids).toEqual(['s1', 's2']);
    expect(run({ quick: { class: ['TOAN-K08', 'ANH-K07'], role: ['TRO_GIANG'] } }).ids).toEqual([
      's2',
    ]);
    expect(run({ quick: { work: ['CON_THIEU'] } }).ids).toEqual(['s1']);
  });
  it('lọc và nhóm theo Giáo viên, Cơ sở, Hình thức, Loại lớp (migration 788)', () => {
    expect(run({ quick: { teacher: ['Cô Lan'] } }).ids).toEqual(['s2']);
    expect(run({ quick: { branch: ['Cơ sở A'] } }).ids).toEqual(['s2']);
    expect(run({ quick: { delivery: ['ONL'] } }).ids).toEqual(['s2']);
    expect(run({ quick: { kind: ['Riêng'] } }).ids).toEqual(['s2']);
    const keys = run({}).config.groupFields.map((g) => g.key);
    for (const k of ['teacher', 'branch', 'delivery', 'kind']) expect(keys).toContain(k);
  });
  it('buổi chưa có thông tin 4 trường mới (bản cũ) không vào bộ lọc, không lỗi', () => {
    const groups = run({}).config.quickGroups.find((g) => g.key === 'kind');
    expect(groups?.options.map((o) => o.value)).toEqual(['Riêng']);
  });
  it('tìm theo môn hoặc mã lớp', () => {
    expect(run({ search: 'tiếng anh' }).ids).toEqual(['s2']);
    expect(run({ search: 'k08' }).ids).toEqual(['s1']);
  });
  it('bộ lọc không có giá trị thì ẩn; giá trị đang chọn không còn buổi nào vẫn bỏ được', () => {
    const { config } = run({});
    expect(config.quickGroups.find((g) => g.key === 'room')?.options.map((o) => o.label)).toEqual([
      'P201',
    ]);
    const gone = run({ quick: { class: ['LY-K09'] } });
    expect(gone.ids).toEqual([]);
    expect(gone.config.quickGroups.find((g) => g.key === 'class')?.options).toHaveLength(3);
  });
  it('Group By Trạng thái dùng tên tiếng Việt; buổi chưa có trường vào «Chưa có»', () => {
    const { config } = run({});
    expect(buildGroupTree(rows, ['status'], config.groupFields).map((g) => g.label)).toEqual([
      'Chốt lịch',
      'Nháp',
    ]);
    // «Còn thiếu: Nhận xét 1/5» nhóm và lọc chung một mục «Còn thiếu».
    expect(buildGroupTree(rows, ['work'], config.groupFields).map((g) => g.label)).toEqual([
      'Còn thiếu',
      'Chưa có',
    ]);
  });
  it('nhãn thành các trường riêng lọc, nhóm được (migration 809, anh Trường 08/12)', () => {
    expect(run({ quick: { deadline: ['QUA_HAN'] } }).ids).toEqual(['s1']);
    expect(run({ quick: { report: ['CHUA_XUAT'] } }).ids).toEqual(['s1']);
    expect(run({ quick: { match: ['LECH'] } }).ids).toEqual(['s1']);
    expect(run({ quick: { substitute: ['CO'] } }).ids).toEqual(['s1']);
    expect(run({ quick: { substitute: ['KHONG'] } }).ids).toEqual(['s2']);
    const keys = run({}).config.groupFields.map((g) => g.key);
    for (const k of ['work', 'deadline', 'report', 'match', 'substitute'])
      expect(keys).toContain(k);
    expect(keys).not.toContain('label');
  });
});

describe('Khoảng ngày và Group By nhiều cấp (anh Trường 04/12)', () => {
  it('Lịch dạy có trường ngày «Ngày học» và không giới hạn số cấp Group By', () => {
    const config = scheduleListConfig([], [], initialScheduleState('tuan'));
    expect(config.dateFields.map((f) => f.label)).toEqual(['Ngày học']);
    expect(config.maxGroupLevels).toBe(config.groupFields.length);
    expect(config.groupFields.length).toBeGreaterThan(3);
  });
});

describe('Favorite «Sắp quá hạn» lọc theo trường Hạn hoàn tất của máy chủ (migration 809)', () => {
  it('chỉ giữ buổi có Hạn hoàn tất «Sắp quá hạn»', () => {
    const f = (code: string) => ({
      work: null,
      deadline: { code, text: code, tone: 'neutral' as const },
      class_report: null,
      attendance_match: null,
      substitute: false,
    });
    const data = [
      session({ session_id: 'a', fields: f('SAP_QUA_HAN') }),
      session({ session_id: 'b', fields: f('QUA_HAN') }),
      session({ session_id: 'c', fields: f('CON_HAN') }),
    ];
    const state = { ...EMPTY, quick: { deadline: ['SAP_QUA_HAN'] } };
    const config = scheduleListConfig([], data, state);
    expect(applyFilters(data, state, config, scheduleSearchText).map((r) => r.session_id)).toEqual([
      'a',
    ]);
  });
});
