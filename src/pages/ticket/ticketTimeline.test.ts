import { describe, expect, it } from 'vitest';
import { ticketTimeline } from './ticketTimeline';
import type { TicketEvent } from './ticketTypes';

const ev = (over: Partial<TicketEvent>): TicketEvent => ({
  id: 'e',
  event_type: 'TAO',
  from_status: null,
  to_status: null,
  note: null,
  created_at: '2026-11-15T01:00:00Z',
  created_by_name: 'Lan',
  ...over,
});
const name = (c: string | null) => c ?? '';

describe('ticketTimeline (dòng thời gian CSN-03)', () => {
  it('mới nhất lên đầu', () => {
    const list = ticketTimeline([ev({ id: 'a' }), ev({ id: 'b', event_type: 'GHI_CHU' })], name);
    expect(list.map((e) => e.id)).toEqual(['b', 'a']);
  });
  it('ghi chú tay là mục ghi chú; sự kiện khác là mục hệ thống', () => {
    const [note, sys] = ticketTimeline(
      [
        ev({ id: 'a', event_type: 'DOI_TRANG_THAI', from_status: 'MOI', to_status: 'DA_GIAO' }),
        ev({ id: 'b', event_type: 'GHI_CHU', note: 'Đã gọi' }),
      ],
      name,
    );
    expect(note).toMatchObject({ kind: 'note', body: 'Đã gọi' });
    expect(sys).toMatchObject({ kind: 'system', text: 'Đổi trạng thái: MOI → DA_GIAO.' });
  });
  it('người tạo trống thì ghi Hệ thống', () => {
    const [e] = ticketTimeline([ev({ created_by_name: null })], name);
    expect(e?.author).toBe('Hệ thống');
  });
  it('nâng cấp khiếu nại hiện thành dòng hệ thống kèm lý do (R-CS-06)', () => {
    const [e] = ticketTimeline(
      [ev({ event_type: 'NANG_CAP', note: 'Nâng cấp lên Quản lý cơ sở: quá hạn' })],
      name,
    );
    expect(e).toMatchObject({
      kind: 'system',
      text: 'Nâng cấp khiếu nại. Nâng cấp lên Quản lý cơ sở: quá hạn',
    });
  });
  it('sửa ticket (SUA_TICKET): hiện đúng câu ghi chú, không thêm tiền tố', () => {
    const [entry] = ticketTimeline(
      [ev({ event_type: 'SUA_TICKET', note: 'Sửa tiêu đề, phương án.' })],
      (c) => c ?? '',
    );
    expect(entry).toMatchObject({ kind: 'system', text: 'Sửa tiêu đề, phương án.' });
  });
});

describe('ticketTimeline: đổi mức độ hiện tên mức (Soi UX CSKH 19)', () => {
  const prio = (c: string) => ({ THUONG: 'Thường', KHAN: 'Khẩn' })[c];
  it('mã mức trong ghi chú đổi thành tên, giữ lý do', () => {
    const [sys] = ticketTimeline(
      [ev({ event_type: 'DOI_MUC_DO', note: 'THUONG → KHAN. Lý do: phụ huynh gọi lại' })],
      name,
      prio,
    );
    expect(sys).toMatchObject({ text: 'Đổi mức độ. Thường → Khẩn. Lý do: phụ huynh gọi lại' });
  });
  it('mã không có trong danh mục thì giữ nguyên', () => {
    const [sys] = ticketTimeline(
      [ev({ event_type: 'DOI_MUC_DO', note: 'THUONG → LA' })],
      name,
      prio,
    );
    expect(sys).toMatchObject({ text: 'Đổi mức độ. Thường → LA' });
  });
});
