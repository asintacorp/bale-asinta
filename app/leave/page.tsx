'use client';

import React, { useMemo, useState } from 'react';
import { AppShell } from '@/components/layout/AppShell';
import { useAuth } from '@/lib/auth/authContext';
import { useDataStore } from '@/lib/data/store';
import { useToast } from '@/components/ui/Toast';
import { WorkspaceHeader } from '@/components/ui/WorkspaceHeader';
import { Badge } from '@/components/ui/Badge';
import { Button } from '@/components/ui/Button';
import { Input, Textarea } from '@/components/ui/Input';
import { Select } from '@/components/ui/Select';
import { Modal } from '@/components/ui/Modal';
import { EmptyState } from '@/components/ui/EmptyState';
import { useLeaveRequests } from '@/lib/leave/useLeaveRequests';
import { overlapsActiveRequest, validateLeaveForm, validateReviewRemarks } from '@/lib/leave/validation';
import { useManilaToday } from '@/lib/dates/useManilaToday';
import { formatDatePH } from '@/lib/email/format';
import type { SupervisorLeaveRequest, SupervisorLeaveStatus } from '@/types';

const STATUS_VARIANT: Record<SupervisorLeaveStatus, 'warning' | 'success' | 'danger'> = {
  pending: 'warning',
  approved: 'success',
  rejected: 'danger',
};

function LeavePageContent() {
  const { user, isFounder, isSupervisor, isLoading: authLoading } = useAuth();
  const { users } = useDataStore();
  const { showToast } = useToast();
  const today = useManilaToday();
  const { requests, loading, error, load, submit, review } = useLeaveRequests(Boolean(user) && !authLoading);

  const [startDate, setStartDate] = useState('');
  const [endDate, setEndDate] = useState('');
  const [reason, setReason] = useState('');
  const [formError, setFormError] = useState<string | null>(null);
  const [isSubmitting, setIsSubmitting] = useState(false);

  const [statusFilter, setStatusFilter] = useState<'all' | SupervisorLeaveStatus>('all');
  const [reviewTarget, setReviewTarget] = useState<SupervisorLeaveRequest | null>(null);
  const [decision, setDecision] = useState<'approved' | 'rejected'>('approved');
  const [remarks, setRemarks] = useState('');
  const [reviewError, setReviewError] = useState<string | null>(null);
  const [isReviewing, setIsReviewing] = useState(false);

  const reviewerName = useMemo(() => {
    const byId = new Map(users.map((candidate) => [candidate.id, candidate.name]));
    return (id: string | null) => (id ? byId.get(id) ?? 'Unknown' : '—');
  }, [users]);

  const filteredRequests = useMemo(
    () => (statusFilter === 'all' ? requests : requests.filter((request) => request.status === statusFilter)),
    [requests, statusFilter]
  );

  const handleSubmit = async (event: React.FormEvent) => {
    event.preventDefault();
    const values = { startDate, endDate, reason };
    const validationError = validateLeaveForm(values, today);
    if (validationError) {
      setFormError(validationError);
      return;
    }
    if (overlapsActiveRequest(values, requests)) {
      setFormError('This leave overlaps a pending or approved leave request.');
      return;
    }
    setFormError(null);
    setIsSubmitting(true);
    try {
      await submit(startDate, endDate, reason.trim());
      setStartDate('');
      setEndDate('');
      setReason('');
      showToast('success', 'Leave request submitted. A Founder will review it.');
    } catch (err) {
      setFormError(err instanceof Error ? err.message : 'Leave request could not be submitted.');
    } finally {
      setIsSubmitting(false);
    }
  };

  const handleReview = async (event: React.FormEvent) => {
    event.preventDefault();
    if (!reviewTarget) return;
    const validationError = validateReviewRemarks(remarks);
    if (validationError) {
      setReviewError(validationError);
      return;
    }
    setReviewError(null);
    setIsReviewing(true);
    try {
      const updated = await review(reviewTarget.id, decision, remarks);
      setReviewTarget(null);
      setRemarks('');
      setDecision('approved');
      showToast(
        'success',
        updated.payroll_conflict
          ? `Leave request ${decision}. Note: it overlaps a finalized payroll period, which was preserved for review.`
          : `Leave request ${decision}.`
      );
    } catch (err) {
      setReviewError(err instanceof Error ? err.message : 'Leave request could not be reviewed.');
    } finally {
      setIsReviewing(false);
    }
  };

  return (
    <AppShell>
      <div className="w-full space-y-5">
        <WorkspaceHeader
          eyebrow="Workforce"
          title="Supervisor Leave Requests"
          description={
            isFounder
              ? 'Review Supervisor leave requests. Approving or rejecting a request never changes attendance or payroll records.'
              : 'File your own unpaid leave request for Founder review. You cannot file leave for another Supervisor.'
          }
        />

        {isSupervisor && (
          <section aria-labelledby="file-leave-title" className="rounded-2xl border border-surface-border bg-white p-4 shadow-sm sm:p-5">
            <h2 id="file-leave-title" className="text-sm font-bold text-navy">File a leave request</h2>
            <p className="mt-1 text-xs text-ink-secondary">
              Signed in as {user?.name ?? 'Supervisor'}. Leave is unpaid and does not change attendance or payroll.
            </p>
            <form onSubmit={handleSubmit} className="mt-4 space-y-4">
              <div className="grid gap-4 sm:grid-cols-2">
                <Input
                  label="Start date"
                  type="date"
                  value={startDate}
                  min={today}
                  onChange={(event) => setStartDate(event.target.value)}
                  required
                />
                <Input
                  label="End date"
                  type="date"
                  value={endDate}
                  min={startDate || today}
                  onChange={(event) => setEndDate(event.target.value)}
                  required
                />
              </div>
              <Textarea
                label="Reason"
                value={reason}
                maxLength={2000}
                onChange={(event) => setReason(event.target.value)}
                placeholder="Briefly describe the reason for the leave."
                required
              />
              {formError && <p role="alert" className="text-sm text-status-danger">{formError}</p>}
              <div className="flex justify-end">
                <Button type="submit" isLoading={isSubmitting} disabled={isSubmitting}>
                  Review details &amp; submit
                </Button>
              </div>
            </form>
          </section>
        )}

        <section aria-labelledby="leave-requests-title" className="space-y-3">
          <div className="flex flex-wrap items-end justify-between gap-3">
            <h2 id="leave-requests-title" className="text-sm font-bold text-navy">
              {isFounder ? 'Leave request queue' : 'My leave requests'}
            </h2>
            {isFounder && (
              <Select
                aria-label="Filter by status"
                value={statusFilter}
                onChange={(event) => setStatusFilter(event.target.value as typeof statusFilter)}
                options={[
                  { label: 'All statuses', value: 'all' },
                  { label: 'Pending', value: 'pending' },
                  { label: 'Approved', value: 'approved' },
                  { label: 'Rejected', value: 'rejected' },
                ]}
              />
            )}
          </div>

          {loading && <p role="status" className="text-sm text-ink-secondary">Loading leave requests…</p>}
          {error && (
            <div className="space-y-2 rounded-xl border border-surface-border bg-white p-4 text-sm">
              <p role="alert" className="text-status-danger">Leave requests could not be loaded.</p>
              <Button type="button" variant="secondary" size="sm" onClick={() => void load()}>Retry</Button>
            </div>
          )}

          {!loading && !error && filteredRequests.length === 0 && (
            <EmptyState
              title={isFounder ? 'No leave requests match' : 'No leave requests yet'}
              description={isFounder ? 'No Supervisor leave requests match this filter.' : 'Leave requests you file will appear here.'}
            />
          )}

          <div className="space-y-2">
            {filteredRequests.map((request) => (
              <article key={request.id} className="rounded-2xl border border-surface-border bg-white p-4 shadow-sm">
                <div className="flex flex-wrap items-start justify-between gap-3">
                  <div className="min-w-0 space-y-1">
                    <p className="text-sm font-bold text-navy">
                      {isFounder ? `${reviewerName(request.supervisor_id)} · ` : ''}
                      {formatDatePH(request.start_date)} → {formatDatePH(request.end_date)}
                    </p>
                    <p className="text-xs text-ink-secondary">Submitted {formatDatePH(request.submitted_at.slice(0, 10))}</p>
                    <p className="text-sm text-ink-primary">{request.reason}</p>
                    {request.remarks && (
                      <p className="text-xs text-ink-secondary">
                        Founder remarks: <span className="font-medium text-navy">{request.remarks}</span>
                        {request.reviewed_at && ` · Decided ${formatDatePH(request.reviewed_at.slice(0, 10))} by ${reviewerName(request.reviewed_by)}`}
                      </p>
                    )}
                    {request.payroll_conflict && (
                      <p role="alert" className="text-xs font-medium text-status-warning">
                        Overlaps a finalized payroll period — the finalized payroll was preserved; please review.
                      </p>
                    )}
                  </div>
                  <div className="flex items-center gap-2">
                    <Badge variant={STATUS_VARIANT[request.status]} size="sm">{request.status}</Badge>
                    {isFounder && request.status === 'pending' && (
                      <Button
                        type="button"
                        variant="secondary"
                        size="sm"
                        onClick={() => {
                          setReviewTarget(request);
                          setDecision('approved');
                          setRemarks('');
                          setReviewError(null);
                        }}
                      >
                        Review
                      </Button>
                    )}
                  </div>
                </div>
              </article>
            ))}
          </div>
        </section>
      </div>

      <Modal
        isOpen={Boolean(reviewTarget)}
        onClose={() => !isReviewing && setReviewTarget(null)}
        title="Review leave request"
        description={reviewTarget ? `${formatDatePH(reviewTarget.start_date)} → ${formatDatePH(reviewTarget.end_date)} · ${reviewerName(reviewTarget.supervisor_id)}` : ''}
      >
        {reviewTarget && (
          <form onSubmit={handleReview} className="space-y-4 text-xs">
            <p className="text-sm text-ink-primary">{reviewTarget.reason}</p>
            <Select
              label="Decision"
              value={decision}
              onChange={(event) => setDecision(event.target.value as 'approved' | 'rejected')}
              options={[
                { label: 'Approve', value: 'approved' },
                { label: 'Reject', value: 'rejected' },
              ]}
            />
            <Textarea
              label="Remarks (optional)"
              value={remarks}
              maxLength={2000}
              onChange={(event) => setRemarks(event.target.value)}
              placeholder="Optional note for the Supervisor."
            />
            {reviewError && <p role="alert" className="text-sm text-status-danger">{reviewError}</p>}
            <div className="flex justify-end gap-2">
              <Button type="button" variant="ghost" onClick={() => setReviewTarget(null)} disabled={isReviewing}>Cancel</Button>
              <Button type="submit" isLoading={isReviewing} disabled={isReviewing}>
                {decision === 'approved' ? 'Approve leave' : 'Reject leave'}
              </Button>
            </div>
          </form>
        )}
      </Modal>
    </AppShell>
  );
}

export default function LeavePage() {
  return <LeavePageContent />;
}
