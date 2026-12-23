import { describe, expect, it } from 'vitest';
import {
  buildMonthGrid,
  describeDaySummary,
  monthBounds,
  shiftMonthCursor,
  summarizeAttendanceByDate,
} from '@/lib/attendance/calendar';

describe('attendance history calendar helpers', () => {
  it('builds a Monday-first grid covering the whole month', () => {
    // November 2026 starts on a Sunday, so the grid leads with 6 October days.
    const weeks = buildMonthGrid('2026-11-15');
    expect(weeks.every((week) => week.length === 7)).toBe(true);
    const flat = weeks.flat();
    expect(flat[0]).toEqual({ dateISO: '2026-10-26', day: 26, inMonth: false });
    expect(flat.some((cell) => cell.dateISO === '2026-11-01' && cell.inMonth)).toBe(true);
    expect(flat.some((cell) => cell.dateISO === '2026-11-30' && cell.inMonth)).toBe(true);
    expect(flat.every((cell) => cell.dateISO > '2026-11-30' ? !cell.inMonth : true)).toBe(true);
    // February 2026 starts on a Sunday too, but needs only 5 weeks.
    expect(buildMonthGrid('2026-02-10').length).toBe(5);
  });

  it('shifts month cursors across year boundaries and reports bounds', () => {
    expect(shiftMonthCursor('2026-01-01', -1)).toBe('2025-12-01');
    expect(shiftMonthCursor('2026-12-01', 1)).toBe('2027-01-01');
    expect(monthBounds('2026-11-15')).toEqual({ first: '2026-11-01', last: '2026-11-30' });
    expect(monthBounds('2026-02-10')).toEqual({ first: '2026-02-01', last: '2026-02-28' });
  });

  it('summarizes only the selected project and counts each status once', () => {
    const summaries = summarizeAttendanceByDate(
      [
        { date: '2026-11-02', project_id: 'site-a', status: 'present' },
        { date: '2026-11-02', project_id: 'site-a', status: 'half_day' },
        { date: '2026-11-02', project_id: 'site-a', status: 'absent' },
        { date: '2026-11-02', project_id: 'site-a', status: 'leave' },
        { date: '2026-11-02', project_id: 'other', status: 'present' },
        { date: '2026-11-03', project_id: 'site-a', status: 'present' },
      ] as never,
      'site-a'
    );
    expect(summaries.get('2026-11-02')).toEqual({
      present: 1, half_day: 1, absent: 1, leave: 1, total: 4,
    });
    expect(summaries.get('2026-11-03')?.total).toBe(1);
    expect(summaries.get('2026-11-04')).toBeUndefined();
  });

  it('describes a day with no records as an empty state', () => {
    expect(describeDaySummary(undefined)).toBe('No attendance records on this date.');
    expect(describeDaySummary({ present: 2, half_day: 1, absent: 0, leave: 0, total: 3 }))
      .toBe('3 records: 2 present, 1 half day.');
  });
});
