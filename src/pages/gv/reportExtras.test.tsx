import { cleanup, render, screen } from '@testing-library/react';
import { afterEach, describe, expect, it } from 'vitest';
import { ClassesOverview, TopImprovers, WeeklyHours } from './reportExtras';
import {
  asExtras,
  cancelledOf,
  classTrendText,
  lateAvgText,
  sendDueText,
  type ReportExtras,
} from './reportExtrasLogic';

const extras: ReportExtras = {
  hours_by_week: [
    { week_start: '2026-11-02', sessions: 9, hours: 13.5 },
    { week_start: '2026-11-09', sessions: 10, hours: 15 },
  ],
  cancelled_by_class: [{ class_id: 'c1', cancelled: 1 }],
  stage_late_avg_hours: { attendance: 0.3, review: 4.8, homework: null },
  class_report: {
    send_due_hours: 12,
    late_avg_hours: 3.1,
    unexported: [{ session_id: 's1', send_due: '2026-11-27T00:30:00+00:00' }],
  },
  classes_overview: { classes: 5, attendance_rate: 92.6, homework_rate: null, review_avg: 3.9 },
  class_trend: [
    { class_id: 'c1', trend: 'TANG', diff: 0.2 },
    { class_id: 'c2', trend: null, diff: null },
  ],
  top_improvers: [
    {
      student_id: 'h1',
      class_id: 'c1',
      full_name: 'Trần Demo An (giả)',
      class_code: 'TOAN-K09',
      review_avg: 4.4,
      diff: 0.4,
    },
  ],
};

afterEach(cleanup);

describe('Ô bổ sung của Báo cáo (GV2-07, migration 768)', () => {
  it('câu trả lời thiếu khoá hoặc rỗng thì coi như chưa có', () => {
    expect(asExtras(extras)).toBe(extras);
    expect(asExtras(null)).toBeUndefined();
    expect(asExtras({ rows: [], total: 0 })).toBeUndefined();
  });
  it('đặt chữ cột Huỷ, Trễ TB, Xu hướng, Hạn xuất', () => {
    expect(cancelledOf(extras, 'c1')).toBe('1');
    expect(cancelledOf(extras, 'c9')).toBe('—');
    expect(lateAvgText(4.8)).toBe('4,8');
    expect(lateAvgText(null)).toBe('—');
    expect(classTrendText(extras, 'c1')).toBe('Tăng 0,2');
    expect(classTrendText(extras, 'c2')).toBe('—');
    expect(sendDueText(extras, 's1')).toBe('27/11 07:30');
    expect(sendDueText(extras, 's9')).toBe('—');
  });
  it('vẽ giờ theo tuần, thẻ lớp học, tiến bộ nhiều nhất', () => {
    render(
      <>
        <WeeklyHours weeks={extras.hours_by_week} />
        <ClassesOverview overview={extras.classes_overview} />
        <TopImprovers rows={extras.top_improvers} />
      </>,
    );
    expect(screen.getByText('Tuần 02/11')).toBeTruthy();
    expect(screen.getByText('13,5')).toBeTruthy();
    expect(screen.getByText('5 lớp có dữ liệu')).toBeTruthy();
    expect(screen.getByText('Tăng 0,4')).toBeTruthy();
  });
});
