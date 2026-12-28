import { describe, expect, it } from 'vitest';
import {
  deadlineCountdown,
  listPager,
  splitLabels,
  DEFAULT_FAVORITES,
  SCHEDULE_DATE_PRESETS,
  effectivePreset,
  stateForCalendarView,
  stateForListView,
  presetForCalendar,
  scheduleCallParams,
  activeStatus,
  matchesSearch,
  columnWidths,
  kanbanDraftFill,
  initialScheduleState,
  scopeOfState,
  withScope,
  inStatusChip,
  listOrder,
  timeOrder,
  progressChips,
  ratioText,
  sessionNumbers,
  kanbanColumns,
} from './scheduleListLogic';
import type { MySession } from './todayLogic';

const s = (id: string, date: string, codes: string[] = [], extra: Partial<MySession> = {}) =>
  ({
    session_id: id,
    session_date: date,
    start_time: '18:00:00',
    status_code: 'DA_CHOT',
    labels: codes.map((code) => ({ code, text: code, tone: 'neutral' })),
    ...extra,
  }) as MySession;

describe('GV2-03 Danh sách', () => {
  it('quá hạn đứng đầu, rồi còn thiếu, đang diễn ra, còn lại theo ngày', () => {
    const rows = [
      s('sau', '2026-12-02'),
      s('dang', '2026-11-30', ['DANG_DIEN_RA']),
      s('truoc', '2026-12-01'),
      s('thieu', '2026-11-29', ['CON_THIEU']),
      s('qua', '2026-11-30', ['QUA_HAN']),
    ];
    expect(listOrder(rows).map((r) => r.session_id)).toEqual([
      'qua',
      'thieu',
      'dang',
      'truoc',
      'sau',
    ]);
  });

  it('timeOrder: tăng dần theo ngày rồi giờ, việc gấp không nhảy lên đầu (lỗi Tester 12:05: nhóm Ngày sai thứ tự)', () => {
    const rows = [
      s('muon', '2026-12-15', ['QUA_HAN']),
      s('sang', '2026-12-08', [], { start_time: '08:00:00' }),
      s('toi', '2026-12-08', ['QUA_HAN'], { start_time: '18:00:00' }),
      s('dem', '2026-12-08', [], { start_time: '00:00:00' }),
      s('truoc', '2026-12-11'),
    ];
    expect(timeOrder(rows).map((r) => r.session_id)).toEqual([
      'dem',
      'sang',
      'toi',
      'truoc',
      'muon',
    ]);
  });

  it('chip trạng thái mặc định Chốt lịch, không có thì nhóm đầu tiên có buổi', () => {
    expect(activeStatus([{ status_code: 'NHAP' }, { status_code: 'DA_CHOT' }], null)).toBe(
      'DA_CHOT',
    );
    expect(activeStatus([{ status_code: 'DONE' }], null)).toBe('DONE');
    expect(activeStatus([{ status_code: 'DONE' }], 'NHAP')).toBe('NHAP');
  });

  it('chip «Huỷ» gộp hai trạng thái Huỷ; tuần chỉ còn buổi Huỷ thì chọn chip đó', () => {
    expect(inStatusChip('HUY_CO_PHI', 'HUY')).toBe(true);
    expect(inStatusChip('HUY_KHONG_PHI', 'HUY')).toBe(true);
    expect(inStatusChip('DONE', 'HUY')).toBe(false);
    expect(activeStatus([{ status_code: 'HUY_KHONG_PHI' }], null)).toBe('HUY');
  });

  it('số của dòng: BTVN chỉ khi phải chấm, phiếu chỉ ở buổi Hoàn thành, thiếu số liệu thì gạch', () => {
    const progress = {
      attendance_done: 10,
      attendance_total: 10,
      content_done: true,
      review_done: 7,
      review_total: 9,
      homework_state: 'KHONG_GIAO',
      homework_done: 0,
      homework_total: 0,
      exported_done: 0,
      exported_total: 9,
    };
    const open = sessionNumbers({ status_code: 'DA_CHOT', progress });
    expect(ratioText(open.present)).toBe('9/10');
    expect(ratioText(open.homework)).toBe('—');
    expect(ratioText(open.exported)).toBe('—');
    expect(progressChips({ status_code: 'DA_CHOT', progress }).map((c) => c.text)).toEqual([
      'ĐD',
      'ND',
      'NX 7/9',
      'BTVN –',
    ]);
    expect(progressChips({ status_code: 'DONE', progress }).at(-1)?.text).toBe('Phiếu 0/9');
    expect(progressChips({ status_code: 'NHAP', progress: null }).map((c) => c.state)).toEqual([
      'none',
      'none',
      'none',
      'none',
    ]);
  });
});

describe('cột Kanban', () => {
  const card = (session_id: string, status_code: string, labels: string[] = []) =>
    ({
      session_id,
      status_code,
      session_date: '2026-11-30',
      start_time: session_id === 'a' ? '08:00:00' : '18:00:00',
      labels: labels.map((code) => ({ code, text: code, tone: 'info' })),
    }) as unknown as Parameters<typeof kanbanColumns>[0][number];

  it('bốn cột theo trạng thái (hai kiểu Huỷ chung cột), trong cột Quá hạn → Còn thiếu → Đang diễn ra → còn lại', () => {
    const columns = kanbanColumns([
      card('a', 'DA_CHOT'),
      card('b', 'DA_CHOT', ['DANG_DIEN_RA']),
      card('c', 'DA_CHOT', ['CON_THIEU']),
      card('d', 'DA_CHOT', ['QUA_HAN']),
      card('e', 'NHAP'),
      card('f', 'HUY_CO_PHI'),
      card('g', 'HUY_KHONG_PHI'),
    ]);
    expect(columns.map((c) => [c.code, c.rows.map((r) => r.session_id)])).toEqual([
      ['NHAP', ['e']],
      ['DA_CHOT', ['d', 'c', 'b', 'a']],
      ['DONE', []],
      ['HUY', ['f', 'g']],
    ]);
  });
});

describe('«Lưu góc nhìn»: góc nhìn nằm trong state.quick (bộ lọc yêu thích GV-203)', () => {
  it('mở sẵn góc nhìn, đọc lại đúng, «Tuần này» không ghi khoá', () => {
    expect(scopeOfState(initialScheduleState('no'))).toBe('no');
    expect(initialScheduleState('tuan').quick).toEqual({});
    expect(scopeOfState(initialScheduleState('tuan'))).toBe('tuan');
  });
  it('đổi góc nhìn giữ nguyên tìm kiếm và các lọc nhanh khác', () => {
    const base = { ...initialScheduleState('tuan'), search: 'toán', quick: { nhan: ['QUA_HAN'] } };
    const next = withScope(base, 'chua_xuat');
    expect(scopeOfState(next)).toBe('chua_xuat');
    expect(next.search).toBe('toán');
    expect(next.quick.nhan).toEqual(['QUA_HAN']);
    expect(withScope(next, 'tuan').quick).toEqual({ nhan: ['QUA_HAN'] });
  });
  it('giá trị lạ trong bộ lọc đã lưu rơi về «Tuần này»', () => {
    const state = { ...initialScheduleState('tuan'), quick: { scope: ['khong-co'] } };
    expect(scopeOfState(state)).toBe('tuan');
  });
});

describe('Favorite mặc định của Lịch dạy (anh Trường duyệt 04/12)', () => {
  it('có đúng hai: «Quá hạn» và «Sắp quá hạn» (hạn hoàn tất còn dưới 24 giờ), cùng góc nhìn «Việc còn nợ»', () => {
    expect(DEFAULT_FAVORITES.map((f) => f.name)).toEqual(['Quá hạn', 'Sắp quá hạn']);
    for (const f of DEFAULT_FAVORITES)
      expect(scopeOfState({ ...initialScheduleState('tuan'), quick: f.filters.quick ?? {} })).toBe(
        'no',
      );
    // Migration 809: lọc theo TRƯỜNG «Hạn hoàn tất» của máy chủ, mọi buổi còn nợ (không giới hạn ngày).
    expect(DEFAULT_FAVORITES[0]?.filters.quick?.deadline).toEqual(['QUA_HAN']);
    expect(DEFAULT_FAVORITES[1]?.filters.quick?.deadline).toEqual(['SAP_QUA_HAN']);
    for (const f of DEFAULT_FAVORITES) expect(f.filters.datePreset).toBe('');
  });
});

describe('Ô «Ngày học» của Lịch dạy (anh Trường 08/12)', () => {
  it('mặc định «Tuần này»; đủ năm mốc nhanh, không có «Tất cả thời gian»', () => {
    expect(initialScheduleState('tuan').datePreset).toBe('week');
    // F1: mở thẳng «Việc còn nợ» (Trang chủ) thì thấy đủ mọi buổi còn nợ.
    expect(initialScheduleState('no').datePreset).toBe('');
    expect(SCHEDULE_DATE_PRESETS.map((p) => p.label)).toEqual([
      'Tuần này',
      'Tuần sau',
      'Tuần trước',
      'Tháng này',
      'Tháng sau',
    ]);
  });
  it('kiểu Lịch và góc nhìn theo ngày: mốc rỗng thành «Tuần này»; góc nhìn còn nợ giữ «Tất cả thời gian»', () => {
    expect(effectivePreset('', true)).toBe('week');
    expect(effectivePreset('', false)).toBe('');
    expect(effectivePreset('month', true)).toBe('month');
  });
  it('đổi kiểu Tháng thì mốc tuần thành tháng, đổi về Tuần thì mốc tháng thành tuần; khoảng tự chọn giữ nguyên', () => {
    expect(presetForCalendar('week', 'thang')).toBe('month');
    expect(presetForCalendar('next-week', 'thang')).toBe('month');
    expect(presetForCalendar('next-month', 'tuan')).toBe('week');
    expect(presetForCalendar('month', 'thang')).toBe('month');
    const custom = 'range:2026-12-01:2026-12-20';
    expect(presetForCalendar(custom, 'thang')).toBe(custom);
    expect(presetForCalendar(custom, 'ngay')).toBe(custom);
  });
});

describe('độ rộng cột Kanban', () => {
  it('artifact S02c: cột chia đều, không đổi theo số thẻ (cột rỗng vẫn rộng)', () => {
    expect(columnWidths([{ rows: [1] }, { rows: [] }, { rows: [] }, { rows: [] }])).toBe(
      'minmax(0, 1fr) minmax(0, 1fr) minmax(0, 1fr) minmax(0, 1fr)',
    );
    expect(columnWidths([{ rows: [] }, { rows: [] }])).toBe('minmax(0, 1fr) minmax(0, 1fr)');
  });
});

describe('ô tìm Ngày/Tuần trên điện thoại', () => {
  it('khớp không phân biệt hoa thường và dấu; ô trống khớp hết', () => {
    expect(matchesSearch('Toán CS4-2627-TOAN-K09', 'toan')).toBe(true);
    expect(matchesSearch('Toán CS4-2627-TOAN-K09', '  K09 ')).toBe(true);
    expect(matchesSearch('Đại số', 'dai')).toBe(true);
    expect(matchesSearch('Toán K09', 'ly')).toBe(false);
    expect(matchesSearch('Toán K09', '')).toBe(true);
  });
});

describe('Hạn hoàn tất dạng đếm (anh Trường 04/12)', () => {
  const now = new Date('2026-12-04T05:00:00Z');
  const at = (h: number) => new Date(now.getTime() + h * 3_600_000).toISOString();
  it('quá hạn: giờ hoặc ngày, màu đỏ (nhóm QUA_HAN)', () => {
    expect(deadlineCountdown(at(-5), now)).toEqual({ state: 'QUA_HAN', text: 'Quá hạn 5 giờ' });
    expect(deadlineCountdown(at(-72), now)).toEqual({ state: 'QUA_HAN', text: 'Quá hạn 3 ngày' });
  });
  it('dưới 24 giờ: vàng; từ 24 giờ: thường tính theo ngày', () => {
    expect(deadlineCountdown(at(5.5), now)).toEqual({ state: 'DUOI_24H', text: 'Còn 5 giờ' });
    expect(deadlineCountdown(at(49), now)).toEqual({ state: 'CON_HAN', text: 'Còn 2 ngày' });
  });
});

describe('Cột Nhãn: tối đa 2 nhãn, xếp Quá hạn > Sắp quá hạn > BTVN treo > còn lại', () => {
  const l = (code: string) => ({ code });
  it('đưa nhãn quan trọng lên đầu, phần dư gộp «+N khác»', () => {
    const r = splitLabels([l('DUNG_HAN'), l('BTVN_TREO'), l('QUA_HAN'), l('CON_THIEU')], 2);
    expect(r.shown.map((x) => x.code)).toEqual(['QUA_HAN', 'BTVN_TREO']);
    expect(r.rest.map((x) => x.code)).toEqual(['DUNG_HAN', 'CON_THIEU']);
  });
  it('không có nhãn quan trọng thì giữ thứ tự máy chủ', () => {
    const r = splitLabels([l('A'), l('B'), l('C')], 2);
    expect(r.shown.map((x) => x.code)).toEqual(['A', 'B']);
  });
});

describe('F1 (RS-1208-GV-AUDIT): Lịch, Danh sách, Kanban tải đúng khoảng ô «Ngày học»', () => {
  const range = { from: '2026-12-01', to: '2026-12-31' };
  it('góc nhìn theo ngày tải ĐÚNG khoảng đã chọn (không còn chỉ tuần đang xem), gồm buổi Huỷ', () => {
    expect(scheduleCallParams('tuan', range, '2026-12-08')).toEqual({
      p_mode: 'NGAY',
      p_from: '2026-12-01',
      p_to: '2026-12-31',
      p_include_cancelled: true,
    });
  });
  it('«Việc còn nợ» tải MỌI buổi còn nợ, không giới hạn theo tuần', () => {
    expect(scheduleCallParams('no', range, '2026-12-08')).toEqual({ p_mode: 'CAN_LAM' });
  });
  it('«Chưa xuất báo cáo lớp» lọc theo nhãn máy chủ', () => {
    expect(scheduleCallParams('chua_xuat', range, '2026-12-08').p_labels).toEqual(['CHUA_GUI_PH']);
  });
});

describe('S02c Kanban (artifact): cột Huỷ gập hẹp, thẻ Nháp xám có vạch trái', () => {
  it('chỉ cột Huỷ đang gập là hẹp, kể cả khi rỗng; mở ra thì chia đều', () => {
    const cols = [
      { code: 'NHAP', rows: [1] },
      { code: 'HUY', rows: [1] },
    ];
    expect(columnWidths(cols, 'HUY')).toBe('minmax(0, 1fr) minmax(7rem, 10rem)');
    expect(columnWidths(cols)).toBe('minmax(0, 1fr) minmax(0, 1fr)');
  });
  it('chỉ buổi Nháp (và trạng thái lạ) dùng nền xám có vạch; Chốt lịch, Hoàn thành, Huỷ giữ màu cũ', () => {
    expect(kanbanDraftFill('NHAP')).toContain('border-l-neutral-400');
    expect(kanbanDraftFill('DA_CHOT')).toBeNull();
    expect(kanbanDraftFill('DONE')).toBeNull();
    expect(kanbanDraftFill('HUY_CO_PHI')).toBeNull();
  });
});

describe('S02b: kiểu Danh sách mặc định Tháng này, nhóm Ngày (artifact)', () => {
  const start = initialScheduleState('tuan');
  it('từ mặc định Tuần này, chưa nhóm → Tháng này + nhóm Ngày; về Lịch thì trả lại', () => {
    const list = stateForListView(start);
    expect(list.datePreset).toBe('month');
    expect(list.group).toEqual(['date']);
    const back = stateForCalendarView(list);
    expect(back.datePreset).toBe('week');
    expect(back.group).toEqual([]);
  });
  it('giáo viên đã tự chọn (nhóm Lớp, hoặc mốc khác) thì không ghi đè', () => {
    const own = { ...start, group: ['class'] };
    expect(stateForListView(own)).toBe(own);
    const other = { ...start, datePreset: 'today' };
    expect(stateForListView(other)).toBe(other);
    const monthByClass = { ...start, datePreset: 'month', group: ['class'] };
    expect(stateForCalendarView(monthByClass)).toBe(monthByClass);
  });
});

describe('listPager: số đầu bảng Lịch dạy bằng số buổi khớp sau mọi bộ lọc (Tester 00:49 29/12)', () => {
  it('tìm theo tên ra 2 buổi: «1–2 / 2», không lấy tổng máy chủ', () => {
    expect(listPager(2)).toEqual({ from: 1, to: 2, total: 2 });
  });
  it('tìm không ra buổi nào: «0–0 / 0»', () => {
    expect(listPager(0)).toEqual({ from: 0, to: 0, total: 0 });
  });
  it('chưa tìm, bộ lọc ẩn 3 trong 16 buổi đã tải: «1–13 / 13»', () => {
    expect(listPager(13)).toEqual({ from: 1, to: 13, total: 13 });
  });
});
