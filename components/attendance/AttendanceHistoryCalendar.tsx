'use client';

import React from 'react';
import { ChevronLeft, ChevronRight } from 'lucide-react';
import {
  buildMonthGrid,
  describeDaySummary,
  type AttendanceDaySummary,
} from '@/lib/attendance/calendar';

const WEEKDAYS = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

const DOT_CLASS: Record<keyof Omit<AttendanceDaySummary, 'total'>, string> = {
  present: 'bg-status-success',
  half_day: 'bg-status-warning',
  absent: 'bg-status-danger',
  leave: 'bg-blue-500',
};

interface AttendanceHistoryCalendarProps {
  /** First day (`YYYY-MM-DD`) of the displayed month. */
  monthCursor: string;
  /** Selected date (`YYYY-MM-DD`), usually the history date filter. */
  selectedDate: string;
  todayISO: string;
  /** Attendance counts by date, already scoped to the active site filter. */
  summariesByDate: Map<string, AttendanceDaySummary>;
  onMonthChange: (monthCursor: string) => void;
  onSelectDate: (dateISO: string) => void;
}

/**
 * Read-only month calendar for Attendance History. Selecting a day only
 * moves the existing history date filter — nothing here writes attendance,
 * so older records stay read-only exactly as the terminal enforces them.
 */
export const AttendanceHistoryCalendar: React.FC<AttendanceHistoryCalendarProps> = ({
  monthCursor,
  selectedDate,
  todayISO,
  summariesByDate,
  onMonthChange,
  onSelectDate,
}) => {
  const weeks = buildMonthGrid(monthCursor);
  const [year, month] = monthCursor.split('-').map(Number);
  const monthLabel = new Date(Date.UTC(year, month - 1, 1)).toLocaleDateString('en-US', {
    month: 'long',
    year: 'numeric',
    timeZone: 'UTC',
  });
  const selectedSummary = summariesByDate.get(selectedDate);
  const isCurrentMonth = monthCursor.slice(0, 7) === todayISO.slice(0, 7);

  return (
    <section aria-label="Attendance history calendar" className="rounded-2xl border border-surface-border bg-white p-3.5 shadow-sm sm:p-4">
      <div className="flex items-center justify-between gap-2">
        <button
          type="button"
          aria-label="Previous month"
          onClick={() => {
            const previous = new Date(Date.UTC(year, month - 2, 1));
            onMonthChange(previous.toISOString().slice(0, 10));
          }}
          className="inline-flex min-h-11 min-w-11 items-center justify-center rounded-lg hover:bg-surface-inset focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-brand"
        >
          <ChevronLeft className="h-4 w-4" aria-hidden="true" />
        </button>
        <div className="text-center">
          <h3 className="text-sm font-bold text-navy">{monthLabel}</h3>
          <p className="text-[11px] text-ink-secondary">Tap a date to view its attendance</p>
        </div>
        <button
          type="button"
          aria-label="Next month"
          disabled={isCurrentMonth}
          onClick={() => {
            const next = new Date(Date.UTC(year, month, 1));
            onMonthChange(next.toISOString().slice(0, 10));
          }}
          className="inline-flex min-h-11 min-w-11 items-center justify-center rounded-lg hover:bg-surface-inset focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-brand disabled:opacity-40 disabled:hover:bg-transparent"
        >
          <ChevronRight className="h-4 w-4" aria-hidden="true" />
        </button>
      </div>

      <div className="mt-3 grid grid-cols-7 gap-1 text-center text-[10px] font-semibold uppercase tracking-wide text-ink-muted">
        {WEEKDAYS.map((day) => (
          <span key={day} className="py-1">{day}</span>
        ))}
      </div>

      <div className="space-y-1">
        {weeks.map((week) => (
          <div key={week[0].dateISO} className="grid grid-cols-7 gap-1">
            {week.map((cell) => {
              const summary = summariesByDate.get(cell.dateISO);
              const isSelected = cell.dateISO === selectedDate;
              const isToday = cell.dateISO === todayISO;
              const isFuture = cell.dateISO > todayISO;
              const presentStatuses = (['present', 'half_day', 'absent', 'leave'] as const).filter(
                (status) => (summary?.[status] ?? 0) > 0
              );
              return (
                <button
                  key={cell.dateISO}
                  type="button"
                  disabled={isFuture}
                  aria-label={`${cell.dateISO}${summary ? ` — ${describeDaySummary(summary)}` : ' — no attendance records'}${isToday ? ' (today)' : ''}${isSelected ? ' (selected)' : ''}`}
                  aria-pressed={isSelected}
                  onClick={() => onSelectDate(cell.dateISO)}
                  className={`flex min-h-11 flex-col items-center justify-center gap-0.5 rounded-lg px-1 py-1 text-xs font-semibold transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-brand disabled:opacity-40 ${
                    isSelected
                      ? 'bg-brand text-white shadow-sm'
                      : isToday
                        ? 'bg-surface-inset text-navy ring-2 ring-brand'
                        : cell.inMonth
                          ? 'text-navy hover:bg-surface-inset'
                          : 'text-ink-muted hover:bg-surface-inset'
                  }`}
                >
                  <span>{cell.day}</span>
                  <span className="flex h-1.5 items-center gap-0.5" aria-hidden="true">
                    {presentStatuses.map((status) => (
                      <span
                        key={status}
                        className={`h-1.5 w-1.5 rounded-full ${isSelected ? 'bg-white' : DOT_CLASS[status]}`}
                      />
                    ))}
                  </span>
                </button>
              );
            })}
          </div>
        ))}
      </div>

      <p className="mt-3 text-xs leading-relaxed text-ink-secondary" aria-live="polite">
        <span className="font-semibold text-navy">{selectedDate}</span> — {describeDaySummary(selectedSummary)}{' '}
        <span className="text-ink-muted">Read-only history; editing still follows the today / yesterday rules.</span>
      </p>

      <div className="mt-2 flex flex-wrap gap-x-4 gap-y-1 text-[11px] text-ink-secondary">
        <span className="inline-flex items-center gap-1.5"><span className="h-1.5 w-1.5 rounded-full bg-status-success" /> Present</span>
        <span className="inline-flex items-center gap-1.5"><span className="h-1.5 w-1.5 rounded-full bg-status-warning" /> Half day</span>
        <span className="inline-flex items-center gap-1.5"><span className="h-1.5 w-1.5 rounded-full bg-status-danger" /> Absent</span>
        <span className="inline-flex items-center gap-1.5"><span className="h-1.5 w-1.5 rounded-full bg-blue-500" /> Leave</span>
      </div>
    </section>
  );
};
