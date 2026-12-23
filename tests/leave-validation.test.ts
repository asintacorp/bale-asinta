import { describe, expect, it } from 'vitest';
import {
  leaveRangesOverlap,
  overlapsActiveRequest,
  validateLeaveForm,
  validateReviewRemarks,
} from '@/lib/leave/validation';

const today = '2026-12-23';

describe('supervisor leave validation', () => {
  it('accepts a valid same-day or multi-day request', () => {
    expect(validateLeaveForm({ startDate: today, endDate: today, reason: 'Family matter' }, today)).toBeNull();
    expect(validateLeaveForm({ startDate: '2026-12-24', endDate: '2026-12-28', reason: 'Relief duty' }, today)).toBeNull();
  });

  it('rejects incomplete fields, inverted ranges and past starts', () => {
    expect(validateLeaveForm({ startDate: '', endDate: '', reason: '' }, today)).toMatch(/start and end/);
    expect(validateLeaveForm({ startDate: '2026-12-28', endDate: '2026-12-24', reason: 'x' }, today)).toMatch(/earlier/);
    expect(validateLeaveForm({ startDate: '2026-12-22', endDate: '2026-12-24', reason: 'x' }, today)).toMatch(/past/);
    expect(validateLeaveForm({ startDate: '2026-12-24', endDate: '2026-12-24', reason: '   ' }, today)).toMatch(/reason/);
  });

  it('detects overlaps only against pending or approved requests', () => {
    expect(leaveRangesOverlap('2026-12-24', '2026-12-26', '2026-12-26', '2026-12-28')).toBe(true);
    expect(leaveRangesOverlap('2026-12-24', '2026-12-25', '2026-12-26', '2026-12-28')).toBe(false);
    expect(
      overlapsActiveRequest(
        { startDate: '2026-12-24', endDate: '2026-12-26', reason: 'x' },
        [{ start_date: '2026-12-26', end_date: '2026-12-28', status: 'rejected' }]
      )
    ).toBe(false);
    expect(
      overlapsActiveRequest(
        { startDate: '2026-12-24', endDate: '2026-12-26', reason: 'x' },
        [{ start_date: '2026-12-26', end_date: '2026-12-28', status: 'approved' }]
      )
    ).toBe(true);
  });

  it('caps review remarks at 2000 characters', () => {
    expect(validateReviewRemarks('Approved')).toBeNull();
    expect(validateReviewRemarks('x'.repeat(2001))).toMatch(/2000/);
  });
});
