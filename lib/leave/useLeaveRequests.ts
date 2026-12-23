'use client';

import { useCallback, useEffect, useRef, useState } from 'react';
import { createClient } from '@/lib/supabase/client';
import type { SupervisorLeaveRequest } from '@/types';

function parseLeaveRequest(row: unknown): SupervisorLeaveRequest {
  if (!row || typeof row !== 'object') throw new Error('Invalid leave request response');
  const value = row as Record<string, unknown>;
  if (
    typeof value.id !== 'string' ||
    typeof value.supervisor_id !== 'string' ||
    typeof value.start_date !== 'string' ||
    typeof value.end_date !== 'string' ||
    typeof value.reason !== 'string' ||
    !['pending', 'approved', 'rejected'].includes(String(value.status)) ||
    typeof value.submitted_at !== 'string'
  ) {
    throw new Error('Invalid leave request response');
  }
  return {
    id: value.id,
    supervisor_id: value.supervisor_id,
    start_date: value.start_date,
    end_date: value.end_date,
    reason: value.reason,
    status: value.status as SupervisorLeaveRequest['status'],
    submitted_at: value.submitted_at,
    reviewed_by: typeof value.reviewed_by === 'string' ? value.reviewed_by : null,
    reviewed_at: typeof value.reviewed_at === 'string' ? value.reviewed_at : null,
    remarks: typeof value.remarks === 'string' ? value.remarks : null,
    payroll_conflict: value.payroll_conflict === true,
  };
}

/**
 * Loads leave requests through RLS (Supervisors see only their own;
 * Founders see all) and writes only through the Founder/Supervisor RPCs,
 * which enforce the remaining rules server-side.
 */
export function useLeaveRequests(enabled: boolean) {
  const [requests, setRequests] = useState<SupervisorLeaveRequest[]>([]);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const requestId = useRef(0);

  const load = useCallback(async () => {
    if (!enabled) return;
    const token = ++requestId.current;
    setLoading(true);
    setError(null);
    try {
      const { data, error: queryError } = await createClient()
        .from('supervisor_leave_requests')
        .select('*')
        .order('submitted_at', { ascending: false });
      if (queryError) throw new Error(queryError.message);
      if (token !== requestId.current) return;
      setRequests((data ?? []).map(parseLeaveRequest));
    } catch (err) {
      if (token !== requestId.current) return;
      setError(err instanceof Error ? err.message : 'Unable to load leave requests.');
    } finally {
      if (token === requestId.current) setLoading(false);
    }
  }, [enabled]);

  useEffect(() => {
    void load();
  }, [load]);

  const submit = useCallback(
    async (startDate: string, endDate: string, reason: string) => {
      const { data, error: rpcError } = await createClient().rpc('submit_supervisor_leave_request', {
        p_start_date: startDate,
        p_end_date: endDate,
        p_reason: reason,
      });
      if (rpcError) throw new Error(rpcError.message);
      const created = parseLeaveRequest(data);
      setRequests((prev) => [created, ...prev]);
      return created;
    },
    []
  );

  const review = useCallback(
    async (requestIdValue: string, decision: 'approved' | 'rejected', remarks: string) => {
      const { data, error: rpcError } = await createClient().rpc('review_supervisor_leave_request', {
        p_request_id: requestIdValue,
        p_decision: decision,
        p_remarks: remarks.trim() ? remarks.trim() : null,
      });
      if (rpcError) throw new Error(rpcError.message);
      const updated = parseLeaveRequest(data);
      setRequests((prev) => prev.map((request) => (request.id === updated.id ? updated : request)));
      return updated;
    },
    []
  );

  return { requests, loading, error, load, submit, review };
}
