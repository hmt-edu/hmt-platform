// GV13: chữ mũi tên so với khoảng trước, nhãn band, dòng hoạt động (mig 841). Dữ liệu giả.
import { describe, expect, it } from 'vitest';
import { activityText, bandTag, deltaTag, type StudentActivity } from './studentDashboardData';

describe('deltaTag', () => {
  it('tăng chuyên cần hiện mũi tên lên và phần trăm làm tròn', () => {
    expect(deltaTag(95, 92.6, 'PERCENT')).toEqual({ text: '↑ 2%', tone: 'success' });
  });
  it('giảm điểm hiện mũi tên xuống, một chữ số thập phân', () => {
    expect(deltaTag(3.7, 3.9, 'POINT')).toEqual({ text: '↓ 0,2', tone: 'warning' });
  });
  it('không đổi thì ghi không đổi', () => {
    expect(deltaTag(80, 80.2, 'PERCENT')).toEqual({ text: '— không đổi', tone: 'neutral' });
  });
  it('thiếu một đầu thì không có nhãn (không đoán)', () => {
    expect(deltaTag(null, 80, 'PERCENT')).toBeNull();
    expect(deltaTag(80, undefined, 'PERCENT')).toBeNull();
  });
});

describe('bandTag', () => {
  it('ba mức và chưa đủ điểm', () => {
    expect(bandTag('CAO_HON')?.text).toBe('Cao hơn lớp');
    expect(bandTag('TUONG_DUONG')?.text).toBe('Tương đương');
    expect(bandTag('THAP_HON')?.tone).toBe('warning');
    expect(bandTag(null)).toBeNull();
  });
});

describe('activityText', () => {
  const base: StudentActivity = {
    kind: 'BTVN',
    session_id: 's1',
    session_no: 15,
    session_date: '2026-12-05',
    code: 'DA_CHAM',
    score: 4,
  };
  it('BTVN đã chấm: tiêu đề theo buổi, dòng phụ có ngày, trạng thái, điểm', () => {
    const t = activityText(base);
    expect(t.title).toBe('BTVN buổi 15');
    expect(t.detail).toBe('05/12 · Đã chấm · Điểm 4,0');
    expect(t.kind).toBe('BTVN');
  });
  it('kiểm tra: điểm nằm ở tiêu đề', () => {
    expect(activityText({ ...base, kind: 'KIEM_TRA', code: null, score: 9 }).title).toBe(
      'Điểm kiểm tra 9,0',
    );
  });
  it('điểm danh: tiêu đề là trạng thái; mã lạ không bịa trạng thái', () => {
    expect(activityText({ ...base, kind: 'DIEM_DANH', code: 'CO_MAT', score: null }).title).toBe(
      'Có mặt buổi 15',
    );
    expect(activityText({ ...base, kind: 'DIEM_DANH', code: 'LA', score: null }).title).toBe(
      'Điểm danh buổi 15',
    );
  });
  it('nhận xét: điểm TB các ô đã đánh giá', () => {
    expect(activityText({ ...base, kind: 'NHAN_XET', code: null, score: 4.25 }).detail).toBe(
      '05/12 · Điểm 4,25',
    );
  });
});
