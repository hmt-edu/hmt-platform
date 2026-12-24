import { describe, expect, it } from 'vitest';
import { optionsAppliesTo, type CatalogItem } from '../lead/useCatalogs';
import {
  moveBeforeStartNotice,
  CANCEL_APPLIES_TO,
  EMPTY_ABSENT_STATE,
  EMPTY_SESSION_STATE,
  buildAbsentFilters,
  buildSessionFilters,
  classLabel,
  deadlineLabel,
  moveArgsOf,
  canSubmitMove,
  sessionNoLabel,
  sessionSortParam,
  ymd,
  doneModeLabel,
  adjustPendingMode,
  isPendingMode,
  withPendingFilter,
  sessionCardTitle,
} from './sessionLogic';
import type { ListState } from '../../list/types';

const NOW = new Date('2026-10-20T03:00:00Z'); // 10:00 ngày 20/10/2026 giờ Việt Nam
const STATUSES = ['NHAP', 'DA_CHOT', 'DONE'];

describe('buildSessionFilters (BUOI-01)', () => {
  it('mặc định lọc đúng ngày hôm nay theo giờ Việt Nam', () => {
    const f = buildSessionFilters(EMPTY_SESSION_STATE, STATUSES, NOW);
    expect(f).toEqual({ date_from: '2026-10-20', date_to: '2026-10-20' });
  });
  it('bỏ mốc thời gian thì không có khoảng ngày', () => {
    const f = buildSessionFilters({ ...EMPTY_SESSION_STATE, datePreset: '' }, STATUSES, NOW);
    expect(f).toEqual({});
  });
  it('lọc nhanh tình trạng và bỏ mã lạ', () => {
    const f = buildSessionFilters(
      { ...EMPTY_SESSION_STATE, datePreset: '', quick: { status: ['DONE', 'LA'] } },
      STATUSES,
      NOW,
    );
    expect(f.status).toEqual(['DONE']);
  });
  it('điều kiện nâng cao: cơ sở, từ ngày, đến ngày, tìm kiếm', () => {
    const f = buildSessionFilters(
      {
        ...EMPTY_SESSION_STATE,
        search: ' Toán ',
        conditions: [
          { id: '1', field: 'branch', op: 'eq', value: 'b1' },
          { id: '2', field: 'session_date', op: 'from', value: '2026-10-01' },
          { id: '3', field: 'session_date', op: 'to', value: '2026-10-31' },
        ],
      },
      STATUSES,
      NOW,
    );
    expect(f).toMatchObject({
      q: 'Toán',
      branch_id: 'b1',
      date_from: '2026-10-01',
      date_to: '2026-10-31',
    });
  });
});

describe('buildAbsentFilters (BUOI-11)', () => {
  it('chọn một loại thì lọc, chọn cả hai thì không lọc', () => {
    expect(buildAbsentFilters({ ...EMPTY_ABSENT_STATE, quick: { kind: ['VANG'] } })).toEqual({
      kind: 'VANG',
    });
    expect(
      buildAbsentFilters({ ...EMPTY_ABSENT_STATE, quick: { kind: ['VANG', 'CHUA_DEN'] } }),
    ).toEqual({});
  });
});

describe('nhãn', () => {
  it('sắp xếp, nhãn lớp, số buổi, ngày', () => {
    expect(sessionSortParam(null)).toBe('time_asc');
    expect(sessionSortParam({ key: 'time', direction: 'desc' })).toBe('time_desc');
    expect(classLabel('Toán', 'CS1-X')).toBe('Toán · CS1-X');
    expect(classLabel(null, 'CS1-X')).toBe('CS1-X');
    expect(sessionNoLabel(5)).toBe('Buổi 5');
    expect(sessionNoLabel(null)).toBe('—');
    expect(sessionNoLabel(null, 'Học bù')).toBe('Học bù');
    expect(sessionNoLabel(5, 'Học bù')).toBe('Buổi 5');
    expect(ymd(new Date(2026, 0, 5))).toBe('2026-01-05');
  });
});

describe('BUOI-12, BUOI-04, BUOI-05', () => {
  it('nhãn hạn hoàn tất', () => {
    expect(deadlineLabel(-480)).toBe('Quá hạn 8 giờ');
    expect(deadlineLabel(120)).toBe('Còn 2 giờ');
    expect(deadlineLabel(-30)).toBe('Quá hạn 30 phút');
    expect(deadlineLabel(59)).toBe('Còn 59 phút');
  });
  it('973: lý do huỷ chia theo cột applies_to, không theo tiền tố mã', () => {
    const item = (code: string, applies: string[]): CatalogItem => ({
      id: code,
      catalog_code: 'SESSION_CANCEL_REASON',
      code,
      name: code,
      is_active: true,
      parent_id: null,
      requires_note: false,
      applies_to: applies,
    });
    const all = [
      item('TT_THOI_TIET', ['TRUNG_TAM']),
      item('TT_KHAC', ['TRUNG_TAM']),
      item('MAT_NUOC', ['TRUNG_TAM']),
      item('HS_OM', ['HOC_SINH']),
    ];
    const codes = (who: 'TT' | 'HS') =>
      optionsAppliesTo(all, 'SESSION_CANCEL_REASON', CANCEL_APPLIES_TO[who]).map((o) => o.value);
    expect(codes('TT')).toEqual(['TT_THOI_TIET', 'TT_KHAC', 'MAT_NUOC']);
    expect(codes('HS')).toEqual(['HS_OM']);
  });
  it('đối số dời buổi cần giờ kết thúc sau giờ bắt đầu', () => {
    expect(moveArgsOf('2026-10-20', '18:00', '19:30', null)).toEqual({
      date: '2026-10-20',
      start: '18:00',
      end: '19:30',
      roomId: null,
    });
    expect(moveArgsOf('2026-10-20', '19:30', '18:00', null)).toBeNull();
    expect(moveArgsOf('', '18:00', '19:30', null)).toBeNull();
  });
});

describe('doneModeLabel', () => {
  it('ghi cách hoàn tất, người bấm, lý do (R-GIO-09, R-GIO-12)', () => {
    expect(
      doneModeLabel({ done_mode: 'HANG_LOAT', done_by_name: 'Giả A', done_reason: 'Chốt tháng' }),
    ).toBe('Hoàn thành hàng loạt · Giả A · Lý do: Chốt tháng');
    expect(doneModeLabel({ done_mode: 'TU_DONG', done_by_name: null, done_reason: null })).toBe(
      'Tự động',
    );
  });
  it('buổi Hoàn thành cũ chưa ghi cách hoàn tất thì không hiện', () => {
    expect(doneModeLabel({ done_mode: null, done_by_name: null, done_reason: null })).toBeNull();
  });
});

describe('BUOI-01 lọc nhanh «Chưa hoàn tất»', () => {
  const on = (s: ListState): ListState => ({
    ...s,
    quick: { ...s.quick, pending: ['CHUA_HOAN_TAT'] },
  });

  it('bật lọc thì bỏ mốc hôm nay và các điều kiện, nhóm mà danh sách chưa hoàn tất không hiểu', () => {
    const next = adjustPendingMode(
      {
        ...EMPTY_SESSION_STATE,
        group: ['date', 'teacher'],
        conditions: [
          { id: '1', field: 'session_date', op: 'from', value: '2026-11-01' },
          { id: '2', field: 'branch', op: 'eq', value: 'cs5' },
        ],
      },
      on(EMPTY_SESSION_STATE),
    );
    expect(isPendingMode(next)).toBe(true);
    expect(next.datePreset).toBe('');
  });

  it('bỏ lọc thì về mốc hôm nay và bỏ lọc Hạn', () => {
    const pending = withPendingFilter(EMPTY_SESSION_STATE);
    const next = adjustPendingMode(pending, {
      ...pending,
      quick: { pending: [], kind: ['QUA_HAN'] },
    });
    expect(isPendingMode(next)).toBe(false);
    expect(next.datePreset).toBe('today');
    expect(next.quick.kind).toBeUndefined();
  });

  it('không đổi chế độ thì giữ nguyên trạng thái', () => {
    const next = { ...EMPTY_SESSION_STATE, search: 'T9' };
    expect(adjustPendingMode(EMPTY_SESSION_STATE, next)).toBe(next);
  });
});

describe('BUOI-05 nút Xác nhận của hộp Dời buổi (mig 944, Soi UX 22/12)', () => {
  const ok = {
    validArgs: true,
    teacherClashes: 0,
    roomBlocks: 0,
    pastDate: false,
    unchanged: false,
  };
  it('bấm được khi có thay đổi hợp lệ', () => {
    expect(canSubmitMove(ok)).toBe(true);
  });
  it('khoá khi ngày đã qua', () => {
    expect(canSubmitMove({ ...ok, pastDate: true })).toBe(false);
  });
  it('khoá khi không đổi gì', () => {
    expect(canSubmitMove({ ...ok, unchanged: true })).toBe(false);
  });
  it('khoá khi xếp phòng sai luật phòng học (mig 1093, room_block có câu)', () => {
    expect(canSubmitMove({ ...ok, roomBlocks: 1 })).toBe(false);
  });
  it('khoá khi trùng giờ người dạy hoặc giờ chưa hợp lệ', () => {
    expect(canSubmitMove({ ...ok, teacherClashes: 1 })).toBe(false);
    expect(canSubmitMove({ ...ok, validArgs: false })).toBe(false);
  });
});

describe('Dời buổi: cảnh báo trước khai giảng (Soi UX dòng 149)', () => {
  it('ngày đã qua: chỉ câu chặn, không kèm câu «vẫn lưu được»', () => {
    expect(
      moveBeforeStartNotice(true, 'Trước ngày khai giảng. Chỉ cảnh báo, vẫn lưu được.'),
    ).toBeNull();
  });
  it('ngày hợp lệ trước khai giảng: vẫn cảnh báo', () => {
    expect(moveBeforeStartNotice(false, 'Trước ngày khai giảng.')).toBe('Trước ngày khai giảng.');
    expect(moveBeforeStartNotice(false, null)).toBeNull();
  });
});

describe('Soi UX Đào tạo dòng 160: tiêu đề thẻ buổi không lặp mã lớp', () => {
  it('ghi môn · buổi · ngày có thứ', () => {
    const t = sessionCardTitle({
      subject_name: 'Toán',
      session_no: 3,
      type_name: 'Buổi chính',
      session_date: '2026-12-23',
    });
    expect(t).toContain('Toán');
    expect(t).toContain('T4 23/12/2026');
    expect(t).not.toMatch(/CS\d/);
  });
});
