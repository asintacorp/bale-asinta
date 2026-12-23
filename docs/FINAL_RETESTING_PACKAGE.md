# Final Retesting Package — Attendance Calendar, Company Tagline, Supervisor Leave Filing

Branch: `arena/f4f58997-bale-asinta` (base `9a8228d`). The leave migration was applied to the hosted project on 2026-12-23 with the user's authorization (hosted migration `supervisor_leave_requests`, verified live). The advance-deduction repair migration (`20261223000000`) was also applied live on 2026-12-23 as hosted migration `20261223030509`.

---

## 1. Implementation summary

### Feature 1 — Attendance History Calendar
The existing Attendance History tab now includes a read-only, Monday-first month calendar above the history list. The calendar is driven by the same `attendance` records already loaded for the page (RLS-scoped to the Supervisor's assigned projects, or all projects for Founders), so it shows real database records and the existing statuses (`present`, `half_day`, `absent`, `leave`). Previous/next month navigation, a today shortcut, and date selection are supported. Selecting a date sets the existing History date filter, so the sheet list below shows exactly that day's records. Dates with records show colored status dots; the selected date and today have distinct styling; future dates are disabled; days without records show an empty state. Records older than yesterday remain read-only — the calendar itself is read-only and no edit controls were added. No payroll-computation code was touched. All date handling uses the Philippine-timezone helpers in `lib/dates/manila.ts`.

### Feature 2 — Company tagline
The exact official tagline `architecture curated to your style.` is stored once in `lib/branding/tagline.ts` and rendered through a reusable `CompanyTagline` component that always renders it italic, lowercase, with the final period and no quotation marks. It appears below the branding on the login page (hero and secondary branding areas), directly under the "Studio overview" heading on the Founder dashboard, and in the Firm Profile card in Settings. The previous capitalized variant ("Architecture curated to your style — built with quality and precision.") was removed from the codebase.

### Feature 3 — Supervisor leave filing
A new `supervisor_leave_requests` table stores `pending` / `approved` / `rejected` requests with start and end dates, reason, submission timestamp, reviewer identity and decision timestamp, and optional remarks. Supervisors file only for themselves through the `submit_supervisor_leave_request` RPC, which enforces (server-side) required fields, end date not earlier than start date, no past start dates, and no overlap with pending or approved requests. Founders review through `review_supervisor_leave_request`, which enforces Founder-only decisions and pending-only processing. Direct INSERT/UPDATE/DELETE on the table is revoked for client roles; reads are RLS-scoped (Supervisors see only their own requests, Founders see all). Submission, approval, and rejection are written to `audit_log`. Approved requests do not modify attendance or payroll; when an approval overlaps a finalized (approved/paid) payroll voucher for the Supervisor, the voucher is preserved and the request is flagged `payroll_conflict` for review. Notifications reuse `user_notifications`: Founders are notified on submission and the Supervisor on approval or rejection, in-app only — no email or SMS. Leave remains unpaid; no leave credits or fixed maximum days were added.

---

## 2. Modified and new files

### Modified
- `app/attendance/page.tsx` — mounts the calendar in the History tab and wires date selection to the existing date filter.
- `app/page.tsx` — replaces both paraphrased branding lines with the official tagline.
- `app/dashboard/page.tsx` — tagline under "Studio overview".
- `app/settings/page.tsx` — Firm Profile card uses the official tagline.
- `components/layout/Navbar.tsx` — Leave navigation for Founders and Supervisors; leave notifications in the notification panel (Founder: new request; Supervisor: approval/rejection).
- `lib/data/store.tsx` — notification amount mapping tolerates leave events (null amount).
- `types/index.ts` — leave request types; notification types extended for leave events.
- `scripts/build-apply-sql.mjs` — includes the two new migrations in the upgrade bundle.
- `supabase/apply/fresh-install.sql`, `supabase/apply/upgrade-hardening.sql` — regenerated bundles.

### New
- `lib/branding/tagline.ts` — single source of truth for the tagline.
- `components/ui/CompanyTagline.tsx` — reusable italic tagline renderer.
- `lib/attendance/calendar.ts` — month-grid, month-bound, and per-date status-summary helpers.
- `components/attendance/AttendanceHistoryCalendar.tsx` — read-only history calendar.
- `supabase/migrations/20261223000001_supervisor_leave_requests.sql` — leave table, RLS, RPCs, notifications, audit.
- `lib/leave/validation.ts` — client-side mirror of server validation.
- `lib/leave/useLeaveRequests.ts` — RLS reads; writes only through the RPCs.
- `app/leave/page.tsx` — Supervisor filing form and history; Founder queue with status filter and review modal.
- `tests/attendance-calendar.test.ts`, `tests/company-tagline.test.ts`, `tests/leave-validation.test.ts`, `tests/supervisor-leave-db.test.ts` — new tests.
- `supabase/migrations/20261223000000_repair_advance_deduction_rpc.sql`, `tests/advance-deduction-repair.test.ts`, `docs/PAYROLL_SALARY_FORMULA_EVIDENCE.md` — advance-deduction repair (already applied live; see prior work).

---

## 3. SQL migration and safe application instructions

### 3.1 Leave migration (applied live 2026-12-23, hosted migration `supervisor_leave_requests`)

Apply the file `supabase/migrations/20261223000001_supervisor_leave_requests.sql` in full. The complete script is reproduced below verbatim.

```sql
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

REVOKE ALL ON FUNCTION public.notify_supervisor_leave_event() FROM PUBLIC;

DROP TRIGGER IF EXISTS notify_supervisor_leave_event ON public.supervisor_leave_requests;
CREATE TRIGGER notify_supervisor_leave_event
  AFTER INSERT OR UPDATE OF status ON public.supervisor_leave_requests
  FOR EACH ROW EXECUTE FUNCTION public.notify_supervisor_leave_event();

NOTIFY pgrst, 'reload schema';
```

### 3.2 How to apply safely

1. **Already applied (2026-12-23, with authorization).** For any other project, authorize first and test on a staging project or a local Supabase instance first.
2. **Back up / snapshot** the hosted project before applying.
3. **Apply exactly one artifact:** either run the single migration file above through the Supabase SQL editor (or `supabase db push`), or — for an already-migrated project — run the regenerated `supabase/apply/upgrade-hardening.sql` bundle, which includes this migration and the advance-deduction repair. Do not hand-edit the generated bundles; regenerate with `node scripts/build-apply-sql.mjs`.
4. The script is **idempotent** (`CREATE TABLE IF NOT EXISTS`, `CREATE OR REPLACE`, `DROP POLICY IF EXISTS`, `DROP TRIGGER IF EXISTS`), so re-running it is safe and does not delete existing data. It does not modify any existing records.
5. **Verify after applying** (run as a read-only check):
   - `SELECT id, supervisor_id, status, submitted_at FROM public.supervisor_leave_requests;` (expect zero rows initially).
   - `SELECT proname FROM pg_proc WHERE proname IN ('submit_supervisor_leave_request', 'review_supervisor_leave_request');` (expect two rows).
   - `SELECT has_function_privilege('authenticated', 'public.submit_supervisor_leave_request(date,date,text)', 'execute');` (expect `true`).
6. The application code is compatible before the migration is applied only in the sense that the `/leave` page will show an error state with a retry button if the table is missing; it does not fall back to mock data.

### 3.3 Advance-deduction repair (already applied live)

`20261223000000_repair_advance_deduction_rpc.sql` was applied on 2026-12-23 as hosted migration `20261223030509` on project `bale` (`ftpbdvbmvvktiwbocqix`). No further action is needed unless the project is rebuilt from `supabase/apply/fresh-install.sql` or `upgrade-hardening.sql`, both of which now include it.

---

## 4. Testing results (actual)

### Automated tests run in this session
- Targeted feature tests: `attendance-calendar`, `company-tagline`, `leave-validation`, `supervisor-leave-db` (PostgreSQL via PGlite: filing, validation, overlap rules, Founder-only review, finalized-payroll flagging, RLS isolation, notifications, audit), `advance-deduction-repair`, `migrations-parse` — **76 passed, 0 failed**.
- Full suite (`npm test`): **900 tests — 860 passed, 29 failed, 11 skipped**. The 29 failures are confined to four files (`expense-receipt-ux`, `invoice-payment-store`, `payroll-snapshot-store`, `project-privacy-store`) and were reproduced on the clean base tree before this work; they are pre-existing and unrelated to these changes.
- TypeScript: `npx tsc --noEmit` — **no errors**.
- Lint: `npm run lint` — **no warnings or errors**.
- Production build: `npm run build` — **succeeded**; the `/leave` route was generated.

### Manually executed tests
- None. No browser, test login, or hosted environment was available in this workspace, so no page was opened and no screenshot was captured. The leave migration was **not** executed against the hosted database; its behavior was proven only in the embedded PGlite harness.

### Tests requiring client participation
- All UI acceptance tests below (calendar navigation, tagline placement, leave filing/review flow, notifications). These require real Founder and Supervisor accounts and a deployed build with the leave migration applied.

---

## 5. Client retesting guide

Use two accounts: one Founder and one Supervisor (preferably two Supervisors to confirm isolation). Test in a staging environment or with clearly marked test data; no production payroll should be touched.

1. **Tagline.** Log in and confirm the tagline appears below the logo/name in italic lowercase as `architecture curated to your style.` with a final period and no quotation marks. Open the Founder dashboard and confirm the tagline sits under "Studio overview". Open Settings → Firm Profile and confirm it appears there.
2. **Attendance calendar.** As a Supervisor, open Attendance → History. Confirm the calendar shows the current month in Monday-first layout. Navigate to a previous month with records and select a date; confirm the sheet list below updates to that date only. Confirm colored dots match statuses, the selected date and today look different, future dates cannot be selected, and a date without records shows an empty state. Confirm the project filter still works and that dates older than yesterday cannot be edited from the calendar.
3. **Leave filing (Supervisor).** Open Leave → File a leave request. Submit a valid request (start ≤ end, reason filled). Confirm it appears as `pending` in "My leave requests". Try an end date before the start date, a past start date, and an overlapping range — each must be rejected with a message. Submit an overlapping request after the first is rejected to confirm it is then allowed.
4. **Founder review.** As the Founder, open Leave. Confirm the new request appears in the queue with the Supervisor's name and status filter works. Open Review, choose Approve with remarks, and confirm the status becomes `approved` with the reviewer's name and date, and that the request can no longer be reviewed. Repeat with a second request and Reject.
5. **Notifications.** Confirm the Founder received an in-app notification on submission and the Supervisor received one on approval/rejection. Confirm no email or SMS was sent.
6. **Isolation.** As a second Supervisor, confirm the first Supervisor's requests do not appear.
7. **Payroll protection.** If an approved leave overlaps an already-approved or paid payroll period for that Supervisor, confirm the payroll voucher is unchanged and the leave request is flagged for review.

---

## 6. Screenshot requirements

The client (or the person retesting with real accounts) should capture, at minimum:

1. Login page showing the italic lowercase tagline below the logo/name.
2. Founder dashboard showing the tagline under "Studio overview".
3. Attendance → History with the calendar open on a previous month showing status dots and a selected date, with the matching sheet list below.
4. Attendance → History on a date with no records, showing the empty state.
5. Leave page (Supervisor) with the filing form and a pending request in history.
6. Leave page (Founder) with the request queue, including the Supervisor's name.
7. Review modal with decision and remarks, and the resulting approved/rejected entry.
8. Notification panel showing a leave submission (Founder) or decision (Supervisor).
9. Any error message shown for an invalid range or overlapping request.

No screenshots were captured during implementation; none are claimed here.

---

## 7. Chapter 4 descriptions (third person, past tense)

**Attendance history calendar.** The system presented a read-only calendar within the existing Attendance History module. The calendar displayed a Monday-first month view that allowed users to navigate between months and select historical dates. Dates containing attendance records were marked with color indicators corresponding to the existing attendance statuses, while the selected date and the current date were visually distinguished. Selecting a date filtered the history list to that date, and dates without records displayed a clear empty state. The calendar used real database records, respected the existing project filters and row-level security rules, and preserved the rule that records older than yesterday remained read-only. No attendance or payroll computation was changed by this enhancement.

**Company tagline.** The official company tagline was integrated into the interface as a reusable, centralized branding element. The tagline appeared in italic, lowercase text with its final period and without quotation marks, positioned below the company name on the login page and in the dashboard branding area. Its placement preserved the existing visual hierarchy and did not crowd the interface or disrupt responsiveness.

**Supervisor leave filing.** The system allowed Supervisors to file leave requests for themselves only, specifying a start date, end date, and reason, after reviewing the details before submission. The system validated that the end date was not earlier than the start date, prevented duplicate and overlapping requests against pending or approved requests, and recorded the submission timestamp. Founders viewed, filtered, approved, or rejected pending requests, optionally adding remarks, while the system recorded the reviewer and decision timestamp. Supervisors could view the status of their own requests but could not access other Supervisors' requests and could not approve their own requests. Leave was treated as unpaid, and approval did not automatically modify attendance or payroll records; where an approved request overlapped a finalized payroll period, the finalized payroll was preserved and the request was flagged for authorized review. In-app notifications informed Founders of new submissions and Supervisors of decisions, and each submission, approval, and rejection was written to the audit log.

---

## 8. Compliance matrix — "Revisions Made" wording

| Requirement | Revision made |
|---|---|
| Attendance history calendar for Supervisors | Added a read-only, Monday-first month calendar to the Attendance History tab with previous-month navigation, date selection, status color indicators, distinct selected/today styling, and an empty state. The calendar used existing database records, statuses, project filters, and Philippine-timezone dates; records older than yesterday remained read-only and payroll computations were unchanged. |
| Company tagline integration | Added the exact tagline `architecture curated to your style.` as a centralized, reusable italic component, placed on the login page, Founder dashboard, and Settings Firm Profile card. The previous capitalized paraphrase was removed. |
| Supervisor leave filing | Added a Supervisor-only leave filing workflow with start/end dates, reason, pre-submission review, and status history; Founder approve/reject with optional remarks; database-enforced validation, overlap prevention, Founder-only decisions, audit logging, and in-app notifications. Unpaid-leave policy was preserved, no attendance or payroll records were automatically modified, and finalized payroll was protected against overlapping approvals. |

---

## 9. Genuine remaining items requiring intervention or client confirmation

1. **Leave migration applied** — applied live on 2026-12-23 and verified (table, RLS, RPCs, trigger, notification extension, guard smoke test). No further database action is needed.
2. **Deploy the branch** — requires authorization. After deployment and migration, the client should run the retesting guide in Section 5 with real Founder and Supervisor accounts.
3. **Client confirmation of acceptance** — no acceptance can be claimed until the client completes the retesting guide and confirms. In particular, confirm: (a) the tagline placement feels natural on mobile and desktop; (b) the leave workflow matches the intended unpaid-leave process; (c) the Supervisor–worker linkage heuristic used for the finalized-payroll flag (account id or name match) is acceptable, or whether a formal linkage is required.
4. **Pre-existing test failures** — 29 failures in four unrelated test files were present on the base tree before this work. They should be triaged separately; they were not introduced or fixed here.
5. **Screenshots** — to be captured by the client during retesting (Section 6). No screenshot automation or test login was available in this workspace.
