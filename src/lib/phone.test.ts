import { describe, expect, it } from 'vitest';
import { PHONE_ERROR, isVnPhone, phoneBlurError } from './phone';

describe('isVnPhone', () => {
  it('nhận 10 số bắt đầu bằng 0, đầu +84 hoặc 84, có khoảng trắng, chấm, gạch', () => {
    for (const phone of [
      '0912000121',
      '0912 000 121',
      '0912.000-121',
      '+84912000121',
      '84912000121',
    ]) {
      expect(isVnPhone(phone), phone).toBe(true);
    }
  });

  it('chặn quá dài, quá ngắn, không bắt đầu bằng 0, có chữ', () => {
    for (const phone of ['09999999999999999', '091200012', '1912000121', '0912a000121', '']) {
      expect(isVnPhone(phone), phone).toBe(false);
    }
  });
});

it('rời ô: trống thì chưa báo, sai dạng thì báo', () => {
  expect(phoneBlurError('  ')).toBeUndefined();
  expect(phoneBlurError('0912000121')).toBeUndefined();
  expect(phoneBlurError('09999999999999999')).toBe(PHONE_ERROR);
});
