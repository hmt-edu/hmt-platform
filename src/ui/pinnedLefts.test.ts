import { describe, expect, it } from 'vitest';
import { pinnedLefts } from './pinnedLefts';

describe('pinnedLefts', () => {
  it('ô ghim đầu ở mép trái, ô sau cộng dồn bề rộng ô trước', () => {
    expect(pinnedLefts([44, 96, 140])).toEqual([0, 44, 140]);
  });
  it('không có ô ghim thì rỗng', () => {
    expect(pinnedLefts([])).toEqual([]);
  });
});
