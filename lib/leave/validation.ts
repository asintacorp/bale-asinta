import type { SupervisorLeaveRequest } from '@/types';

export interface LeaveFormValues {
  startDate: string;
  endDate: string;
  reason: string;
}

/**
 * Client-side mirror of the server rules in
 * `submit_supervisor_leave_request`. The database re-checks everything, so
 * these messages only save a round trip — they are never the authority.
 */
export function validateLeaveForm(values: LeaveFormValues, todayISO: string): string | null {
  if (!values.startDate || !values.endDate) return 'Select a leave start and end date.';
  if (!/^\d{4}-\d{2}-\d{2}$/.test(values.startDate) || !/^\d{4}-\d{2}-\d{2}$/.test(values.endDate)) {
    return 'Select valid leave dates.';
  }
  if (values.endDate < values.startDate) return 'The end date cannot be earlier than the start date.';
  if (values.startDate < todayISO) return 'The leave start date cannot be in the past.';
  const reason = values.reason.trim();
  if (!reason) return 'Provide a reason for the leave request.';
  if (reason.length > 2000) return 'The reason must be at most 2000 characters.';
  return null;
}

export function validateReviewRemarks(remarks: string): string | null {
  if (remarks.trim().length > 2000) return 'Remarks must be at most 2000 characters.';
  return null;
}

/** True when two inclusive date ranges share at least one day. */
export function leaveRangesOverlap(aStart: string, aEnd: string, bStart: string, bEnd: string): boolean {
  return aStart <= bEnd && bStart <= aEnd;
}

/** Client-side pre-check against pending/approved requests (server enforces). */
export function overlapsActiveRequest(
  values: LeaveFormValues,
  existing: readonly Pick<SupervisorLeaveRequest, 'start_date' | 'end_date' | 'status'>[]
): boolean {
  return existing.some(
    (request) =>
      (request.status === 'pending' || request.status === 'approved') &&
      leaveRangesOverlap(values.startDate, values.endDate, request.start_date, request.end_date)
  );
}
