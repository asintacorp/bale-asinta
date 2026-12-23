-- Supervisor leave filing.
--
-- Supervisors file their own unpaid leave requests; Founders approve or
-- reject them. All writes go through the two SECURITY DEFINER functions
-- below, which re-check role, date range, overlap and pending-only rules
-- server-side. Direct INSERT/UPDATE/DELETE on the table is revoked from
-- every client role; reads are RLS-scoped (own requests for Supervisors,
-- all requests for Founders). No attendance or payroll rows are modified:
-- an approved request is a record for the Founder to act on, not an
-- automatic attendance or payroll change. If an approved request overlaps
-- a finalized (approved/paid) payroll voucher for a worker linked to the
-- Supervisor, the voucher is preserved and the request is flagged with
-- payroll_conflict = true for authorized review.
--
-- Notifications reuse public.user_notifications: the event types and the
-- leave_request_id column are added here, and a trigger emits
-- leave_request_submitted (to every Founder) and
-- leave_request_approved / leave_request_rejected (to the Supervisor).
-- No email or SMS is sent. Idempotent: safe to re-run.

CREATE TABLE IF NOT EXISTS public.supervisor_leave_requests (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  supervisor_id UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
  start_date DATE NOT NULL,
  end_date DATE NOT NULL,
  reason TEXT NOT NULL CHECK (length(btrim(reason)) BETWEEN 1 AND 2000),
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
  submitted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  reviewed_by UUID REFERENCES public.users(id) ON DELETE SET NULL,
  reviewed_at TIMESTAMPTZ,
  remarks TEXT CHECK (remarks IS NULL OR length(btrim(remarks)) <= 2000),
  payroll_conflict BOOLEAN NOT NULL DEFAULT FALSE,
  CHECK (end_date >= start_date),
  CHECK ((status = 'pending' AND reviewed_by IS NULL AND reviewed_at IS NULL)
         OR (status IN ('approved', 'rejected') AND reviewed_by IS NOT NULL AND reviewed_at IS NOT NULL))
);

CREATE INDEX IF NOT EXISTS idx_supervisor_leave_requests_supervisor_submitted
  ON public.supervisor_leave_requests (supervisor_id, submitted_at DESC);
CREATE INDEX IF NOT EXISTS idx_supervisor_leave_requests_status_submitted
  ON public.supervisor_leave_requests (status, submitted_at DESC);

ALTER TABLE public.supervisor_leave_requests ENABLE ROW LEVEL SECURITY;
REVOKE ALL PRIVILEGES ON TABLE public.supervisor_leave_requests FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.supervisor_leave_requests TO authenticated;

DROP POLICY IF EXISTS "Supervisors read their own leave requests" ON public.supervisor_leave_requests;
CREATE POLICY "Supervisors read their own leave requests"
  ON public.supervisor_leave_requests FOR SELECT TO authenticated
  USING (supervisor_id = auth.uid());

DROP POLICY IF EXISTS "Founders read all leave requests" ON public.supervisor_leave_requests;
CREATE POLICY "Founders read all leave requests"
  ON public.supervisor_leave_requests FOR SELECT TO authenticated
  USING (public.is_founder());

-- Leave events in the existing per-user notification table. Advance
-- notifications keep their amount; leave events carry no amount, so
-- requested_amount becomes nullable (existing rows keep their values).
ALTER TABLE public.user_notifications
  ADD COLUMN IF NOT EXISTS leave_request_id UUID
    REFERENCES public.supervisor_leave_requests(id) ON DELETE SET NULL;
ALTER TABLE public.user_notifications ALTER COLUMN requested_amount DROP NOT NULL;
ALTER TABLE public.user_notifications DROP CONSTRAINT IF EXISTS user_notifications_event_type_check;
ALTER TABLE public.user_notifications ADD CONSTRAINT user_notifications_event_type_check
  CHECK (event_type IN (
    'advance_request_submitted',
    'advance_request_approved',
    'advance_request_rejected',
    'advance_request_issued',
    'leave_request_submitted',
    'leave_request_approved',
    'leave_request_rejected'
  ));
CREATE UNIQUE INDEX IF NOT EXISTS user_notifications_leave_event_once
  ON public.user_notifications (recipient_id, leave_request_id, event_type)
  WHERE leave_request_id IS NOT NULL;

CREATE OR REPLACE FUNCTION public.submit_supervisor_leave_request(
  p_start_date date,
  p_end_date date,
  p_reason text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_supervisor_id uuid;
  v_role text;
  v_email text;
  v_new public.supervisor_leave_requests%ROWTYPE;
BEGIN
  v_supervisor_id := auth.uid();
  IF v_supervisor_id IS NULL THEN
    RAISE EXCEPTION 'Sign in before filing a leave request.' USING ERRCODE = '28000';
  END IF;
  SELECT role, email INTO v_role, v_email FROM public.users WHERE id = v_supervisor_id;
  IF NOT FOUND OR v_role IS DISTINCT FROM 'supervisor' THEN
    RAISE EXCEPTION 'Only Supervisors can file leave requests.' USING ERRCODE = '42501';
  END IF;
  IF p_start_date IS NULL OR p_end_date IS NULL THEN
    RAISE EXCEPTION 'Select a leave start and end date.' USING ERRCODE = '22023';
  END IF;
  IF p_end_date < p_start_date THEN
    RAISE EXCEPTION 'The end date cannot be earlier than the start date.' USING ERRCODE = '22023';
  END IF;
  IF p_start_date < (now() AT TIME ZONE 'Asia/Manila')::date THEN
    RAISE EXCEPTION 'The leave start date cannot be in the past.' USING ERRCODE = '22023';
  END IF;
  IF p_reason IS NULL OR length(btrim(p_reason)) < 1 OR length(btrim(p_reason)) > 2000 THEN
    RAISE EXCEPTION 'Provide a reason of at most 2000 characters.' USING ERRCODE = '22023';
  END IF;

  -- Serialize submissions per Supervisor so two concurrent filings cannot
  -- both pass the overlap check.
  PERFORM pg_advisory_xact_lock(hashtext('supervisor_leave:' || v_supervisor_id::text));

  IF EXISTS (
    SELECT 1 FROM public.supervisor_leave_requests
    WHERE supervisor_id = v_supervisor_id
      AND status IN ('pending', 'approved')
      AND start_date <= p_end_date
      AND p_start_date <= end_date
  ) THEN
    RAISE EXCEPTION 'This leave overlaps a pending or approved leave request.' USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.supervisor_leave_requests (supervisor_id, start_date, end_date, reason)
  VALUES (v_supervisor_id, p_start_date, p_end_date, btrim(p_reason))
  RETURNING * INTO v_new;

  INSERT INTO public.audit_log (actor_id, actor_email, action, table_name, record_id, before_row, after_row)
  VALUES (v_supervisor_id, v_email, 'insert', 'supervisor_leave_requests', v_new.id, NULL, to_jsonb(v_new));

  RETURN to_jsonb(v_new);
END;
$$;

CREATE OR REPLACE FUNCTION public.review_supervisor_leave_request(
  p_request_id uuid,
  p_decision text,
  p_remarks text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_before public.supervisor_leave_requests%ROWTYPE;
  v_after public.supervisor_leave_requests%ROWTYPE;
  v_email text;
  v_payroll_conflict boolean := false;
BEGIN
  IF public.is_founder() IS NOT TRUE THEN
    RAISE EXCEPTION 'Founder access is required.' USING ERRCODE = '42501';
  END IF;
  IF p_decision IS NULL OR p_decision NOT IN ('approved', 'rejected') THEN
    RAISE EXCEPTION 'Decision must be approved or rejected.' USING ERRCODE = '22023';
  END IF;
  IF p_remarks IS NOT NULL AND length(btrim(p_remarks)) > 2000 THEN
    RAISE EXCEPTION 'Remarks must be at most 2000 characters.' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_before FROM public.supervisor_leave_requests WHERE id = p_request_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Leave request not found.' USING ERRCODE = 'P0002'; END IF;
  IF v_before.status <> 'pending' THEN
    RAISE EXCEPTION 'Only pending leave requests can be reviewed. This request was already processed.' USING ERRCODE = '22023';
  END IF;

  -- Preserve finalized payroll: never modify it here. Only flag when an
  -- approved request overlaps a finalized voucher for a worker linked to
  -- the Supervisor by account id or by name (the linkage heuristic already
  -- used for payroll generation).
  IF p_decision = 'approved' AND EXISTS (
    SELECT 1 FROM public.payroll
    WHERE status IN ('approved', 'paid')
      AND period_start <= v_before.end_date
      AND v_before.start_date <= period_end
      AND (
        worker_id = v_before.supervisor_id
        OR EXISTS (
          SELECT 1 FROM public.workers w
          JOIN public.users u ON u.role = 'supervisor'
          WHERE w.id = public.payroll.worker_id
            AND (u.id = v_before.supervisor_id
                 OR lower(btrim(u.name)) = lower(btrim(w.name)))
        )
      )
  ) THEN
    v_payroll_conflict := true;
  END IF;

  UPDATE public.supervisor_leave_requests
  SET status = p_decision,
      reviewed_by = auth.uid(),
      reviewed_at = NOW(),
      remarks = NULLIF(btrim(p_remarks), ''),
      payroll_conflict = v_payroll_conflict
  WHERE id = p_request_id
  RETURNING * INTO v_after;

  SELECT email INTO v_email FROM public.users WHERE id = auth.uid();
  INSERT INTO public.audit_log (actor_id, actor_email, action, table_name, record_id, before_row, after_row)
  VALUES (auth.uid(), v_email, 'update', 'supervisor_leave_requests', v_before.id, to_jsonb(v_before), to_jsonb(v_after));

  RETURN to_jsonb(v_after);
END;
$$;

REVOKE ALL ON FUNCTION public.submit_supervisor_leave_request(date, date, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.review_supervisor_leave_request(uuid, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_supervisor_leave_request(date, date, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.review_supervisor_leave_request(uuid, text, text) TO authenticated;

CREATE OR REPLACE FUNCTION public.notify_supervisor_leave_event()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    INSERT INTO public.user_notifications (recipient_id, event_type, leave_request_id)
    SELECT app_user.id, 'leave_request_submitted', NEW.id
    FROM public.users AS app_user
    WHERE app_user.role = 'founder'
    ON CONFLICT (recipient_id, leave_request_id, event_type) WHERE leave_request_id IS NOT NULL DO NOTHING;
  ELSIF OLD.status IS DISTINCT FROM NEW.status AND NEW.status IN ('approved', 'rejected') THEN
    INSERT INTO public.user_notifications (recipient_id, event_type, leave_request_id)
    VALUES (NEW.supervisor_id,
            CASE NEW.status WHEN 'approved' THEN 'leave_request_approved' ELSE 'leave_request_rejected' END,
            NEW.id)
    ON CONFLICT (recipient_id, leave_request_id, event_type) WHERE leave_request_id IS NOT NULL DO NOTHING;
  ELSE
    RETURN NEW;
  END IF;
  RETURN NEW;
END;
$$;

-- Supabase default privileges pre-grant EXECUTE to anon/authenticated at
-- creation, so revoke from both; the SECURITY DEFINER trigger still fires
-- because trigger invocation does not depend on the caller's EXECUTE right.
REVOKE ALL ON FUNCTION public.notify_supervisor_leave_event() FROM PUBLIC, anon;

DROP TRIGGER IF EXISTS notify_supervisor_leave_event ON public.supervisor_leave_requests;
CREATE TRIGGER notify_supervisor_leave_event
  AFTER INSERT OR UPDATE OF status ON public.supervisor_leave_requests
  FOR EACH ROW EXECUTE FUNCTION public.notify_supervisor_leave_event();

NOTIFY pgrst, 'reload schema';
