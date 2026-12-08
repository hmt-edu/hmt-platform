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
  session({ labels: [{ code: 'CON_THIEU', text: 'Còn thiếu', tone: 'warning' }] }),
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
    expect(run({ quick: { label: ['CON_THIEU'] } }).ids).toEqual(['s1']);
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
  it('Group By Trạng thái dùng tên tiếng Việt; buổi không nhãn vào «Chưa có»', () => {
    const { config } = run({});
    expect(buildGroupTree(rows, ['status'], config.groupFields).map((g) => g.label)).toEqual([
      'Chốt lịch',
      'Nháp',
    ]);
    expect(buildGroupTree(rows, ['label'], config.groupFields).map((g) => g.label)).toEqual([
      'Còn thiếu',
      'Chưa có',
    ]);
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

describe('Favorite «Sắp quá hạn» lọc đúng theo hạn hoàn tất (anh Trường 05/12)', () => {
  it('chỉ giữ buổi có hạn hoàn tất còn dưới 24 giờ', () => {
    const soon = new Date(Date.now() + 3 * 3600_000).toISOString(); // allow-number: giả lập còn 3 giờ
    const late = new Date(Date.now() - 3 * 3600_000).toISOString(); // allow-number: giả lập quá 3 giờ
    const far = new Date(Date.now() + 72 * 3600_000).toISOString(); // allow-number: giả lập còn 3 ngày
    const data = [
      session({ session_id: 'a', deadline_at: soon }),
      session({ session_id: 'b', deadline_at: late }),
      session({ session_id: 'c', deadline_at: far }),
    ];
    const state = { ...EMPTY, quick: { deadline: ['DUOI_24H'] } };
    const config = scheduleListConfig([], data, state);
    expect(applyFilters(data, state, config, scheduleSearchText).map((r) => r.session_id)).toEqual([
      'a',
    ]);
  });
});
