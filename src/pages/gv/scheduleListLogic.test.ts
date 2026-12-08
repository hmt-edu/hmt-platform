import { describe, expect, it } from 'vitest';
import {
  deadlineCountdown,
  splitLabels,
  DEFAULT_FAVORITES,
  activeStatus,
  matchesSearch,
  columnWidths,
  initialScheduleState,
  scopeOfState,
  withScope,
  inStatusChip,
  listOrder,
  progressChips,
  ratioText,
  sessionNumbers,
  kanbanColumns,
  LABEL_CHIPS,
  NOT_EXPORTED_LABEL,
  withLabels,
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

describe('GV2-03 Kanban: chip lọc theo nhãn máy chủ', () => {
  const rows = [
    s('qua', '2026-11-30', ['QUA_HAN', 'CON_THIEU']),
    s('thieu', '2026-11-29', ['CON_THIEU']),
    s('tre', '2026-11-28', ['TRE_HAN'], { status_code: 'DONE' }),
    s('chua_xuat', '2026-11-27', [NOT_EXPORTED_LABEL]),
    s('khong', '2026-11-26'),
  ];
  const ids = (codes: string[]) => withLabels(rows, codes).map((r) => r.session_id);
  it('chưa chọn nhãn nào thì giữ mọi buổi', () => {
    expect(ids([])).toEqual(['qua', 'thieu', 'tre', 'chua_xuat', 'khong']);
  });
  it('một nhãn: chỉ buổi có nhãn đó', () => {
    expect(ids(['QUA_HAN'])).toEqual(['qua']);
    expect(ids(['TRE_HAN'])).toEqual(['tre']);
  });
  it('nhiều nhãn là HOẶC (R-CRM-07), buổi hai nhãn không lặp', () => {
    expect(ids(['QUA_HAN', 'CON_THIEU'])).toEqual(['qua', 'thieu']);
  });
  it('đủ năm chip theo đề nghị, «Chưa xuất báo cáo lớp» dùng mã nhãn của máy chủ', () => {
    expect(LABEL_CHIPS.map((c) => c.label)).toEqual([
      'Quá hạn',
      'Còn thiếu',
      'Thiếu nhận xét',
      'Trễ hạn',
      'Chưa xuất báo cáo lớp',
    ]);
    expect(ids([NOT_EXPORTED_LABEL])).toEqual(['chua_xuat']);
  });
  it('cột Kanban tính trên buổi đã lọc', () => {
    const done = kanbanColumns(withLabels(rows, ['TRE_HAN'])).find((c) => c.code === 'DONE');
    expect(done?.rows.map((r) => r.session_id)).toEqual(['tre']);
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
    expect(DEFAULT_FAVORITES[0]?.filters.quick?.label).toEqual(['QUA_HAN']);
    expect(DEFAULT_FAVORITES[1]?.filters.quick?.deadline).toEqual(['DUOI_24H']);
  });
});

describe('độ rộng cột Kanban', () => {
  it('cột rỗng gọn lại, cột có thẻ chia đều', () => {
    expect(columnWidths([{ rows: [1] }, { rows: [] }, { rows: [] }, { rows: [] }])).toBe(
      'minmax(0, 1fr) minmax(7rem, 10rem) minmax(7rem, 10rem) minmax(7rem, 10rem)',
    );
  });
  it('cả bốn cột rỗng thì chia đều', () => {
    expect(columnWidths([{ rows: [] }, { rows: [] }])).toBe('repeat(2, minmax(0, 1fr))');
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
