// Soát 390 (Chat chốt 22:38 24/12): thanh tình trạng Lớp cuộn tới bước đang chọn mà bước đầu bên trái không bị cắt giữa chữ.
import { describe, expect, it } from 'vitest';
import { stageScrollLeft } from './stageScroll';

const base = { viewWidth: 340, scrollWidth: 700, currentWidth: 110 };

describe('Vị trí cuộn thanh tình trạng dài', () => {
  it('mép trái trùng mép bước ngay trước (bước trọn), không căn giữa cắt chữ', () => {
    expect(stageScrollLeft({ ...base, prevLeft: 250, currentLeft: 370 })).toBe(250);
  });
  it('bước trước cộng bước đang chọn không vừa khung thì lấy bước đang chọn làm mép trái', () => {
    expect(stageScrollLeft({ ...base, viewWidth: 200, prevLeft: 250, currentLeft: 370 })).toBe(370);
  });
  it('bước đầu đang chọn hoặc thanh vừa khung thì không cuộn; không vượt quá điểm cuối', () => {
    expect(stageScrollLeft({ ...base, prevLeft: null, currentLeft: 0 })).toBe(0);
    expect(stageScrollLeft({ ...base, scrollWidth: 300, prevLeft: 100, currentLeft: 200 })).toBe(0);
    expect(stageScrollLeft({ ...base, prevLeft: 480, currentLeft: 590 })).toBe(360);
  });
});
