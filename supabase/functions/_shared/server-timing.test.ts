import { describe, expect, it } from 'vitest';
import { createStepTimer, withServerTiming } from './server-timing.ts';

const clock = (...values: number[]) => {
  let i = 0;
  return () => values[Math.min(i++, values.length - 1)];
};

describe('Server-Timing của Edge Function', () => {
  it('ghi thời gian từng bước tính từ bước trước, và tổng', () => {
    const timer = createStepTimer(clock(0, 300, 350, 400));
    timer.mark('turnstile');
    timer.mark('precheck');
    expect(timer.header()).toBe('turnstile;dur=300.0, precheck;dur=50.0, total;dur=400.0');
  });
  it('chặn: tên bước lạ (có dấu, khoảng trắng, ký tự đặc biệt) bị bỏ, không lọt vào tiêu đề', () => {
    const timer = createStepTimer(clock(0, 10, 20));
    timer.mark('a;dur=1, x');
    expect(timer.header()).toBe('total;dur=10.0');
  });
  it('gắn tiêu đề vào bản sao câu trả lời, giữ nguyên trạng thái, thân và tiêu đề cũ', async () => {
    const timer = createStepTimer(clock(0, 5));
    timer.mark('auth');
    const res = withServerTiming(new Response('{"a":1}', { status: 401, headers: { 'Content-Type': 'application/json' } }), timer);
    expect(res.status).toBe(401);
    expect(res.headers.get('Content-Type')).toBe('application/json');
    expect(res.headers.get('Server-Timing')).toMatch(/^auth;dur=5\.0, total;dur=/);
    expect(await res.text()).toBe('{"a":1}');
  });
});
