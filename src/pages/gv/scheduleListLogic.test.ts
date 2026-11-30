import { describe, expect, it } from 'vitest';
import {
  activeStatus,
  inStatusChip,
  listOrder,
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

  it('chip trạng thái mặc định Đã chốt, không có thì nhóm đầu tiên có buổi', () => {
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

  it('số của dòng: BTVN chỉ khi phải chấm, phiếu chỉ ở buổi Done, thiếu số liệu thì gạch', () => {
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
