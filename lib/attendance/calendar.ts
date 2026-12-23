import type { Attendance, AttendanceStatus } from '@/types';

/** One calendar day in a rendered month, Monday-first, ISO `YYYY-MM-DD`. */
export interface CalendarDay {
  dateISO: string;
  day: number;
  inMonth: boolean;
}

export type AttendanceDaySummary = Record<AttendanceStatus, number> & { total: number };

export function emptyDaySummary(): AttendanceDaySummary {
  return { present: 0, half_day: 0, absent: 0, leave: 0, total: 0 };
}

function parseISO(dateISO: string): Date {
  const [year, month, day] = dateISO.split('-').map(Number);
  return new Date(Date.UTC(year, month - 1, day));
}

function toISO(date: Date): string {
  return date.toISOString().slice(0, 10);
}

/** The first and last ISO dates of the month containing `cursorISO`. */
export function monthBounds(cursorISO: string): { first: string; last: string } {
  const [year, month] = cursorISO.split('-').map(Number);
  const first = new Date(Date.UTC(year, month - 1, 1));
  const last = new Date(Date.UTC(year, month, 0));
  return { first: toISO(first), last: toISO(last) };
}

/** Shift a `YYYY-MM` cursor by whole months, staying on the first of the month. */
export function shiftMonthCursor(cursorISO: string, deltaMonths: number): string {
  const [year, month] = cursorISO.split('-').map(Number);
  return toISO(new Date(Date.UTC(year, month - 1 + deltaMonths, 1)));
}

/**
 * Monday-first grid for one month. Leading/trailing cells from neighbouring
 * months fill the first and last weeks so every row has exactly 7 days.
 */
export function buildMonthGrid(cursorISO: string): CalendarDay[][] {
  const { first, last } = monthBounds(cursorISO);
  const firstDate = parseISO(first);
  // Monday = 0 ... Sunday = 6.
  const leading = (firstDate.getUTCDay() + 6) % 7;
  const start = new Date(firstDate);
  start.setUTCDate(start.getUTCDate() - leading);
  const weeks: CalendarDay[][] = [];
  for (let week = 0; week < 6; week += 1) {
    const row: CalendarDay[] = [];
    for (let dayIndex = 0; dayIndex < 7; dayIndex += 1) {
      const current = new Date(start);
      current.setUTCDate(start.getUTCDate() + week * 7 + dayIndex);
      const dateISO = toISO(current);
      row.push({ dateISO, day: current.getUTCDate(), inMonth: dateISO >= first && dateISO <= last });
    }
    weeks.push(row);
    // Stop once the last day of the month is in the grid.
    if (row.some((cell) => cell.dateISO === last)) break;
  }
  return weeks;
}

/**
 * Count attendance records per date (optionally narrowed to one project),
 * using only the statuses the system already supports. Dates with no records
 * are simply absent from the map, which the calendar renders as no marker.
 */
export function summarizeAttendanceByDate(
  records: readonly Pick<Attendance, 'date' | 'project_id' | 'status'>[],
  projectId?: string
): Map<string, AttendanceDaySummary> {
  const summaries = new Map<string, AttendanceDaySummary>();
  for (const record of records) {
    if (projectId && projectId !== 'all' && record.project_id !== projectId) continue;
    const summary = summaries.get(record.date) ?? emptyDaySummary();
    if (record.status === 'present' || record.status === 'half_day' || record.status === 'absent' || record.status === 'leave') {
      summary[record.status] += 1;
    }
    summary.total += 1;
    summaries.set(record.date, summary);
  }
  return summaries;
}

/** Human-readable summary for the selected date, or a clear empty state. */
export function describeDaySummary(summary: AttendanceDaySummary | undefined): string {
  if (!summary || summary.total === 0) return 'No attendance records on this date.';
  const parts: string[] = [];
  if (summary.present) parts.push(`${summary.present} present`);
  if (summary.half_day) parts.push(`${summary.half_day} half day`);
  if (summary.absent) parts.push(`${summary.absent} absent`);
  if (summary.leave) parts.push(`${summary.leave} leave`);
  return `${summary.total} record${summary.total === 1 ? '' : 's'}: ${parts.join(', ')}.`;
}
