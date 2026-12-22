// Soi UX lô C6 (mig 978, Tuyển sinh dòng 40): ghi chú do hệ thống ghi thành dòng kind 'system' (bộ lọc «Hệ thống» lấy mọi dòng không phải 'note'), không vào «Ghi chú».
import { describe, expect, it } from 'vitest';
import { buildEntries, type NoteRow } from './entries';

const note = (over: Partial<NoteRow>): NoteRow => ({
  id: 'n1',
  at: '2026-12-22T03:00:00Z',
  author_name: 'Sale Một',
  body: 'Phụ huynh muốn học Toán buổi tối',
  mention_names: [],
  ...over,
});

describe('ghi chú hệ thống (is_system)', () => {
  it('«Dừng chăm sóc…» do hệ thống ghi: dòng Hệ thống, tác giả «Hệ thống · người bấm»', () => {
    const [entry] = buildEntries(
      [note({ is_system: true, body: 'Dừng chăm sóc. Lý do: Giá › Học phí cao.' })],
      [],
      { labels: {} },
      null,
    );
    expect(entry).toEqual({
      kind: 'system',
      id: 'n1',
      at: '2026-12-22T03:00:00Z',
      author: 'Hệ thống · Sale Một',
      text: 'Dừng chăm sóc. Lý do: Giá › Học phí cao.',
    });
  });

  it('ghi chú người viết (và dòng cũ chưa có cờ) vẫn ở «Ghi chú»', () => {
    const entries = buildEntries(
      [note({}), note({ id: 'n2', is_system: false })],
      [],
      { labels: {} },
      null,
    );
    expect(entries.map((e) => e.kind)).toEqual(['note', 'note']);
  });
});
