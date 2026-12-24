import { describe, expect, it } from 'vitest';
import { FIT_MIN_PX, fitHeight, measureFit } from './fitViewport';

const box = (top: number, bottom: number) => ({ getBoundingClientRect: () => ({ top, bottom }) });

describe('Bảng cao vừa màn (khung 1: không hai thanh cuộn dọc)', () => {
  it('trừ đúng phần trên và dưới bảng', () => {
    expect(fitHeight(800, 260, 90)).toBe(450);
  });
  it('màn quá thấp thì giữ mức thấp nhất, để trang cuộn', () => {
    expect(fitHeight(500, 400, 120)).toBe(FIT_MIN_PX);
  });
  it('khung chờ rồi có dòng: chiều cao cho phép không kẹt ở cỡ khung chờ (Ra soát #1938)', () => {
    // Khung chờ thấp: bảng 258→400, chân bảng và lề 62px dưới.
    const loading = measureFit(box(258, 400), box(0, 442), 20, 852, 0);
    // Dòng về: bảng cao hơn, khối nội dung dài theo; phần dưới bảng vẫn 62px.
    const loaded = measureFit(box(258, 1200), box(0, 1242), 20, 852, 0);
    expect(loading).toBe(852 - 258 - 62);
    expect(loaded).toBe(loading);
  });
  it('trang đã cuộn thì mép trên tính từ đầu trang', () => {
    expect(measureFit(box(100, 300), box(0, 320), 20, 852, 158)).toBe(852 - 258 - 40);
  });
  it('phần đứng sau danh sách (Lên khối: Các đợt đã chạy) không làm danh sách co (Code C #1938)', () => {
    // Gốc danh sách kết thúc 42px dưới bảng; mục lịch sử 600px nằm sau gốc, không tính.
    expect(measureFit(box(258, 700), box(0, 742), 20, 852, 0)).toBe(852 - 258 - 62);
  });
});
