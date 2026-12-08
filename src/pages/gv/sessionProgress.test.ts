import { describe, expect, it } from 'vitest';
import type { SessionOverview } from './sessionContent';
import { durationText, missingNotice, missingWork, progressCards } from './sessionProgress';

const base: SessionOverview = {
  session_id: 's1',
  status_code: 'DA_CHOT',
  type_code: 'CHINH',
  review_form: 'TIEU_CHI',
  type_name: 'Buổi học thường',
  exam: null,
  class_code: 'L1',
  subject_name: 'Toán',
  session_no: 2,
  session_date: '2026-10-24',
  start_time: '18:00:00',
  end_time: '19:30:00',
  lines: ['a', 'b', 'c'],
  homework_text: null,
  content_version: 1,
  review_scored: 0,
  has_content: true,
  content_lines: 3,
  attendance_total: 8,
  attendance_marked: 8,
  grading_present: 8,
  grading_done: 6,
  grading_missing: ['A', 'B'],
  prev_homework_state: 'CAN_CHAM',
  homework_present: 8,
  homework_done: 8,
  homework_missing: [],
  deadline_at: '2026-10-24T22:15:00Z',
  pending_reason: null,
};
const now = new Date('2026-10-24T14:25:00Z');

describe('Thẻ tiến độ màn Buổi dạy (GV2-01)', () => {
  it('đang còn thiếu nhận xét: số đếm, màu và hạn theo giờ Việt Nam', () => {
    const cards = progressCards(base, now);
    expect(cards.map((c) => [c.label, c.value, c.note, c.tone])).toEqual([
      ['Điểm danh', '8/8', 'Đã xong', 'success'],
      ['Nội dung buổi', '3 dòng', 'Đã nhập', 'success'],
      ['Nhận xét', '6/8', 'Còn 2 em', 'warning'],
      ['BTVN buổi trước', '8/8', 'Đã xong', 'success'],
      ['Hạn hoàn tất', '05:15', '25/10/2026 · còn 7 giờ 50 phút', 'muted'],
    ]);
    expect(missingWork(base)).toEqual(['nhận xét 2 em']);
  });

  it('quá hạn thì ô hạn báo đỏ', () => {
    const cards = progressCards(base, new Date('2026-10-24T23:20:00Z'));
    expect(cards.at(-1)).toMatchObject({
      value: 'Quá hạn',
      note: 'Hạn 05:15 · trễ 1 giờ 5 phút',
      tone: 'danger',
    });
    expect(cards[2]?.tone).toBe('danger');
  });

  it('dải Còn thiếu: chỉ hiện sau giờ kết thúc, đổi sang đỏ khi quá hạn', () => {
    // Buổi 18:00–19:30 giờ Việt Nam ngày 24/10, tức kết thúc lúc 12:30 UTC.
    expect(missingNotice(base, new Date('2026-10-24T12:29:00Z'))).toBeNull();
    expect(missingNotice(base, now)).toEqual({
      tone: 'warning',
      title: 'Còn thiếu: nhận xét 2 em.',
      text: 'Buổi tự hoàn tất khi đủ việc, hạn 25/10/2026 05:15.',
      jumpTo: 'A',
      needsContent: false,
    });
    expect(missingNotice(base, new Date('2026-10-24T23:20:00Z'))).toMatchObject({
      tone: 'danger',
      title: 'Quá hạn hoàn tất 1 giờ 5 phút.',
    });
    expect(missingNotice({ ...base, grading_done: 8, grading_missing: [] }, now)).toBeNull();
    expect(missingNotice({ ...base, status_code: 'DONE' }, now)).toBeNull();
    // Tham số tắt: nói rõ chỉ cần điểm danh và nội dung, và buổi Done thì không chấm thêm được (E-30-30).
    const noContent = { ...base, has_content: false, content_lines: 0 };
    expect(missingNotice(noContent, now, false)?.text).toMatch(
      /^Buổi tự hoàn tất ngay khi đủ điểm danh \(khớp vận hành\) và nội dung buổi\. Chấm xong nhận xét, BTVN trước đó: buổi Hoàn thành rồi thì không chấm được nữa\. Hạn /,
    );
    // Chỉ còn thiếu nhận xét mà chưa Done: lấy lý do máy chủ.
    expect(
      missingNotice({ ...base, pending_reason: 'Lý do giả của máy chủ.' }, now, false)?.text,
    ).toMatch(/^Lý do giả của máy chủ\. Hạn /);
  });

  it('thiếu nội dung buổi thì dải Còn thiếu có nút «Nhập nội dung buổi», cả khi quá hạn', () => {
    const noContent = { ...base, has_content: false, content_lines: 0, lines: [] };
    expect(missingNotice(noContent, now)?.needsContent).toBe(true);
    expect(missingNotice(noContent, new Date('2026-10-24T23:20:00Z'))?.needsContent).toBe(true);
    expect(missingNotice(base, now)?.needsContent).toBe(false);
  });

  it('buổi Nháp: việc đếm theo em chưa mở, không báo thiếu', () => {
    const draft = {
      ...base,
      status_code: 'NHAP',
      has_content: false,
      content_lines: 0,
      attendance_total: 0,
      attendance_marked: 0,
    };
    const cards = progressCards(draft, now);
    expect(cards[0]).toMatchObject({ value: '—', note: 'Chờ chốt lịch', tone: 'muted' });
    expect(cards[1]).toMatchObject({ value: 'Chưa nhập', tone: 'warning' });
    expect(missingWork(draft)).toEqual(['nội dung buổi']);
  });

  it('bước bỏ qua và buổi Hoàn thành theo dấu đúng hạn', () => {
    const done = {
      ...base,
      status_code: 'DONE',
      grading_done: 8,
      prev_homework_state: 'DAU_LOP' as const,
      completion: { late: false, late_hours: 0, stamped_at: '2026-10-24T15:40:00Z' },
    };
    const cards = progressCards(done, now);
    expect(cards[3]).toMatchObject({ value: '—', note: 'Không áp dụng' });
    expect(cards[4]).toMatchObject({ tone: 'success', note: '25/10/2026 05:15' });
    expect(missingWork(done)).toEqual([]);
  });

  it('thời gian dưới một giờ chỉ ghi phút', () => {
    expect(durationText(45 * 60_000)).toBe('45 phút');
  });
});
