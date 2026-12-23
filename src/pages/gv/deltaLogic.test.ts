import { describe, expect, it } from 'vitest';
import { deltaText } from './deltaLogic';

describe('Dòng so với kỳ trước', () => {
  it('tăng, giảm, không đổi', () => {
    expect(deltaText(4, 'tháng trước', 'giờ', 1)).toEqual({
      arrow: '↑',
      text: '4 giờ so với tháng trước',
    });
    expect(deltaText(-2, 'tháng trước', 'buổi')).toEqual({
      arrow: '↓',
      text: '2 buổi so với tháng trước',
    });
    expect(deltaText(0.2, 'tuần trước', '', 1)).toEqual({
      arrow: '↑',
      text: '0,2 so với tuần trước',
    });
    expect(deltaText(0.04, 'tuần trước', '', 1)).toEqual({
      arrow: '',
      text: 'Không đổi so với tuần trước',
    });
  });
  it('chưa có kỳ trước (null) thì không hiện dòng', () => {
    expect(deltaText(null, 'tháng trước')).toBeNull();
    expect(deltaText(undefined, 'tháng trước')).toBeNull();
  });
});
