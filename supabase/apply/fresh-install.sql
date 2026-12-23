-- ===========================================================================
-- BALE — full install (empty project)
-- ===========================================================================
--
-- Every schema migration, in order, EXCLUDING the demo seed.
-- Use this on a project with no BALE tables yet. It is NOT idempotent:
-- policies in the base schema use plain CREATE POLICY, so a second run
-- will fail. Check with verify-live.sql before running.
--
-- GENERATED FILE — do not edit. Regenerate with `npm run build:apply-sql`.
-- Generated: 2026-12-23T09:15:22.301Z
--
-- Source files (in execution order) and their SHA-256:
--   20260913000000_bale_schema.sql  df054d9d265045b9…
--   20260913000001_bale_schema_additions.sql  6138de8fd2fb508d…
--   20260929000000_communications.sql  d266ebf5209376c1…
--   20261006000000_security_hardening.sql  5990a60a9251e5ff…
--   20261006000001_ai_draft_support.sql  b8bbb367efea29a3…
--   20261013000000_advance_requests.sql  a539492809adf02d…
--   20261013000001_advance_request_notifications.sql  ecf58c0cbbc69469…
--   20261102000000_atomic_payroll_payments.sql  99be1b5b2db06673…
--   20261102000001_founder_guard.sql  2b72e38d4cf3a170…
--   20261103000000_pending_attendance_queue.sql  941b665a4941df1b…
--   20261103000001_attendance_history.sql  f62ce527f101c972…
--   20261103000002_payroll_input_snapshot.sql  34529c795f7f7a44…
--   20261103000003_sms_history.sql  d1f956b5862f48c1…
--   20261103000004_payroll_attendance_matrix.sql  beaec54abcd864a1…
--   20261104000000_visible_projects.sql  415a7e6e38f962b0…
--   20261104000001_project_column_privacy.sql  a4b99e9d35b55fa9…
--   20261104000002_login_cooldown.sql  d0104d7dc1291e09…
--   20261105000000_session_assurance_prerequisite.sql  e8e39a25a33a5331…
--   20261105000001_mfa_table_storage_policies.sql  910f9670a7c9d5d2…
--   20261105000002_expense_breakdown.sql  c336bdc3b88b3137…
--   20261106000000_expense_drafts.sql  270d79fc0bd4a57b…
--   20261106000001_sms_template.sql  201c6d1c52deebd0…
--   20261106000002_project_photos.sql  0b9ec2f9299ed70f…
--   20261106000003_reminder_settings_foundation.sql  b2c8baaf26031aa9…
--   20261107000000_team_update_repair.sql  fb1ce483c4c682bb…
--   20261107000001_atomic_supervisor_assignments.sql  e1a800530dcabf25…
--   20261107000002_project_worker_lists.sql  170326a4d94934bb…
--   20261107000003_guarded_team_removal.sql  30e94a936fef57fe…
--   20261107000004_reminder_channel_epochs.sql  6bbc37796c19419e…
--   20261107000006_guarded_worker_removal.sql  c73ec5df27edfbcd…
--   20261117000001_expense_soft_delete.sql  d4d5a484841dd36e…
--   20261223000000_repair_advance_deduction_rpc.sql  f8f067e733ad5310…
--   20261223000001_supervisor_leave_requests.sql  51f80c05efa4db14…
--
-- After running: execute supabase/apply/verify-live.sql and confirm every
-- row reports PASS. Procedure: docs/MIGRATION_RUNBOOK.md.
--
-- Wrapped in a single transaction: any failure rolls the whole thing back
-- rather than leaving the project half-migrated.
-- ===========================================================================

begin;

-- @@ source: 20260913000000_bale_schema.sql

-- BALE (Billing & Advance Ledger Engine)
-- Asinta Architects - Database Schema & Security Policies (Supabase PostgreSQL)

-- Enable UUID extension
-- UUID primary keys use gen_random_uuid(), built into PostgreSQL 13+
-- (and always available on Supabase) — no extension required.

-- 1. USERS TABLE
CREATE TABLE IF NOT EXISTS public.users (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    email TEXT UNIQUE NOT NULL,
    role TEXT NOT NULL CHECK (role IN ('founder', 'supervisor')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 2. WORKERS TABLE
CREATE TABLE IF NOT EXISTS public.workers (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    contact_number TEXT NOT NULL,
    position TEXT NOT NULL,
    pay_rate NUMERIC(10, 2) NOT NULL CHECK (pay_rate >= 0),
    pay_rate_type TEXT NOT NULL CHECK (pay_rate_type IN ('daily', 'hourly')),
    active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 3. CLIENTS TABLE
CREATE TABLE IF NOT EXISTS public.clients (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    contact_person TEXT NOT NULL,
    phone TEXT NOT NULL,
    email TEXT NOT NULL,
    address TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 4. PROJECTS TABLE
CREATE TABLE IF NOT EXISTS public.projects (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    client_id UUID NOT NULL REFERENCES public.clients(id) ON DELETE RESTRICT,
    location TEXT NOT NULL,
    budget_estimate NUMERIC(14, 2) NOT NULL CHECK (budget_estimate >= 0),
    status TEXT NOT NULL CHECK (status IN ('planning', 'active', 'on_hold', 'completed', 'cancelled')),
    start_date DATE NOT NULL,
    target_completion_date DATE NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 5. PROJECT_SUPERVISORS RELATIONSHIP TABLE
CREATE TABLE IF NOT EXISTS public.project_supervisors (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    project_id UUID NOT NULL REFERENCES public.projects(id) ON DELETE CASCADE,
    supervisor_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE(project_id, supervisor_id)
);

-- 6. INVOICES TABLE
CREATE TABLE IF NOT EXISTS public.invoices (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    project_id UUID NOT NULL REFERENCES public.projects(id) ON DELETE RESTRICT,
    client_id UUID NOT NULL REFERENCES public.clients(id) ON DELETE RESTRICT,
    invoice_number TEXT UNIQUE NOT NULL,
    amount NUMERIC(14, 2) NOT NULL CHECK (amount >= 0),
    amount_paid NUMERIC(14, 2) NOT NULL DEFAULT 0 CHECK (amount_paid >= 0),
    issue_date DATE NOT NULL,
    due_date DATE NOT NULL,
    status TEXT NOT NULL CHECK (status IN ('draft', 'pending', 'partially_paid', 'paid', 'overdue', 'cancelled')),
    notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 7. EXPENSES TABLE
CREATE TABLE IF NOT EXISTS public.expenses (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    project_id UUID NOT NULL REFERENCES public.projects(id) ON DELETE RESTRICT,
    description TEXT NOT NULL,
    category TEXT NOT NULL CHECK (category IN ('materials', 'labor', 'equipment', 'permits', 'transportation', 'other')),
    amount NUMERIC(12, 2) NOT NULL CHECK (amount > 0),
    expense_date DATE NOT NULL,
    receipt_url TEXT,
    notes TEXT,
    ai_category_suggestion TEXT,
    ai_bale_detection BOOLEAN DEFAULT FALSE,
    ai_approval_suggestion TEXT,
    ai_confirmed BOOLEAN NOT NULL DEFAULT FALSE,
    created_by UUID REFERENCES public.users(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 8. ADVANCES (BALE) TABLE
CREATE TABLE IF NOT EXISTS public.advances (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    worker_id UUID NOT NULL REFERENCES public.workers(id) ON DELETE RESTRICT,
    project_id UUID NOT NULL REFERENCES public.projects(id) ON DELETE RESTRICT,
    amount NUMERIC(10, 2) NOT NULL CHECK (amount > 0),
    amount_deducted NUMERIC(10, 2) NOT NULL DEFAULT 0 CHECK (amount_deducted >= 0),
    reason TEXT NOT NULL,
    date DATE NOT NULL,
    status TEXT NOT NULL CHECK (status IN ('active', 'partially_deducted', 'fully_deducted', 'cancelled')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 9. ATTENDANCE TABLE
CREATE TABLE IF NOT EXISTS public.attendance (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    worker_id UUID NOT NULL REFERENCES public.workers(id) ON DELETE RESTRICT,
    project_id UUID NOT NULL REFERENCES public.projects(id) ON DELETE RESTRICT,
    date DATE NOT NULL,
    status TEXT NOT NULL CHECK (status IN ('present', 'absent', 'half_day', 'leave')),
    hours_worked NUMERIC(4, 2) NOT NULL DEFAULT 8.0 CHECK (hours_worked >= 0 AND hours_worked <= 24),
    notes TEXT,
    recorded_by UUID REFERENCES public.users(id),
    is_founder_override BOOLEAN NOT NULL DEFAULT FALSE,
    submitted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE(worker_id, project_id, date)
);

-- 10. PAYROLL TABLE
CREATE TABLE IF NOT EXISTS public.payroll (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    worker_id UUID NOT NULL REFERENCES public.workers(id) ON DELETE RESTRICT,
    period_start DATE NOT NULL,
    period_end DATE NOT NULL,
    gross_pay NUMERIC(10, 2) NOT NULL CHECK (gross_pay >= 0),
    bale_deduction NUMERIC(10, 2) NOT NULL DEFAULT 0 CHECK (bale_deduction >= 0),
    other_deductions NUMERIC(10, 2) NOT NULL DEFAULT 0 CHECK (other_deductions >= 0),
    net_pay NUMERIC(10, 2) NOT NULL CHECK (net_pay >= 0),
    status TEXT NOT NULL CHECK (status IN ('draft', 'reviewed', 'approved', 'paid')),
    notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 11. TOOLS TABLE
CREATE TABLE IF NOT EXISTS public.tools (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    quantity INTEGER NOT NULL DEFAULT 1 CHECK (quantity >= 0),
    condition TEXT NOT NULL CHECK (condition IN ('excellent', 'good', 'fair', 'needs_repair', 'damaged')),
    project_id UUID REFERENCES public.projects(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 12. SMS LOGS TABLE
CREATE TABLE IF NOT EXISTS public.sms_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    invoice_id UUID REFERENCES public.invoices(id) ON DELETE SET NULL,
    recipient TEXT NOT NULL,
    phone TEXT NOT NULL,
    message TEXT NOT NULL,
    status TEXT NOT NULL CHECK (status IN ('delivered', 'sent', 'pending', 'failed')),
    sent_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- INDEXES
CREATE INDEX IF NOT EXISTS idx_projects_client_id ON public.projects(client_id);
CREATE INDEX IF NOT EXISTS idx_projects_status ON public.projects(status);
CREATE INDEX IF NOT EXISTS idx_invoices_project_id ON public.invoices(project_id);
CREATE INDEX IF NOT EXISTS idx_invoices_status ON public.invoices(status);
CREATE INDEX IF NOT EXISTS idx_invoices_due_date ON public.invoices(due_date);
CREATE INDEX IF NOT EXISTS idx_expenses_project_id ON public.expenses(project_id);
CREATE INDEX IF NOT EXISTS idx_expenses_date ON public.expenses(expense_date);
CREATE INDEX IF NOT EXISTS idx_advances_worker_id ON public.advances(worker_id);
CREATE INDEX IF NOT EXISTS idx_attendance_project_date ON public.attendance(project_id, date);
CREATE INDEX IF NOT EXISTS idx_attendance_worker_date ON public.attendance(worker_id, date);
CREATE INDEX IF NOT EXISTS idx_project_supervisors_sup ON public.project_supervisors(supervisor_id);

-- ENABLE ROW LEVEL SECURITY
ALTER TABLE public.users ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.workers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.clients ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.projects ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.project_supervisors ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.invoices ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.expenses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.advances ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payroll ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tools ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sms_logs ENABLE ROW LEVEL SECURITY;

-- HELPER FUNCTIONS FOR RLS
CREATE OR REPLACE FUNCTION public.current_user_role()
RETURNS TEXT AS $$
  SELECT role FROM public.users WHERE id = auth.uid();
$$ LANGUAGE sql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.is_founder()
RETURNS BOOLEAN AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.users
    WHERE id = auth.uid() AND role = 'founder'
  );
$$ LANGUAGE sql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION public.is_supervisor_assigned(proj_id UUID)
RETURNS BOOLEAN AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.project_supervisors
    WHERE supervisor_id = auth.uid() AND project_id = proj_id
  );
$$ LANGUAGE sql STABLE SECURITY DEFINER;

-- RLS POLICIES

-- 1. Users policies
CREATE POLICY "Founders have full access to users" ON public.users
  FOR ALL TO authenticated USING (public.is_founder());
CREATE POLICY "Supervisors can read their own profile" ON public.users
  FOR SELECT TO authenticated USING (auth.uid() = id);

-- 2. Projects policies
CREATE POLICY "Founders have full access to projects" ON public.projects
  FOR ALL TO authenticated USING (public.is_founder());
CREATE POLICY "Supervisors can view assigned projects only" ON public.projects
  FOR SELECT TO authenticated USING (public.is_supervisor_assigned(id));

-- 3. Project Supervisors policies
CREATE POLICY "Founders manage project supervisor assignments" ON public.project_supervisors
  FOR ALL TO authenticated USING (public.is_founder());
CREATE POLICY "Supervisors can view their own project assignments" ON public.project_supervisors
  FOR SELECT TO authenticated USING (supervisor_id = auth.uid());

-- 4. Invoices policies (Founder ONLY)
CREATE POLICY "Founders full access to invoices" ON public.invoices
  FOR ALL TO authenticated USING (public.is_founder());

-- 5. Clients policies (Founder ONLY)
CREATE POLICY "Founders full access to clients" ON public.clients
  FOR ALL TO authenticated USING (public.is_founder());

-- 6. Expenses policies (Founder ONLY)
CREATE POLICY "Founders full access to expenses" ON public.expenses
  FOR ALL TO authenticated USING (public.is_founder());

-- 7. Advances (Bale) policies (Founder ONLY)
CREATE POLICY "Founders full access to advances" ON public.advances
  FOR ALL TO authenticated USING (public.is_founder());

-- 8. Workers policies
CREATE POLICY "Founders full access to workers" ON public.workers
  FOR ALL TO authenticated USING (public.is_founder());
CREATE POLICY "Supervisors can view active workers" ON public.workers
  FOR SELECT TO authenticated USING (auth.uid() IS NOT NULL AND active = TRUE);

-- 9. Attendance policies
CREATE POLICY "Founders full access to attendance" ON public.attendance
  FOR ALL TO authenticated USING (public.is_founder());
CREATE POLICY "Supervisors can read attendance for assigned projects" ON public.attendance
  FOR SELECT TO authenticated USING (public.is_supervisor_assigned(project_id));
CREATE POLICY "Supervisors can insert attendance for assigned projects" ON public.attendance
  FOR INSERT TO authenticated WITH CHECK (public.is_supervisor_assigned(project_id));
CREATE POLICY "Supervisors can update attendance for assigned projects" ON public.attendance
  FOR UPDATE TO authenticated USING (public.is_supervisor_assigned(project_id));

-- 10. Payroll policies (Founder ONLY)
CREATE POLICY "Founders full access to payroll" ON public.payroll
  FOR ALL TO authenticated USING (public.is_founder());

-- 11. Tools policies
CREATE POLICY "Founders full access to tools" ON public.tools
  FOR ALL TO authenticated USING (public.is_founder());
CREATE POLICY "Supervisors can view tools on assigned projects" ON public.tools
  FOR SELECT TO authenticated USING (project_id IS NOT NULL AND public.is_supervisor_assigned(project_id));

-- 12. SMS logs policies (Founder ONLY)
CREATE POLICY "Founders full access to sms_logs" ON public.sms_logs
  FOR ALL TO authenticated USING (public.is_founder());


-- @@ source: 20260913000001_bale_schema_additions.sql

-- BALE (Billing & Advance Ledger Engine)
-- Schema additions: payroll attendance columns + Supabase Storage bucket for
-- expense receipts.

-- 1. Payroll: persist the attendance summary each run is computed from so
--    payslips can display days / hours worked.
alter table public.payroll
  add column if not exists days_worked NUMERIC(5, 2),
  add column if not exists hours_worked NUMERIC(6, 2);

-- 2. Receipts storage bucket -------------------------------------------------
-- Expense receipt photos are uploaded directly from the client to this
-- bucket; the resulting public URL is stored on expenses.receipt_url.
-- Uploads are restricted to authenticated Founders by the storage policies
-- below (leveraging the same public.is_founder() helper used for table RLS).
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'receipts',
  'receipts',
  true,
  5242880, -- 5 MB
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do nothing;

-- Founders may upload receipt photos.
drop policy if exists "Founders can upload expense receipts" on storage.objects;
create policy "Founders can upload expense receipts"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'receipts'
    and public.is_founder()
  );

-- Founders may read receipt objects through the storage API.
drop policy if exists "Founders can read expense receipts" on storage.objects;
create policy "Founders can read expense receipts"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'receipts'
    and public.is_founder()
  );

-- Founders may replace or remove receipt photos.
drop policy if exists "Founders can update expense receipts" on storage.objects;
create policy "Founders can update expense receipts"
  on storage.objects for update to authenticated
  using (
    bucket_id = 'receipts'
    and public.is_founder()
  );

drop policy if exists "Founders can delete expense receipts" on storage.objects;
create policy "Founders can delete expense receipts"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'receipts'
    and public.is_founder()
  );


-- @@ source: 20260929000000_communications.sql

-- BALE (Billing & Advance Ledger Engine)
-- Communications feature set: email templates, email logs, reminder
-- dispatches, invoice-level reminder settings, and honest SMS log fields.
--
-- This migration is ADDITIVE ONLY. It never modifies or weakens the policies
-- created by earlier migrations.

-- ---------------------------------------------------------------------------
-- 1. EMAIL TEMPLATES
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.email_templates (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    template_type TEXT UNIQUE NOT NULL CHECK (template_type IN (
      'initial_request',
      'upcoming_reminder',
      'due_today',
      'overdue',
      'payment_acknowledgment',
      'final_demand'
    )),
    subject_template TEXT NOT NULL,
    body_template TEXT NOT NULL,
    version INTEGER NOT NULL DEFAULT 1 CHECK (version >= 1),
    active BOOLEAN NOT NULL DEFAULT TRUE,
    updated_by UUID REFERENCES public.users(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_email_templates_type ON public.email_templates(template_type);
CREATE INDEX IF NOT EXISTS idx_email_templates_active ON public.email_templates(active);

-- ---------------------------------------------------------------------------
-- 2. EMAIL LOGS — immutable snapshots of every send attempt
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.email_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    invoice_id UUID NOT NULL REFERENCES public.invoices(id) ON DELETE RESTRICT,
    recipient TEXT NOT NULL,
    subject TEXT NOT NULL,
    body_text TEXT NOT NULL,
    body_html TEXT NOT NULL,
    template_type TEXT NOT NULL CHECK (template_type IN (
      'initial_request',
      'upcoming_reminder',
      'due_today',
      'overdue',
      'payment_acknowledgment',
      'final_demand'
    )),
    template_version INTEGER NOT NULL DEFAULT 1,
    -- 'accepted' means the SMTP server accepted the message. 'delivered' is
    -- reserved for explicit provider delivery confirmations only.
    status TEXT NOT NULL CHECK (status IN ('pending', 'accepted', 'failed', 'delivered', 'bounced')),
    provider_message_id TEXT,
    error_message TEXT,
    sent_by UUID REFERENCES public.users(id),
    sent_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    idempotency_key TEXT UNIQUE NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_email_logs_invoice_id ON public.email_logs(invoice_id);
CREATE INDEX IF NOT EXISTS idx_email_logs_status ON public.email_logs(status);
CREATE INDEX IF NOT EXISTS idx_email_logs_template_type ON public.email_logs(template_type);
CREATE INDEX IF NOT EXISTS idx_email_logs_sent_at ON public.email_logs(sent_at);
CREATE INDEX IF NOT EXISTS idx_email_logs_created_at ON public.email_logs(created_at);
CREATE UNIQUE INDEX IF NOT EXISTS idx_email_logs_idempotency_key ON public.email_logs(idempotency_key);

-- ---------------------------------------------------------------------------
-- 3. REMINDER DISPATCHES — idempotency ledger for scheduled reminders
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.reminder_dispatches (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    invoice_id UUID NOT NULL REFERENCES public.invoices(id) ON DELETE RESTRICT,
    channel TEXT NOT NULL CHECK (channel IN ('sms', 'email')),
    reminder_type TEXT NOT NULL CHECK (reminder_type IN ('upcoming', 'due_today', 'overdue', 'follow_up')),
    scheduled_date DATE NOT NULL,
    idempotency_key TEXT UNIQUE NOT NULL,
    status TEXT NOT NULL CHECK (status IN ('pending', 'sent', 'failed', 'skipped')),
    provider_message_id TEXT,
    error_message TEXT,
    sent_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_reminder_dispatches_invoice_id ON public.reminder_dispatches(invoice_id);
CREATE INDEX IF NOT EXISTS idx_reminder_dispatches_status ON public.reminder_dispatches(status);
CREATE INDEX IF NOT EXISTS idx_reminder_dispatches_scheduled ON public.reminder_dispatches(scheduled_date);
CREATE INDEX IF NOT EXISTS idx_reminder_dispatches_created ON public.reminder_dispatches(created_at);
CREATE UNIQUE INDEX IF NOT EXISTS idx_reminder_dispatches_idem ON public.reminder_dispatches(idempotency_key);

-- ---------------------------------------------------------------------------
-- 4. INVOICE-LEVEL REMINDER SETTINGS (defaults are OFF)
-- ---------------------------------------------------------------------------
ALTER TABLE public.invoices
  ADD COLUMN IF NOT EXISTS automatic_reminders_enabled BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS reminders_paused_until TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_invoices_auto_reminders ON public.invoices(automatic_reminders_enabled);

-- ---------------------------------------------------------------------------
-- 5. HONEST SMS LOG FIELDS (additive — historical rows keep working)
-- ---------------------------------------------------------------------------
ALTER TABLE public.sms_logs
  ADD COLUMN IF NOT EXISTS provider_message_id TEXT,
  ADD COLUMN IF NOT EXISTS error_message TEXT,
  ADD COLUMN IF NOT EXISTS simulated BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS provider_status TEXT,
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_sms_logs_invoice_id ON public.sms_logs(invoice_id);
CREATE INDEX IF NOT EXISTS idx_sms_logs_status ON public.sms_logs(status);
CREATE INDEX IF NOT EXISTS idx_sms_logs_sent_at ON public.sms_logs(sent_at);

-- ---------------------------------------------------------------------------
-- 6. ROW LEVEL SECURITY — Founder-only billing communications.
--    Supervisors have NO access. The service-role key (used only by the
--    server-side cron route) bypasses RLS by design and never reaches the
--    browser.
-- ---------------------------------------------------------------------------
ALTER TABLE public.email_templates ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.email_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reminder_dispatches ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Founders full access to email_templates" ON public.email_templates;
CREATE POLICY "Founders full access to email_templates" ON public.email_templates
  FOR ALL TO authenticated USING (public.is_founder());

DROP POLICY IF EXISTS "Founders full access to email_logs" ON public.email_logs;
CREATE POLICY "Founders full access to email_logs" ON public.email_logs
  FOR ALL TO authenticated USING (public.is_founder());

DROP POLICY IF EXISTS "Founders full access to reminder_dispatches" ON public.reminder_dispatches;
CREATE POLICY "Founders full access to reminder_dispatches" ON public.reminder_dispatches
  FOR ALL TO authenticated USING (public.is_founder());

-- ---------------------------------------------------------------------------
-- 7. SEED THE DEFAULT "INITIAL REQUEST FOR PAYMENT" TEMPLATE (idempotent)
-- ---------------------------------------------------------------------------
INSERT INTO public.email_templates (template_type, subject_template, body_template, version, active)
VALUES (
  'initial_request',
  'Request for Payment – {{project_name}} – {{invoice_number}}',
  E'Dear {{client_contact_name}},\n\nGood day.\n\nPlease find below the Request for Payment from Asinta Architects for the project {{project_name}}.\n\nInvoice Number: {{invoice_number}}\nInvoice Date: {{issue_date}}\nTotal Invoice Amount: {{invoice_amount}}\nPayments Received: {{amount_paid}}\nOutstanding Balance: {{outstanding_balance}}\nPayment Due Date: {{due_date}}\n\n{{invoice_notes}}\n\nWe kindly request that payment be settled on or before the stated due date. If payment has already been made, please disregard this request and send us the payment confirmation for proper recording.\n\nFor questions or clarifications regarding this billing, you may reply to this email or contact Asinta Architects directly.\n\nThank you for your continued trust and support.\n\nGod bless.\n\nSincerely,\n\nAsinta Architects\n{{firm_email}}\n{{firm_contact_number}}\n\nThis email was generated through the BALE management system.',
  1,
  TRUE
)
ON CONFLICT (template_type) DO NOTHING;


-- @@ source: 20261006000000_security_hardening.sql

-- BALE — Security hardening (2026-10-06)
--
-- Two confirmed findings, both reachable in production until this migration:
--
--   1. The `receipts` Storage bucket was created with `public = true`. Storage
--      policies restricted UPLOAD and LIST to Founders, but a public bucket
--      bypasses auth on READ — anyone holding the URL could fetch a receipt
--      photo. Receipts routinely show supplier names, amounts, TINs, and
--      sometimes signatures or card fragments.
--      Fix: private bucket + short-lived signed URLs. expenses.receipt_url now
--      stores the STORAGE PATH, not a URL (see lib/supabase/receipts.ts).
--
--   2. Financial mutations left no trail. There is now an append-only
--      `audit_log` with Founder-only read access and NO update/delete policy,
--      so a row cannot be edited or erased through any RLS-respecting client.
--
-- Applying this migration is idempotent and safe to re-run.

-- ---------------------------------------------------------------------------
-- 1. Receipts bucket: public → private
-- ---------------------------------------------------------------------------

update storage.buckets
set public = false
where id = 'receipts' and public is distinct from false;

-- Policies are unchanged: Founders already hold select/insert/update/delete on
-- this bucket via public.is_founder(). `createSignedUrl()` requires the SELECT
-- policy, which is why signed URLs keep working after the bucket is private.

-- ---------------------------------------------------------------------------
-- 2. Backfill: public/signed receipt URLs → storage paths
--
-- Rows written before this migration hold one of:
--   https://<ref>.supabase.co/storage/v1/object/public/receipts/<path>
--   https://<ref>.supabase.co/storage/v1/object/sign/receipts/<path>?token=…
-- The app now resolves a signed URL from the path at render time, so any
-- absolute URL left in place would be both broken and permanently public.
--
-- Note: the query string is stripped BEFORE the prefix, because a signed URL's
-- token would otherwise travel with the path.
-- ---------------------------------------------------------------------------

update public.expenses
set receipt_url = split_part(receipt_url, '?', 1)
where receipt_url ~ '^https?://' and receipt_url like '%?%';

update public.expenses
set receipt_url = regexp_replace(
      receipt_url,
      '^.*/storage/v1/object/(public|sign|authenticated)/receipts/',
      ''
    )
where receipt_url ~ '/storage/v1/object/(public|sign|authenticated)/receipts/';

-- Anything that is still an absolute URL is not a storage path and cannot be
-- signed. Leaving it would make the UI claim a receipt is available when it is
-- not, so it is cleared and the Founder re-attaches the photo.
update public.expenses
set receipt_url = null
where receipt_url ~ '^https?://';

-- ---------------------------------------------------------------------------
-- 3. audit_log — append-only trail for financial mutations
-- ---------------------------------------------------------------------------

create table if not exists public.audit_log (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    -- Nullable: a system/migration action has no human actor.
    actor_id UUID REFERENCES public.users(id) ON DELETE SET NULL,
    actor_email TEXT,
    -- insert | update | delete
    action TEXT NOT NULL CHECK (action IN ('insert', 'update', 'delete')),
    table_name TEXT NOT NULL,
    record_id UUID,
    -- Full row snapshots. BEFORE is null on insert, AFTER is null on delete.
    before_row JSONB,
    after_row JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

create index if not exists idx_audit_log_record
  on public.audit_log (table_name, record_id, created_at DESC);
create index if not exists idx_audit_log_created_at
  on public.audit_log (created_at DESC);
create index if not exists idx_audit_log_actor
  on public.audit_log (actor_id, created_at DESC);

alter table public.audit_log enable row level security;

-- Founders read the trail…
drop policy if exists "Founders can read the audit log" on public.audit_log;
create policy "Founders can read the audit log"
  on public.audit_log for select
  to authenticated
  using (public.is_founder());

-- …and record their own actions. `actor_id = auth.uid()` prevents a Founder
-- from writing an entry that blames someone else.
drop policy if exists "Founders can append to the audit log" on public.audit_log;
create policy "Founders can append to the audit log"
  on public.audit_log for insert
  to authenticated
  with check (public.is_founder() and actor_id = auth.uid());

-- Deliberately NO update and NO delete policy: with RLS enabled, any
-- UPDATE/DELETE matching zero policies is denied. The trail cannot be rewritten
-- by whoever happens to hold a Founder session.

-- ---------------------------------------------------------------------------
-- 3. Scope every existing policy to `authenticated`
--
-- The original policies omitted the TO clause, which defaults the policy to
-- PUBLIC — the anon role included. Their USING expressions already require a
-- real user (`public.is_founder()` / `auth.uid()`), so anon could not pass
-- them; this change removes the possibility that a future policy is written in
-- the same shape with a condition anon CAN satisfy. Semantics for signed-in
-- users are unchanged, which is why this is a mechanical drop-and-recreate.
-- ---------------------------------------------------------------------------

drop policy if exists "Founders have full access to users" on public.users;
create policy "Founders have full access to users"
  on public.users FOR ALL to authenticated
  using (public.is_founder());

drop policy if exists "Supervisors can read their own profile" on public.users;
create policy "Supervisors can read their own profile"
  on public.users FOR SELECT to authenticated
  using (auth.uid() = id);

drop policy if exists "Founders have full access to projects" on public.projects;
create policy "Founders have full access to projects"
  on public.projects FOR ALL to authenticated
  using (public.is_founder());

drop policy if exists "Supervisors can view assigned projects only" on public.projects;
create policy "Supervisors can view assigned projects only"
  on public.projects FOR SELECT to authenticated
  using (public.is_supervisor_assigned(id));

drop policy if exists "Founders manage project supervisor assignments" on public.project_supervisors;
create policy "Founders manage project supervisor assignments"
  on public.project_supervisors FOR ALL to authenticated
  using (public.is_founder());

drop policy if exists "Supervisors can view their own project assignments" on public.project_supervisors;
create policy "Supervisors can view their own project assignments"
  on public.project_supervisors FOR SELECT to authenticated
  using (supervisor_id = auth.uid());

drop policy if exists "Founders full access to invoices" on public.invoices;
create policy "Founders full access to invoices"
  on public.invoices FOR ALL to authenticated
  using (public.is_founder());

drop policy if exists "Founders full access to clients" on public.clients;
create policy "Founders full access to clients"
  on public.clients FOR ALL to authenticated
  using (public.is_founder());

drop policy if exists "Founders full access to expenses" on public.expenses;
create policy "Founders full access to expenses"
  on public.expenses FOR ALL to authenticated
  using (public.is_founder());

drop policy if exists "Founders full access to advances" on public.advances;
create policy "Founders full access to advances"
  on public.advances FOR ALL to authenticated
  using (public.is_founder());

drop policy if exists "Founders full access to workers" on public.workers;
create policy "Founders full access to workers"
  on public.workers FOR ALL to authenticated
  using (public.is_founder());

drop policy if exists "Supervisors can view active workers" on public.workers;
create policy "Supervisors can view active workers"
  on public.workers FOR SELECT to authenticated
  using (auth.uid() IS NOT NULL AND active = TRUE);

drop policy if exists "Founders full access to attendance" on public.attendance;
create policy "Founders full access to attendance"
  on public.attendance FOR ALL to authenticated
  using (public.is_founder());

drop policy if exists "Supervisors can read attendance for assigned projects" on public.attendance;
create policy "Supervisors can read attendance for assigned projects"
  on public.attendance FOR SELECT to authenticated
  using (public.is_supervisor_assigned(project_id));

drop policy if exists "Supervisors can insert attendance for assigned projects" on public.attendance;
create policy "Supervisors can insert attendance for assigned projects"
  on public.attendance FOR INSERT to authenticated
  with check (public.is_supervisor_assigned(project_id));

drop policy if exists "Supervisors can update attendance for assigned projects" on public.attendance;
create policy "Supervisors can update attendance for assigned projects"
  on public.attendance FOR UPDATE to authenticated
  using (public.is_supervisor_assigned(project_id));

drop policy if exists "Founders full access to payroll" on public.payroll;
create policy "Founders full access to payroll"
  on public.payroll FOR ALL to authenticated
  using (public.is_founder());

drop policy if exists "Founders full access to tools" on public.tools;
create policy "Founders full access to tools"
  on public.tools FOR ALL to authenticated
  using (public.is_founder());

drop policy if exists "Supervisors can view tools on assigned projects" on public.tools;
create policy "Supervisors can view tools on assigned projects"
  on public.tools FOR SELECT to authenticated
  using (project_id IS NOT NULL AND public.is_supervisor_assigned(project_id));

drop policy if exists "Founders full access to sms_logs" on public.sms_logs;
create policy "Founders full access to sms_logs"
  on public.sms_logs FOR ALL to authenticated
  using (public.is_founder());

drop policy if exists "Founders full access to email_templates" on public.email_templates;
create policy "Founders full access to email_templates"
  on public.email_templates FOR ALL to authenticated
  using (public.is_founder());

drop policy if exists "Founders full access to email_logs" on public.email_logs;
create policy "Founders full access to email_logs"
  on public.email_logs FOR ALL to authenticated
  using (public.is_founder());

drop policy if exists "Founders full access to reminder_dispatches" on public.reminder_dispatches;
create policy "Founders full access to reminder_dispatches"
  on public.reminder_dispatches FOR ALL to authenticated
  using (public.is_founder());

-- Storage policies already specify `to authenticated`; nothing to change there.

-- ---------------------------------------------------------------------------
-- 4. Function hardening
--
-- The RLS helpers are SECURITY DEFINER (they must be, to read public.users
-- inside a policy). Pinning search_path stops a caller from shadowing an
-- unqualified name with an object in a schema they control.
-- ---------------------------------------------------------------------------

create or replace function public.current_user_role()
returns text as $$
  select role from public.users where id = auth.uid();
$$ language sql stable security definer set search_path = public, pg_temp;

create or replace function public.is_founder()
returns boolean as $$
  select exists (
    select 1 from public.users where id = auth.uid() and role = 'founder'
  );
$$ language sql stable security definer set search_path = public, pg_temp;

create or replace function public.is_supervisor_assigned(proj_id uuid)
returns boolean as $$
  select exists (
    select 1 from public.project_supervisors
    where supervisor_id = auth.uid() and project_id = proj_id
  );
$$ language sql stable security definer set search_path = public, pg_temp;


-- @@ source: 20261006000001_ai_draft_support.sql

-- BALE — AI draft support (2026-10-06)
--
-- Track A (vendor memory) and the schema decision that was left open in
-- ROADMAP.md: the decorative `ai_approval_suggestion` column.
--
-- Vendor memory is deliberately COUNT-BASED and inspectable:
--   * keyed by a normalised vendor token (see lib/ai/vendorMemory.ts)
--   * stores how many times a Founder ACCEPTED the suggested category and how
--     many times they OVERRODE it
--   * the suggestion reads "accepted 14 of 15 times" — a measured rate, not an
--     asserted confidence percentage
-- There are no embeddings and no vector similarity anywhere, by design: the
-- moment it becomes a black box the property the design depends on (a Founder
-- can explain and reverse any suggestion) is lost.

-- ---------------------------------------------------------------------------
-- 1. expenses.vendor
--
-- Vendor memory needs the supplier ON the expense row: without it there is
-- nothing to key "this supplier is always materials" on, and duplicate detection
-- ("same supplier + same amount within N days") has no supplier to compare.
-- The AI draft prefills it; the Founder can edit or clear it, and it is never
-- used as a financial value.
-- ---------------------------------------------------------------------------

alter table public.expenses add column if not exists vendor TEXT;

create index if not exists idx_expenses_vendor
  on public.expenses (lower(vendor));
create index if not exists idx_expenses_amount_date
  on public.expenses (amount, expense_date);

-- ---------------------------------------------------------------------------
-- 2. vendor_memory
-- ---------------------------------------------------------------------------

create table if not exists public.vendor_memory (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    -- Normalised lookup key, e.g. "jmc hardware".
    vendor_token TEXT NOT NULL UNIQUE,
    -- What the Founder actually typed, for display in the UI.
    vendor_label TEXT NOT NULL,
    -- Most recently confirmed category (last write wins — simple and reversible).
    category TEXT NOT NULL CHECK (category IN ('materials', 'labor', 'equipment', 'permits', 'transportation', 'other')),
    -- Times the Founder kept the suggested category…
    accepted_count INTEGER NOT NULL DEFAULT 0 CHECK (accepted_count >= 0),
    -- …and times they changed it. Both counters are shown, so the rate is honest.
    override_count INTEGER NOT NULL DEFAULT 0 CHECK (override_count >= 0),
    last_seen_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

create index if not exists idx_vendor_memory_last_seen
  on public.vendor_memory (last_seen_at DESC);

alter table public.vendor_memory enable row level security;

drop policy if exists "Founders full access to vendor_memory" on public.vendor_memory;
create policy "Founders full access to vendor_memory"
  on public.vendor_memory for all
  to authenticated
  using (public.is_founder())
  with check (public.is_founder());

-- ---------------------------------------------------------------------------
-- 3. Atomic outcome recorder
--
-- One round trip, no read-modify-write race between two Founder sessions.
-- The counters are the ONLY thing this function changes, so a bad prediction
-- can be corrected by hand from the Supabase table editor and the memory
-- remains fully reversible.
-- ---------------------------------------------------------------------------

create or replace function public.record_vendor_outcome(
    p_vendor_token TEXT,
    p_vendor_label TEXT,
    p_suggested_category TEXT,
    p_final_category TEXT
) RETURNS public.vendor_memory
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
DECLARE
    v_token TEXT := lower(trim(coalesce(p_vendor_token, '')));
    v_label TEXT := trim(coalesce(p_vendor_label, ''));
    v_accepted INTEGER := 0;
    v_override INTEGER := 0;
    v_row public.vendor_memory;
BEGIN
    -- RLS would already block this, but an explicit check gives a readable
    -- error instead of "new row violates row-level security policy".
    IF NOT public.is_founder() THEN
        RAISE EXCEPTION 'Only Founder accounts may record vendor outcomes';
    END IF;

    IF v_token = '' THEN
        RAISE EXCEPTION 'A normalised vendor token is required';
    END IF;

    IF p_final_category IS NULL OR p_final_category NOT IN
        ('materials', 'labor', 'equipment', 'permits', 'transportation', 'other') THEN
        RAISE EXCEPTION 'Unsupported final category: %', p_final_category;
    END IF;

    -- Accepted = the suggestion (if any) matched what the Founder kept.
    IF p_suggested_category IS NOT NULL AND p_suggested_category = p_final_category THEN
        v_accepted := 1;
    ELSE
        v_override := 1;
    END IF;

    INSERT INTO public.vendor_memory AS vm (
        vendor_token, vendor_label, category, accepted_count, override_count, last_seen_at
    )
    VALUES (
        v_token,
        coalesce(nullif(v_label, ''), v_token),
        p_final_category,
        v_accepted,
        v_override,
        NOW()
    )
    ON CONFLICT (vendor_token) DO UPDATE
    SET
        vendor_label   = coalesce(nullif(excluded.vendor_label, ''), vm.vendor_label),
        category       = excluded.category,
        accepted_count = vm.accepted_count + excluded.accepted_count,
        override_count = vm.override_count + excluded.override_count,
        last_seen_at   = NOW()
    RETURNING * INTO v_row;

    RETURN v_row;
END;
$$;

revoke all on function public.record_vendor_outcome(TEXT, TEXT, TEXT, TEXT) from public;
grant execute on function public.record_vendor_outcome(TEXT, TEXT, TEXT, TEXT) to authenticated;

-- ---------------------------------------------------------------------------
-- 4. Retire the decorative `expenses.ai_approval_suggestion` column
--
-- The column held a routing string that nothing enforced and nothing read
-- (every writer of an expense is already a Founder, so there was no approver to
-- route to). It is no longer written by the app.
--
-- The historical values are not simply discarded: each non-null value is
-- archived into audit_log first, attributed to a system actor, so the trail
-- records that the column existed and what it contained. Then it is dropped.
-- ---------------------------------------------------------------------------

do $$
begin
    if exists (
        select 1 from information_schema.columns
        where table_schema = 'public'
          and table_name = 'expenses'
          and column_name = 'ai_approval_suggestion'
    ) then
        insert into public.audit_log (actor_id, actor_email, action, table_name, record_id, before_row, after_row)
        select
            null,
            'migration:20261006000001',
            'update',
            'expenses',
            e.id,
            jsonb_build_object('ai_approval_suggestion', e.ai_approval_suggestion),
            jsonb_build_object('ai_approval_suggestion', null, 'dropped_by', '20261006000001_ai_draft_support.sql')
        from public.expenses e
        where e.ai_approval_suggestion is not null;

        alter table public.expenses drop column ai_approval_suggestion;
    end if;
end $$;

-- `ai_confirmed` is intentionally KEPT. It now means "the Founder applied the
-- suggestion that was on screen", which is real information; it used to be
-- hardcoded true on every row and stored nothing.


-- @@ source: 20261013000000_advance_requests.sql

-- Supervisor-submitted worker advance requests with Founder review.
-- Requests are kept separate from `advances`: an approved request is not an
-- issued balance until a Founder confirms that the money was disbursed.

CREATE TABLE IF NOT EXISTS public.advance_requests (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    worker_id UUID NOT NULL REFERENCES public.workers(id) ON DELETE RESTRICT,
    project_id UUID NOT NULL REFERENCES public.projects(id) ON DELETE RESTRICT,
    requested_amount NUMERIC(10, 2) NOT NULL CHECK (requested_amount > 0),
    submitted_by UUID NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
    status TEXT NOT NULL DEFAULT 'pending_approval'
      CHECK (status IN ('pending_approval', 'approved_pending_payment', 'rejected', 'issued')),
    approved_by UUID REFERENCES public.users(id) ON DELETE SET NULL,
    approved_at TIMESTAMPTZ,
    rejected_by UUID REFERENCES public.users(id) ON DELETE SET NULL,
    rejected_at TIMESTAMPTZ,
    issued_by UUID REFERENCES public.users(id) ON DELETE SET NULL,
    issued_at TIMESTAMPTZ,
    issued_advance_id UUID UNIQUE REFERENCES public.advances(id) ON DELETE RESTRICT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT advance_request_approval_fields CHECK (
      (status <> 'approved_pending_payment' OR (approved_by IS NOT NULL AND approved_at IS NOT NULL))
    ),
    CONSTRAINT advance_request_rejection_fields CHECK (
      (status <> 'rejected' OR (rejected_by IS NOT NULL AND rejected_at IS NOT NULL))
    ),
    CONSTRAINT advance_request_issue_fields CHECK (
      (status <> 'issued' OR (issued_by IS NOT NULL AND issued_at IS NOT NULL AND issued_advance_id IS NOT NULL))
    )
);

CREATE INDEX IF NOT EXISTS idx_advance_requests_status_created
  ON public.advance_requests(status, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_advance_requests_project_created
  ON public.advance_requests(project_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_advance_requests_submitter
  ON public.advance_requests(submitted_by, created_at DESC);

ALTER TABLE public.advance_requests ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT ON public.advance_requests TO authenticated;
REVOKE UPDATE, DELETE ON public.advance_requests FROM authenticated;

DROP POLICY IF EXISTS "Founders can read advance requests" ON public.advance_requests;
CREATE POLICY "Founders can read advance requests"
  ON public.advance_requests FOR SELECT TO authenticated
  USING (public.is_founder());

DROP POLICY IF EXISTS "Supervisors can read their submitted advance requests" ON public.advance_requests;
CREATE POLICY "Supervisors can read their submitted advance requests"
  ON public.advance_requests FOR SELECT TO authenticated
  USING (submitted_by = auth.uid());

DROP POLICY IF EXISTS "Supervisors can submit requests for assigned projects" ON public.advance_requests;
CREATE POLICY "Supervisors can submit requests for assigned projects"
  ON public.advance_requests FOR INSERT TO authenticated
  WITH CHECK (
    public.current_user_role() = 'supervisor'
    AND submitted_by = auth.uid()
    AND status = 'pending_approval'
    AND approved_by IS NULL
    AND approved_at IS NULL
    AND rejected_by IS NULL
    AND rejected_at IS NULL
    AND issued_by IS NULL
    AND issued_at IS NULL
    AND issued_advance_id IS NULL
    AND public.is_supervisor_assigned(project_id)
    AND EXISTS (
      SELECT 1 FROM public.workers
      WHERE workers.id = advance_requests.worker_id
        AND workers.active = TRUE
    )
  );

-- Requests are financial records. Capture their initial submission and every
-- later status change in the existing append-only audit log. SECURITY DEFINER
-- is limited to this trigger so Supervisors do not need direct audit_log access.
CREATE OR REPLACE FUNCTION public.audit_advance_request_change()
RETURNS TRIGGER AS $$
DECLARE
  v_actor UUID;
  v_actor_email TEXT;
  v_action TEXT;
  v_before JSONB;
  v_after JSONB;
  v_record_id UUID;
BEGIN
  v_actor := COALESCE(auth.uid(), NEW.submitted_by, OLD.submitted_by);
  SELECT email INTO v_actor_email FROM public.users WHERE id = v_actor;

  IF TG_OP = 'INSERT' THEN
    v_action := 'insert';
    v_before := NULL;
    v_after := to_jsonb(NEW);
    v_record_id := NEW.id;
  ELSE
    v_action := 'update';
    v_before := to_jsonb(OLD);
    v_after := to_jsonb(NEW);
    v_record_id := NEW.id;
  END IF;

  INSERT INTO public.audit_log (
    actor_id, actor_email, action, table_name, record_id, before_row, after_row
  ) VALUES (
    v_actor, v_actor_email, v_action, 'advance_requests', v_record_id, v_before, v_after
  );

  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

DROP TRIGGER IF EXISTS audit_advance_request_change ON public.advance_requests;
CREATE TRIGGER audit_advance_request_change
  AFTER INSERT OR UPDATE ON public.advance_requests
  FOR EACH ROW EXECUTE FUNCTION public.audit_advance_request_change();

-- Only Founders may approve/reject a request. Direct table updates are not
-- granted by RLS, so the status transition and audit record stay together.
CREATE OR REPLACE FUNCTION public.review_advance_request(
  p_request_id UUID,
  p_decision TEXT
)
RETURNS public.advance_requests AS $$
DECLARE
  v_request public.advance_requests%ROWTYPE;
BEGIN
  IF NOT public.is_founder() THEN
    RAISE EXCEPTION 'Founder access is required to review bale requests.' USING ERRCODE = '42501';
  END IF;

  IF p_decision NOT IN ('approve', 'reject') THEN
    RAISE EXCEPTION 'Decision must be approve or reject.' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_request
  FROM public.advance_requests
  WHERE id = p_request_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Bale request not found.' USING ERRCODE = 'P0002';
  END IF;

  IF v_request.status <> 'pending_approval' THEN
    RAISE EXCEPTION 'Only requests awaiting approval can be reviewed.' USING ERRCODE = '22023';
  END IF;

  IF p_decision = 'approve' THEN
    UPDATE public.advance_requests
    SET status = 'approved_pending_payment',
        approved_by = auth.uid(),
        approved_at = NOW(),
        updated_at = NOW()
    WHERE id = p_request_id
    RETURNING * INTO v_request;
  ELSE
    UPDATE public.advance_requests
    SET status = 'rejected',
        rejected_by = auth.uid(),
        rejected_at = NOW(),
        updated_at = NOW()
    WHERE id = p_request_id
    RETURNING * INTO v_request;
  END IF;

  RETURN v_request;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

-- Marking an approved request as issued is atomic: the issued advance ledger
-- row and the request status/link are committed together. The existing ledger
-- has a required reason column, so it receives a neutral system label; the
-- Supervisor is never asked to enter a reason.
CREATE OR REPLACE FUNCTION public.issue_advance_request(p_request_id UUID)
RETURNS UUID AS $$
DECLARE
  v_request public.advance_requests%ROWTYPE;
  v_advance public.advances%ROWTYPE;
  v_actor_email TEXT;
BEGIN
  IF NOT public.is_founder() THEN
    RAISE EXCEPTION 'Founder access is required to issue a bale request.' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_request
  FROM public.advance_requests
  WHERE id = p_request_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Bale request not found.' USING ERRCODE = 'P0002';
  END IF;

  IF v_request.status <> 'approved_pending_payment' THEN
    RAISE EXCEPTION 'Only approved requests awaiting payment can be issued.' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.advances (
    worker_id, project_id, amount, amount_deducted, reason, date, status
  ) VALUES (
    v_request.worker_id,
    v_request.project_id,
    v_request.requested_amount,
    0,
    'Approved Bale request',
    (NOW() AT TIME ZONE 'Asia/Manila')::DATE,
    'active'
  )
  RETURNING * INTO v_advance;

  UPDATE public.advance_requests
  SET status = 'issued',
      issued_by = auth.uid(),
      issued_at = NOW(),
      issued_advance_id = v_advance.id,
      updated_at = NOW()
  WHERE id = p_request_id
  RETURNING * INTO v_request;

  SELECT email INTO v_actor_email FROM public.users WHERE id = auth.uid();
  INSERT INTO public.audit_log (
    actor_id, actor_email, action, table_name, record_id, before_row, after_row
  ) VALUES (
    auth.uid(), v_actor_email, 'insert', 'advances', v_advance.id, NULL, to_jsonb(v_advance)
  );

  RETURN v_advance.id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

REVOKE ALL ON FUNCTION public.review_advance_request(UUID, TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.issue_advance_request(UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.review_advance_request(UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.issue_advance_request(UUID) TO authenticated;


-- @@ source: 20261013000001_advance_request_notifications.sql

-- Durable, per-user Bale request notifications and site-scoped batch approval.
-- Notifications are emitted inside the request transaction so the submitting
-- Supervisor and Founder receive a consistent lifecycle event.

CREATE TABLE IF NOT EXISTS public.user_notifications (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    recipient_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    event_type TEXT NOT NULL CHECK (
      event_type IN (
        'advance_request_submitted',
        'advance_request_approved',
        'advance_request_rejected',
        'advance_request_issued'
      )
    ),
    advance_request_id UUID REFERENCES public.advance_requests(id) ON DELETE SET NULL,
    worker_id UUID REFERENCES public.workers(id) ON DELETE SET NULL,
    project_id UUID REFERENCES public.projects(id) ON DELETE SET NULL,
    requested_amount NUMERIC(10, 2) NOT NULL CHECK (requested_amount > 0),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    read_at TIMESTAMPTZ,
    CONSTRAINT user_notifications_event_once
      UNIQUE (recipient_id, advance_request_id, event_type)
);

CREATE INDEX IF NOT EXISTS idx_user_notifications_unread_recipient_created
  ON public.user_notifications(recipient_id, created_at DESC)
  WHERE read_at IS NULL;

ALTER TABLE public.user_notifications ENABLE ROW LEVEL SECURITY;
REVOKE ALL PRIVILEGES ON TABLE public.user_notifications FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.user_notifications TO authenticated;
GRANT UPDATE (read_at) ON TABLE public.user_notifications TO authenticated;

DROP POLICY IF EXISTS "Recipients can read their own notifications" ON public.user_notifications;
CREATE POLICY "Recipients can read their own notifications"
  ON public.user_notifications FOR SELECT TO authenticated
  USING (recipient_id = auth.uid());

DROP POLICY IF EXISTS "Recipients can mark their own notifications read" ON public.user_notifications;
CREATE POLICY "Recipients can mark their own notifications read"
  ON public.user_notifications FOR UPDATE TO authenticated
  USING (recipient_id = auth.uid())
  WITH CHECK (recipient_id = auth.uid() AND read_at IS NOT NULL);

-- SECURITY DEFINER is limited to this trigger. Authenticated clients cannot
-- forge or target notification rows; only request events create them.
CREATE OR REPLACE FUNCTION public.notify_advance_request_event()
RETURNS TRIGGER AS $$
DECLARE
  v_event_type TEXT;
BEGIN
  IF TG_OP = 'INSERT' THEN
    v_event_type := 'advance_request_submitted';
  ELSIF OLD.status IS DISTINCT FROM NEW.status THEN
    v_event_type := CASE NEW.status
      WHEN 'approved_pending_payment' THEN 'advance_request_approved'
      WHEN 'rejected' THEN 'advance_request_rejected'
      WHEN 'issued' THEN 'advance_request_issued'
      ELSE NULL
    END;

    -- Once a request is reviewed, its old "new request" alert is no longer
    -- actionable for Founders. Keep its history, but clear its unread state.
    UPDATE public.user_notifications
    SET read_at = COALESCE(read_at, NOW())
    WHERE advance_request_id = NEW.id
      AND event_type = 'advance_request_submitted'
      AND read_at IS NULL;
  ELSE
    RETURN NEW;
  END IF;

  IF v_event_type IS NULL THEN
    RETURN NEW;
  END IF;

  IF v_event_type = 'advance_request_submitted' THEN
    INSERT INTO public.user_notifications (
      recipient_id, event_type, advance_request_id, worker_id, project_id, requested_amount
    )
    SELECT
      app_user.id,
      v_event_type,
      NEW.id,
      NEW.worker_id,
      NEW.project_id,
      NEW.requested_amount
    FROM public.users AS app_user
    WHERE app_user.role = 'founder'
    ON CONFLICT (recipient_id, advance_request_id, event_type) DO NOTHING;
  ELSE
    INSERT INTO public.user_notifications (
      recipient_id, event_type, advance_request_id, worker_id, project_id, requested_amount
    ) VALUES (
      NEW.submitted_by,
      v_event_type,
      NEW.id,
      NEW.worker_id,
      NEW.project_id,
      NEW.requested_amount
    )
    ON CONFLICT (recipient_id, advance_request_id, event_type) DO NOTHING;
  END IF;

  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

REVOKE ALL ON FUNCTION public.notify_advance_request_event() FROM PUBLIC;

DROP TRIGGER IF EXISTS notify_advance_request_event ON public.advance_requests;
CREATE TRIGGER notify_advance_request_event
  AFTER INSERT OR UPDATE OF status ON public.advance_requests
  FOR EACH ROW EXECUTE FUNCTION public.notify_advance_request_event();

-- Backfill only requests that still require action. Resolved historical
-- approvals/rejections are deliberately not replayed as new notifications.
INSERT INTO public.user_notifications (
  recipient_id, event_type, advance_request_id, worker_id, project_id, requested_amount
)
SELECT
  app_user.id,
  'advance_request_submitted',
  request.id,
  request.worker_id,
  request.project_id,
  request.requested_amount
FROM public.advance_requests AS request
CROSS JOIN public.users AS app_user
WHERE request.status = 'pending_approval'
  AND app_user.role = 'founder'
ON CONFLICT (recipient_id, advance_request_id, event_type) DO NOTHING;

INSERT INTO public.user_notifications (
  recipient_id, event_type, advance_request_id, worker_id, project_id, requested_amount
)
SELECT
  request.submitted_by,
  'advance_request_approved',
  request.id,
  request.worker_id,
  request.project_id,
  request.requested_amount
FROM public.advance_requests AS request
WHERE request.status = 'approved_pending_payment'
ON CONFLICT (recipient_id, advance_request_id, event_type) DO NOTHING;

-- Founder-only atomic batch approval. All selected requests must exist, still
-- await approval, and belong to exactly one site; any failure rolls back all.
CREATE OR REPLACE FUNCTION public.approve_advance_requests(p_request_ids UUID[])
RETURNS SETOF public.advance_requests AS $$
DECLARE
  v_requested_count INTEGER;
  v_found_count INTEGER;
  v_project_count INTEGER;
BEGIN
  IF NOT public.is_founder() THEN
    RAISE EXCEPTION 'Founder access is required to approve bale requests.' USING ERRCODE = '42501';
  END IF;

  IF p_request_ids IS NULL OR cardinality(p_request_ids) = 0 THEN
    RAISE EXCEPTION 'Select at least one bale request.' USING ERRCODE = '22023';
  END IF;

  v_requested_count := cardinality(p_request_ids);
  IF v_requested_count > 50 THEN
    RAISE EXCEPTION 'Approve no more than 50 requests in one batch.' USING ERRCODE = '22023';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM unnest(p_request_ids) AS selected(request_id)
    WHERE selected.request_id IS NULL
  ) OR v_requested_count <> (
    SELECT COUNT(DISTINCT selected.request_id)
    FROM unnest(p_request_ids) AS selected(request_id)
  ) THEN
    RAISE EXCEPTION 'The selected request list contains a duplicate or invalid ID.' USING ERRCODE = '22023';
  END IF;

  -- Lock in a stable order so overlapping batches do not deadlock.
  PERFORM request.id
  FROM public.advance_requests AS request
  WHERE request.id = ANY(p_request_ids)
  ORDER BY request.id
  FOR UPDATE;

  SELECT COUNT(*), COUNT(DISTINCT request.project_id)
  INTO v_found_count, v_project_count
  FROM public.advance_requests AS request
  WHERE request.id = ANY(p_request_ids);

  IF v_found_count <> v_requested_count THEN
    RAISE EXCEPTION 'One or more selected bale requests could not be found.' USING ERRCODE = 'P0002';
  END IF;

  IF v_project_count <> 1 THEN
    RAISE EXCEPTION 'Approve requests from one site at a time.' USING ERRCODE = '22023';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.advance_requests AS request
    WHERE request.id = ANY(p_request_ids)
      AND request.status <> 'pending_approval'
  ) THEN
    RAISE EXCEPTION 'Every selected request must still be awaiting approval.' USING ERRCODE = '22023';
  END IF;

  RETURN QUERY
  UPDATE public.advance_requests
  SET status = 'approved_pending_payment',
      approved_by = auth.uid(),
      approved_at = NOW(),
      updated_at = NOW()
  WHERE id = ANY(p_request_ids)
  RETURNING *;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

REVOKE ALL ON FUNCTION public.approve_advance_requests(UUID[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.approve_advance_requests(UUID[]) TO authenticated;

-- Publish the per-user event table to Supabase Realtime when the standard
-- publication exists. The app also performs a background sync as a fallback.
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime')
    AND NOT EXISTS (
      SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime' AND puballtables
    )
    AND NOT EXISTS (
      SELECT 1
      FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime'
        AND schemaname = 'public'
        AND tablename = 'user_notifications'
    ) THEN
    EXECUTE 'ALTER PUBLICATION supabase_realtime ADD TABLE public.user_notifications';
  END IF;
END;
$$;


-- @@ source: 20261102000000_atomic_payroll_payments.sql

-- Payroll payment and Bale deductions must commit together. Existing paid
-- vouchers are left untouched; reconcile historical inconsistencies separately.
-- All application mutations of advance balances now use the functions below.

CREATE OR REPLACE FUNCTION public.guard_payroll_finalized_fields()
RETURNS trigger LANGUAGE plpgsql SET search_path = public, pg_temp AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF auth.uid() IS NOT NULL AND NEW.status <> 'draft' THEN
      RAISE EXCEPTION 'New payroll vouchers must start as drafts.' USING ERRCODE = '22023';
    END IF;
    RETURN NEW;
  END IF;

  IF OLD.status IN ('approved', 'paid') AND
     (NEW.worker_id, NEW.period_start, NEW.period_end, NEW.gross_pay,
      NEW.bale_deduction, NEW.other_deductions, NEW.net_pay, NEW.days_worked,
      NEW.hours_worked, NEW.notes)
     IS DISTINCT FROM
     (OLD.worker_id, OLD.period_start, OLD.period_end, OLD.gross_pay,
      OLD.bale_deduction, OLD.other_deductions, OLD.net_pay, OLD.days_worked,
      OLD.hours_worked, OLD.notes) THEN
    RAISE EXCEPTION 'Approved or paid payroll vouchers cannot be recalculated.' USING ERRCODE = '22023';
  END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS guard_payroll_finalized_fields ON public.payroll;
CREATE TRIGGER guard_payroll_finalized_fields BEFORE INSERT OR UPDATE ON public.payroll
FOR EACH ROW EXECUTE FUNCTION public.guard_payroll_finalized_fields();

-- Do not let an old client update balances first and fail to update payroll
-- afterwards, or bypass the transactional status transition. The generator
-- still needs the explicitly listed draft voucher columns.
REVOKE UPDATE ON public.advances FROM PUBLIC, anon, authenticated;
REVOKE UPDATE ON public.payroll FROM PUBLIC, anon, authenticated;
GRANT UPDATE (worker_id, period_start, period_end, gross_pay, bale_deduction,
              other_deductions, net_pay, days_worked, hours_worked, notes)
  ON public.payroll TO authenticated;

CREATE OR REPLACE FUNCTION public.set_payroll_status_atomic(p_payroll_id uuid, p_status text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_worker_id uuid;
  v_before public.payroll%ROWTYPE;
  v_after public.payroll%ROWTYPE;
  v_advance public.advances%ROWTYPE;
  v_updated public.advances%ROWTYPE;
  v_available numeric;
  v_remaining numeric;
  v_deduct numeric;
  v_changed jsonb := '[]'::jsonb;
  v_email text;
BEGIN
  IF public.is_founder() IS NOT TRUE THEN
    RAISE EXCEPTION 'Founder access is required.' USING ERRCODE = '42501';
  END IF;
  IF p_status IS NULL OR p_status NOT IN ('approved', 'paid') THEN
    RAISE EXCEPTION 'Unsupported payroll transition.' USING ERRCODE = '22023';
  END IF;

  SELECT worker_id INTO v_worker_id FROM public.payroll WHERE id = p_payroll_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Payroll voucher not found.' USING ERRCODE = 'P0002'; END IF;

  -- Serialize payments and manual deductions for the same worker, then lock
  -- the voucher and every eligible advance in a deterministic order.
  PERFORM 1 FROM public.workers WHERE id = v_worker_id FOR UPDATE;
  SELECT * INTO v_before FROM public.payroll WHERE id = p_payroll_id FOR UPDATE;
  IF NOT FOUND OR v_before.worker_id <> v_worker_id THEN
    RAISE EXCEPTION 'Payroll voucher changed. Refresh and retry.' USING ERRCODE = '40001';
  END IF;

  IF v_before.status = p_status THEN
    RETURN jsonb_build_object('outcome', 'already_' || p_status, 'payroll', to_jsonb(v_before), 'advances', v_changed);
  END IF;
  IF p_status = 'approved' AND v_before.status NOT IN ('draft', 'reviewed') THEN
    RAISE EXCEPTION 'Only draft or reviewed vouchers can be approved.' USING ERRCODE = '22023';
  END IF;
  IF p_status = 'paid' AND v_before.status <> 'approved' THEN
    RAISE EXCEPTION 'Only approved vouchers can be marked paid.' USING ERRCODE = '22023';
  END IF;

  SELECT email INTO v_email FROM public.users WHERE id = auth.uid();
  IF p_status = 'paid' AND v_before.bale_deduction > 0 THEN
    PERFORM 1 FROM public.advances
      WHERE worker_id = v_worker_id AND status IN ('active', 'partially_deducted')
      ORDER BY id FOR UPDATE;
    SELECT COALESCE(SUM(GREATEST(amount - amount_deducted, 0)), 0)
      INTO v_available FROM public.advances
      WHERE worker_id = v_worker_id AND status IN ('active', 'partially_deducted');
    IF v_available < v_before.bale_deduction THEN
      RAISE EXCEPTION 'Available Bale balance is less than the voucher deduction. Review the voucher and advances before recording payment.' USING ERRCODE = '22023';
    END IF;
    v_remaining := v_before.bale_deduction;
    FOR v_advance IN SELECT * FROM public.advances
      WHERE worker_id = v_worker_id AND status IN ('active', 'partially_deducted')
      ORDER BY date, id
    LOOP
      EXIT WHEN v_remaining <= 0;
      v_deduct := LEAST(v_remaining, GREATEST(v_advance.amount - v_advance.amount_deducted, 0));
      IF v_deduct <= 0 THEN CONTINUE; END IF;
      UPDATE public.advances SET amount_deducted = amount_deducted + v_deduct,
        status = CASE WHEN amount_deducted + v_deduct >= amount THEN 'fully_deducted' ELSE 'partially_deducted' END
        WHERE id = v_advance.id RETURNING * INTO v_updated;
      INSERT INTO public.audit_log (actor_id, actor_email, action, table_name, record_id, before_row, after_row)
        VALUES (auth.uid(), v_email, 'update', 'advances', v_advance.id, to_jsonb(v_advance), to_jsonb(v_updated));
      v_changed := v_changed || jsonb_build_array(to_jsonb(v_updated));
      v_remaining := v_remaining - v_deduct;
    END LOOP;
  END IF;

  UPDATE public.payroll SET status = p_status WHERE id = p_payroll_id RETURNING * INTO v_after;
  INSERT INTO public.audit_log (actor_id, actor_email, action, table_name, record_id, before_row, after_row)
    VALUES (auth.uid(), v_email, 'update', 'payroll', v_before.id, to_jsonb(v_before), to_jsonb(v_after));
  RETURN jsonb_build_object('outcome', 'updated', 'payroll', to_jsonb(v_after), 'advances', v_changed);
END;
$$;

CREATE OR REPLACE FUNCTION public.record_advance_deduction_atomic(p_advance_id uuid, p_amount numeric)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_worker_id uuid;
  v_before public.advances%ROWTYPE;
  v_after public.advances%ROWTYPE;
  v_email text;
BEGIN
  IF public.is_founder() IS NOT TRUE THEN RAISE EXCEPTION 'Founder access is required.' USING ERRCODE = '42501'; END IF;
  IF p_amount IS NULL OR p_amount <= 0 OR p_amount <> round(p_amount, 2) THEN
    RAISE EXCEPTION 'Enter a positive deduction with at most two decimal places.' USING ERRCODE = '22023';
  END IF;
  SELECT worker_id INTO v_worker_id FROM public.advances WHERE id = p_advance_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Advance not found.' USING ERRCODE = 'P0002'; END IF;
  PERFORM 1 FROM public.workers WHERE id = v_worker_id FOR UPDATE;
  SELECT * INTO v_before FROM public.advances WHERE id = p_advance_id FOR UPDATE;
  IF NOT FOUND OR v_before.worker_id <> v_worker_id THEN
    RAISE EXCEPTION 'Advance changed. Refresh and retry.' USING ERRCODE = '40001';
  END IF;
  IF v_before.status NOT IN ('active', 'partially_deducted') OR p_amount > v_before.amount - v_before.amount_deducted THEN
    RAISE EXCEPTION 'The deduction exceeds the current active balance. Refresh and review the advance.' USING ERRCODE = '22023';
  END IF;
  UPDATE public.advances SET amount_deducted = amount_deducted + p_amount,
    status = CASE WHEN amount_deducted + p_amount >= amount THEN 'fully_deducted' ELSE 'partially_deducted' END
    WHERE id = p_advance_id RETURNING * INTO v_after;
  SELECT email INTO v_email FROM public.users WHERE id = auth.uid();
  INSERT INTO public.audit_log (actor_id, actor_email, action, table_name, record_id, before_row, after_row)
    VALUES (auth.uid(), v_email, 'update', 'advances', v_before.id, to_jsonb(v_before), to_jsonb(v_after));
  RETURN to_jsonb(v_after);
END;
$$;

CREATE OR REPLACE FUNCTION public.set_advance_status_atomic(p_advance_id uuid, p_status text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_worker_id uuid;
  v_before public.advances%ROWTYPE;
  v_after public.advances%ROWTYPE;
  v_email text;
BEGIN
  IF public.is_founder() IS NOT TRUE THEN RAISE EXCEPTION 'Founder access is required.' USING ERRCODE = '42501'; END IF;
  IF p_status IS NULL OR p_status NOT IN ('active', 'partially_deducted', 'fully_deducted', 'cancelled') THEN
    RAISE EXCEPTION 'Invalid advance status.' USING ERRCODE = '22023';
  END IF;
  SELECT worker_id INTO v_worker_id FROM public.advances WHERE id = p_advance_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Advance not found.' USING ERRCODE = 'P0002'; END IF;
  PERFORM 1 FROM public.workers WHERE id = v_worker_id FOR UPDATE;
  SELECT * INTO v_before FROM public.advances WHERE id = p_advance_id FOR UPDATE;
  IF NOT FOUND OR v_before.worker_id <> v_worker_id THEN
    RAISE EXCEPTION 'Advance changed. Refresh and retry.' USING ERRCODE = '40001';
  END IF;
  IF (p_status = 'active' AND v_before.amount_deducted <> 0)
     OR (p_status = 'partially_deducted' AND (v_before.amount_deducted <= 0 OR v_before.amount_deducted >= v_before.amount))
     OR (p_status = 'fully_deducted' AND v_before.amount_deducted <> v_before.amount) THEN
    RAISE EXCEPTION 'Advance status does not match its current balance.' USING ERRCODE = '22023';
  END IF;
  UPDATE public.advances SET status = p_status WHERE id = p_advance_id RETURNING * INTO v_after;
  SELECT email INTO v_email FROM public.users WHERE id = auth.uid();
  INSERT INTO public.audit_log (actor_id, actor_email, action, table_name, record_id, before_row, after_row)
    VALUES (auth.uid(), v_email, 'update', 'advances', v_before.id, to_jsonb(v_before), to_jsonb(v_after));
  RETURN to_jsonb(v_after);
END;
$$;

REVOKE ALL ON FUNCTION public.set_payroll_status_atomic(uuid, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.record_advance_deduction_atomic(uuid, numeric) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.set_advance_status_atomic(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_payroll_status_atomic(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_advance_deduction_atomic(uuid, numeric) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_advance_status_atomic(uuid, text) TO authenticated;


-- @@ source: 20261102000001_founder_guard.sql

-- Serialize profile mutations and protect the last Founder, even for old
-- service-role clients using direct UPDATE/DELETE. Profile deletion and its
-- database cleanup are atomic; Supabase Auth removal remains a separate call.
CREATE SCHEMA IF NOT EXISTS app_private;
REVOKE ALL ON SCHEMA app_private FROM PUBLIC, anon, authenticated, service_role;
CREATE TABLE IF NOT EXISTS app_private.founder_guard (
  singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton),
  revision bigint NOT NULL DEFAULT 0
);
INSERT INTO app_private.founder_guard (singleton) VALUES (true) ON CONFLICT DO NOTHING;
REVOKE ALL ON app_private.founder_guard FROM PUBLIC, anon, authenticated, service_role;

-- Updating rather than merely locking the row also makes a concurrent stale
-- REPEATABLE READ transaction fail with serialization_failure rather than
-- letting it use a snapshot from before the previous change.
CREATE OR REPLACE FUNCTION app_private.lock_founder_guard()
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  UPDATE app_private.founder_guard SET revision = revision + 1 WHERE singleton = true;
  IF NOT FOUND THEN RAISE EXCEPTION 'Founder guard is unavailable.' USING ERRCODE = '55000'; END IF;
END;
$$;

CREATE OR REPLACE FUNCTION app_private.lock_user_mutations()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM app_private.lock_founder_guard();
  RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION app_private.check_founder_after_update()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF EXISTS (SELECT 1 FROM old_user_rows WHERE role = 'founder') AND
     NOT EXISTS (SELECT 1 FROM public.users WHERE role = 'founder') THEN
    RAISE EXCEPTION 'Cannot remove the last Founder account.' USING ERRCODE = '23514';
  END IF;
  RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION app_private.check_founder_after_delete()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF EXISTS (SELECT 1 FROM deleted_user_rows WHERE role = 'founder') AND
     NOT EXISTS (SELECT 1 FROM public.users WHERE role = 'founder') THEN
    RAISE EXCEPTION 'Cannot remove the last Founder account.' USING ERRCODE = '23514';
  END IF;
  RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION app_private.prevent_user_truncate()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  RAISE EXCEPTION 'User profiles cannot be truncated.' USING ERRCODE = '23514';
END;
$$;

DROP TRIGGER IF EXISTS lock_user_mutations ON public.users;
CREATE TRIGGER lock_user_mutations BEFORE UPDATE OR DELETE ON public.users
FOR EACH STATEMENT EXECUTE FUNCTION app_private.lock_user_mutations();
DROP TRIGGER IF EXISTS check_founder_after_update ON public.users;
CREATE TRIGGER check_founder_after_update AFTER UPDATE ON public.users
REFERENCING OLD TABLE AS old_user_rows FOR EACH STATEMENT EXECUTE FUNCTION app_private.check_founder_after_update();
DROP TRIGGER IF EXISTS check_founder_after_delete ON public.users;
CREATE TRIGGER check_founder_after_delete AFTER DELETE ON public.users
REFERENCING OLD TABLE AS deleted_user_rows FOR EACH STATEMENT EXECUTE FUNCTION app_private.check_founder_after_delete();
DROP TRIGGER IF EXISTS prevent_user_truncate ON public.users;
CREATE TRIGGER prevent_user_truncate BEFORE TRUNCATE ON public.users
FOR EACH STATEMENT EXECUTE FUNCTION app_private.prevent_user_truncate();

-- Only the server-side service role may invoke these; the server authenticates
-- the caller and passes its user ID, which is re-checked under the guard.
CREATE OR REPLACE FUNCTION public.update_team_profile_guarded(p_actor uuid, p_target uuid, p_name text, p_role text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE v_target public.users%ROWTYPE; v_updated public.users%ROWTYPE;
BEGIN
  PERFORM app_private.lock_founder_guard();
  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id = p_actor AND role = 'founder') THEN
    RAISE EXCEPTION 'Founder access is required.' USING ERRCODE = '42501';
  END IF;
  IF p_target = p_actor AND p_role IS DISTINCT FROM 'founder' THEN
    RAISE EXCEPTION 'You cannot demote your own Founder account.' USING ERRCODE = '22023';
  END IF;
  IF p_name IS NULL OR length(btrim(p_name)) < 2 OR p_role IS NULL OR p_role NOT IN ('founder', 'supervisor') THEN
    RAISE EXCEPTION 'Invalid team profile.' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO v_target FROM public.users WHERE id = p_target FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Team account not found.' USING ERRCODE = 'P0002'; END IF;
  UPDATE public.users SET name = btrim(p_name), role = p_role WHERE id = p_target RETURNING * INTO v_updated;
  RETURN to_jsonb(v_updated);
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_team_profile_guarded(p_actor uuid, p_target uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE v_target public.users%ROWTYPE; v_actor_email text;
BEGIN
  PERFORM app_private.lock_founder_guard();
  SELECT email INTO v_actor_email FROM public.users WHERE id = p_actor AND role = 'founder';
  IF NOT FOUND THEN RAISE EXCEPTION 'Founder access is required.' USING ERRCODE = '42501'; END IF;
  IF p_target = p_actor THEN RAISE EXCEPTION 'You cannot delete your own Founder account.' USING ERRCODE = '22023'; END IF;
  SELECT * INTO v_target FROM public.users WHERE id = p_target FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Team account not found.' USING ERRCODE = 'P0002'; END IF;
  IF v_target.role = 'founder' AND (SELECT count(*) FROM public.users WHERE role = 'founder') <= 1 THEN
    RAISE EXCEPTION 'Cannot delete the last Founder account.' USING ERRCODE = '23514';
  END IF;

  UPDATE public.attendance SET recorded_by = NULL WHERE recorded_by = p_target;
  UPDATE public.expenses SET created_by = NULL WHERE created_by = p_target;
  UPDATE public.email_templates SET updated_by = NULL WHERE updated_by = p_target;
  UPDATE public.email_logs SET sent_by = NULL WHERE sent_by = p_target;
  DELETE FROM public.project_supervisors WHERE supervisor_id = p_target;
  UPDATE public.workers SET active = false WHERE id = p_target;
  DELETE FROM public.users WHERE id = p_target;
  INSERT INTO public.audit_log (actor_id, actor_email, action, table_name, record_id, before_row, after_row)
    VALUES (p_actor, v_actor_email, 'delete', 'users', p_target, to_jsonb(v_target), NULL);
  RETURN to_jsonb(v_target);
END;
$$;

REVOKE ALL ON FUNCTION public.update_team_profile_guarded(uuid, uuid, text, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.delete_team_profile_guarded(uuid, uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.update_team_profile_guarded(uuid, uuid, text, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.delete_team_profile_guarded(uuid, uuid) TO service_role;


-- @@ source: 20261103000000_pending_attendance_queue.sql

-- Founder review queue: do not rely on the shared client's capped attendance load.
-- Read-only and SECURITY INVOKER: existing RLS/grants remain in force. Deploy
-- this migration before the client using it; no existing attendance is changed.
create index if not exists attendance_pending_review_order_idx
  on public.attendance (date desc, id desc)
  where is_founder_override = false and status in ('present', 'half_day');

create or replace function public.pending_attendance_approvals(
  p_cursor_date date default null,
  p_cursor_id uuid default null,
  p_limit integer default 3
) returns jsonb
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  result jsonb;
begin
  if not coalesce(public.is_founder(), false) then
    raise exception 'Only Founders may view the supervisor approval queue' using errcode = '42501';
  end if;
  if (p_cursor_date is null) <> (p_cursor_id is null) then
    raise exception 'Both cursor values are required' using errcode = '22023';
  end if;
  if p_limit is null or p_limit < 1 or p_limit > 50 then
    raise exception 'Invalid page size' using errcode = '22023';
  end if;

  with pending as materialized (
    select a.*, w.name as worker_name, w.position as worker_position, p.name as project_name
    from public.attendance a
    left join public.workers w on w.id = a.worker_id
    left join public.projects p on p.id = a.project_id
    where a.is_founder_override = false
      and a.status in ('present', 'half_day')
      and (
        a.worker_id = a.recorded_by
        or strpos(coalesce(a.notes, ''), 'Pending Founder Review') > 0
        or strpos(coalesce(a.notes, ''), 'Founder Review:') > 0
        or strpos(lower(coalesce(w.position, '')), 'supervisor') > 0
        or exists (
          select 1 from public.users u
          where u.role = 'supervisor'
            and (u.id = w.id or lower(btrim(u.name)) = lower(btrim(w.name)))
        )
      )
  ), page as materialized (
    select * from pending
    where p_cursor_date is null or (date, id) < (p_cursor_date, p_cursor_id)
    order by date desc, id desc
    limit p_limit + 1
  ), visible as (
    select * from page order by date desc, id desc limit p_limit
  )
  select jsonb_build_object(
    'total', (select count(*) from pending),
    'has_more', (select count(*) > p_limit from page),
    'items', coalesce((select jsonb_agg(to_jsonb(visible) order by date desc, id desc) from visible), '[]'::jsonb)
  ) into result;
  return result;
end;
$$;

revoke all on function public.pending_attendance_approvals(date, uuid, integer) from public, anon;
grant execute on function public.pending_attendance_approvals(date, uuid, integer) to authenticated;


-- @@ source: 20261103000001_attendance_history.sql

-- Server-side attendance history. Both functions run as the caller: existing
-- attendance, worker, project and user RLS/grants still apply. No rows changed.
create index if not exists attendance_history_sheet_order_idx
  on public.attendance (date desc, project_id asc, id asc);

create or replace function public.attendance_history_matching(
  p_project_id uuid default null,
  p_status text default null,
  p_date date default null,
  p_search text default null
) returns table (
  id uuid, worker_id uuid, project_id uuid, date date, status text,
  hours_worked numeric, notes text, recorded_by uuid, is_founder_override boolean,
  submitted_at timestamptz, created_at timestamptz,
  worker_name text, worker_position text, project_name text, is_supervisor boolean
)
language sql stable security invoker set search_path = ''
as $$
  select a.id, a.worker_id, a.project_id, a.date, a.status, a.hours_worked,
    a.notes, a.recorded_by, a.is_founder_override, a.submitted_at, a.created_at,
    w.name, w.position, p.name,
    coalesce(a.worker_id = a.recorded_by, false)
      or strpos(coalesce(a.notes, ''), 'Pending Founder Review') > 0
      or strpos(coalesce(a.notes, ''), 'Founder Review:') > 0
      or strpos(lower(coalesce(w.position, '')), 'supervisor') > 0
      or exists (select 1 from public.users u where u.role = 'supervisor'
        and (u.id = w.id or lower(btrim(u.name)) = lower(btrim(w.name))))
  from public.attendance a
  left join public.workers w on w.id = a.worker_id
  left join public.projects p on p.id = a.project_id
  where (p_project_id is null or a.project_id = p_project_id)
    and (p_status is null or a.status = p_status)
    and (p_date is null or a.date = p_date)
    and (nullif(btrim(p_search), '') is null
      or strpos(lower(coalesce(w.name, '')), lower(btrim(p_search))) > 0
      or strpos(lower(coalesce(w.position, '')), lower(btrim(p_search))) > 0
      or strpos(lower(coalesce(p.name, '')), lower(btrim(p_search))) > 0
      or strpos(lower(coalesce(a.notes, '')), lower(btrim(p_search))) > 0)
$$;

-- A page contains at most p_limit groups or records. The extra row is only
-- used for has_more, so the PostgREST response limit cannot silently truncate it.
create or replace function public.attendance_history_page(
  p_mode text,
  p_project_id uuid default null,
  p_status text default null,
  p_date date default null,
  p_search text default null,
  p_cursor_date date default null,
  p_cursor_project_id uuid default null,
  p_cursor_id uuid default null,
  p_limit integer default 10
) returns jsonb
language plpgsql stable security invoker set search_path = ''
as $$
declare result jsonb;
begin
  if p_mode is null or p_mode not in ('sheets', 'records') then
    raise exception 'Invalid history page mode' using errcode = '22023';
  end if;
  if p_limit is null or p_limit < 1 or p_limit > 50 then
    raise exception 'Invalid history page size' using errcode = '22023';
  end if;
  if p_status is not null and p_status not in ('present','half_day','absent','leave') then
    raise exception 'Invalid attendance status' using errcode = '22023';
  end if;
  if length(coalesce(p_search, '')) > 200 then
    raise exception 'Search is too long' using errcode = '22023';
  end if;
  if p_mode = 'sheets' then
    if (p_cursor_date is null) <> (p_cursor_project_id is null) or p_cursor_id is not null then
      raise exception 'Invalid sheet cursor' using errcode = '22023';
    end if;
    with grouped as (
      select h.date, h.project_id, max(h.project_name) as project_name,
        count(*) as record_count,
        count(*) filter (where h.status = 'present') as present_count,
        count(*) filter (where h.status = 'half_day') as half_day_count,
        count(*) filter (where h.status = 'absent') as absent_count,
        count(*) filter (where h.status = 'leave') as leave_count,
        count(*) filter (where h.is_supervisor and not h.is_founder_override and h.status in ('present','half_day')) as pending_count
      from public.attendance_history_matching(p_project_id,p_status,p_date,p_search) h
      where p_cursor_date is null or h.date < p_cursor_date
        or (h.date = p_cursor_date and h.project_id > p_cursor_project_id)
      group by h.date,h.project_id
      order by h.date desc,h.project_id asc
      limit p_limit + 1
    ), visible as (
      select * from grouped order by date desc, project_id asc limit p_limit
    )
    select jsonb_build_object('has_more', (select count(*) > p_limit from grouped),
      'items', coalesce((select jsonb_agg(to_jsonb(v) order by v.date desc,v.project_id asc) from visible v), '[]'::jsonb)) into result;
  else
    if p_project_id is null or p_date is null or p_cursor_date is not null or p_cursor_project_id is not null then
      raise exception 'Record pages require a site and date' using errcode = '22023';
    end if;
    with records as (
      select h.* from public.attendance_history_matching(p_project_id,p_status,p_date,p_search) h
      where p_cursor_id is null or h.id > p_cursor_id
      order by h.id asc limit p_limit + 1
    ), visible as (
      select * from records order by id asc limit p_limit
    )
    select jsonb_build_object('has_more', (select count(*) > p_limit from records),
      'items', coalesce((select jsonb_agg(to_jsonb(v) order by v.id asc) from visible v), '[]'::jsonb)) into result;
  end if;
  return result;
end;
$$;

revoke all on function public.attendance_history_matching(uuid,text,date,text) from public, anon;
revoke all on function public.attendance_history_page(text,uuid,text,date,text,date,uuid,uuid,integer) from public, anon;
grant execute on function public.attendance_history_matching(uuid,text,date,text) to authenticated;
grant execute on function public.attendance_history_page(text,uuid,text,date,text,date,uuid,uuid,integer) to authenticated;


-- @@ source: 20261103000002_payroll_input_snapshot.sql

-- Founder-only, read-only payroll inputs from one database statement snapshot.
-- No voucher, attendance, advance or payment is changed by this migration.
-- The caller remains subject to existing RLS and table grants.
create or replace function public.payroll_input_snapshot(
  p_period_start date,
  p_period_end date,
  p_project_id uuid default null
) returns jsonb
language plpgsql stable security invoker set search_path = ''
as $$
declare
  v_count bigint;
  v_notes_bytes bigint;
  v_result jsonb;
begin
  if not coalesce(public.is_founder(), false) then
    raise exception 'Founder access is required.' using errcode = '42501';
  end if;
  if p_period_start is null or p_period_end is null or p_period_end < p_period_start then
    raise exception 'Invalid payroll period.' using errcode = '22023';
  end if;
  if p_project_id is not null and not exists(select 1 from public.projects where id = p_project_id) then
    raise exception 'The selected project is unavailable. Refresh and choose a valid site.' using errcode = '22023';
  end if;

  select count(*), coalesce(sum(octet_length(coalesce(notes,''))),0) into v_count, v_notes_bytes
  from public.attendance
  where date >= p_period_start and date <= p_period_end
    and (p_project_id is null or project_id = p_project_id);
  if v_count > 10000 or v_notes_bytes > 2097152 then
    raise exception 'Payroll inputs are too large to load safely. Choose a narrower period or site.' using errcode = '54000';
  end if;

  with candidates as (
    select distinct w.id from public.attendance a join public.workers w on w.id = a.worker_id
    where a.date >= p_period_start and a.date <= p_period_end
      and (p_project_id is null or a.project_id = p_project_id) and w.active
  )
  select count(*) into v_count from public.advances adv join candidates c on c.id = adv.worker_id
  where adv.status in ('active','partially_deducted') and (p_project_id is null or adv.project_id = p_project_id);
  if v_count > 10000 then
    raise exception 'Too many advance records to load safely. Choose a narrower site or review the ledger.' using errcode = '54000';
  end if;

  with candidates as (
    select distinct w.id from public.attendance a join public.workers w on w.id = a.worker_id
    where a.date >= p_period_start and a.date <= p_period_end
      and (p_project_id is null or a.project_id = p_project_id) and w.active
  )
  select count(*) into v_count from public.payroll pay join candidates c on c.id = pay.worker_id
  where pay.period_start = p_period_start and pay.period_end = p_period_end;
  if v_count > 10000 then
    raise exception 'Too many payroll vouchers to load safely. Review the ledger before generating.' using errcode = '54000';
  end if;
  if exists (
    select 1 from public.payroll pay
    where pay.period_start = p_period_start and pay.period_end = p_period_end
      and exists(select 1 from public.attendance a join public.workers w on w.id = a.worker_id
        where w.active and w.id = pay.worker_id and a.date >= p_period_start and a.date <= p_period_end
          and (p_project_id is null or a.project_id = p_project_id))
    group by pay.worker_id having count(*) > 1
  ) then
    raise exception 'Duplicate vouchers already exist for a worker and period. Review them before generating payroll.' using errcode = '23505';
  end if;

  with attendance_data as materialized (
    select * from public.attendance a
    where a.date >= p_period_start and a.date <= p_period_end
      and (p_project_id is null or a.project_id = p_project_id)
  ), candidates as materialized (
    select w.* from public.workers w
    where w.active and exists (select 1 from attendance_data a where a.worker_id = w.id)
  ), relevant_projects as (
    select p.id, p.name from public.projects p
    where p.id = p_project_id or exists (select 1 from attendance_data a where a.project_id = p.id)
  ), relevant_users as (
    select u.id, u.name, u.role from public.users u
    -- Return all supervisor identities: JS name normalization must not diverge
    -- from a database pre-filter and accidentally bypass verification.
    where u.role = 'supervisor'
  ), relevant_advances as (
    select adv.* from public.advances adv
    where adv.status in ('active','partially_deducted')
      and (p_project_id is null or adv.project_id = p_project_id)
      and exists(select 1 from candidates w where w.id = adv.worker_id)
  ), relevant_payroll as (
    select pay.* from public.payroll pay
    where pay.period_start = p_period_start and pay.period_end = p_period_end
      and exists(select 1 from candidates w where w.id = pay.worker_id)
  )
  select jsonb_build_object(
    'attendance', coalesce((select jsonb_agg(to_jsonb(x)) from attendance_data x),'[]'::jsonb),
    'workers', coalesce((select jsonb_agg(to_jsonb(x)) from candidates x),'[]'::jsonb),
    'projects', coalesce((select jsonb_agg(to_jsonb(x)) from relevant_projects x),'[]'::jsonb),
    'users', coalesce((select jsonb_agg(to_jsonb(x)) from relevant_users x),'[]'::jsonb),
    'advances', coalesce((select jsonb_agg(to_jsonb(x)) from relevant_advances x),'[]'::jsonb),
    'payroll', coalesce((select jsonb_agg(to_jsonb(x)) from relevant_payroll x),'[]'::jsonb)
  ) into v_result;
  if octet_length(v_result::text) > 8388608 then
    raise exception 'Payroll inputs exceed the safe response size. Choose a narrower period or site.' using errcode = '54000';
  end if;
  return v_result;
end;
$$;
revoke all on function public.payroll_input_snapshot(date,date,uuid) from public, anon;
grant execute on function public.payroll_input_snapshot(date,date,uuid) to authenticated;


-- @@ source: 20261103000003_sms_history.sql

-- Read-only Founder history. Functions run as the caller and retain table RLS.
-- Index creation can briefly block inserts: schedule on a quiet database.
create index if not exists sms_logs_history_order_idx on public.sms_logs (sent_at desc, id desc);

create or replace function public.sms_history_summary() returns jsonb
language plpgsql stable security invoker set search_path = '' as $$
declare result jsonb;
begin
  if not coalesce(public.is_founder(), false) then
    raise exception 'Founder access required' using errcode = '42501';
  end if;
  select jsonb_build_object('total', count(*), 'delivered', count(*) filter (where status = 'delivered' and not simulated))
    into result from public.sms_logs;
  return result;
end;
$$;

create or replace function public.sms_history_page(
  p_search text default null, p_status text default null,
  p_from date default null, p_to date default null,
  p_cursor_sent_at timestamptz default null, p_cursor_id uuid default null,
  p_limit integer default 25
) returns jsonb
language plpgsql stable security invoker set search_path = '' as $$
declare result jsonb;
begin
  if not coalesce(public.is_founder(), false) then
    raise exception 'Founder access required' using errcode = '42501';
  end if;
  if p_limit is null or p_limit < 1 or p_limit > 50 then
    raise exception 'Invalid page size' using errcode = '22023';
  end if;
  if length(coalesce(p_search, '')) > 200 then
    raise exception 'Search is too long' using errcode = '22023';
  end if;
  if p_status is not null and p_status not in ('sent','delivered','failed','pending','simulated') then
    raise exception 'Invalid status' using errcode = '22023';
  end if;
  if p_from is not null and p_to is not null and p_from > p_to then
    raise exception 'Invalid date range' using errcode = '22023';
  end if;
  if (p_cursor_sent_at is null) <> (p_cursor_id is null) then
    raise exception 'Invalid cursor' using errcode = '22023';
  end if;
  with matches as (
    select s.id,s.invoice_id,s.recipient,s.phone,s.message,s.status,s.simulated,
      s.provider_message_id,s.provider_status,s.error_message,s.updated_at,s.sent_at,
      i.invoice_number
    from public.sms_logs s
    left join public.invoices i on i.id = s.invoice_id
    where (p_status is null or (p_status = 'simulated' and s.simulated)
      or (p_status <> 'simulated' and not s.simulated and s.status = p_status))
      and (p_from is null or s.sent_at >= (p_from::timestamp at time zone 'Asia/Manila'))
      and (p_to is null or s.sent_at < ((p_to + 1)::timestamp at time zone 'Asia/Manila'))
      and (p_cursor_sent_at is null or (s.sent_at,s.id) < (p_cursor_sent_at,p_cursor_id))
      and (nullif(btrim(p_search), '') is null
        or strpos(lower(s.recipient),lower(btrim(p_search))) > 0
        or strpos(lower(s.phone),lower(btrim(p_search))) > 0
        or strpos(lower(s.message),lower(btrim(p_search))) > 0
        or strpos(lower(coalesce(i.invoice_number,'')),lower(btrim(p_search))) > 0)
    order by s.sent_at desc,s.id desc limit p_limit + 1
  ), visible as (select * from matches order by sent_at desc,id desc limit p_limit)
  select jsonb_build_object('has_more',(select count(*) > p_limit from matches),
    'items',coalesce((select jsonb_agg(to_jsonb(v) order by v.sent_at desc,v.id desc) from visible v),'[]'::jsonb)) into result;
  return result;
end;
$$;
revoke all on function public.sms_history_summary() from public, anon;
revoke all on function public.sms_history_page(text,text,date,date,timestamptz,uuid,integer) from public, anon;
grant execute on function public.sms_history_summary() to authenticated;
grant execute on function public.sms_history_page(text,text,date,date,timestamptz,uuid,integer) to authenticated;


-- @@ source: 20261103000004_payroll_attendance_matrix.sql

-- Founder-only, bounded, read-only matrix. No attendance or financial writes.
-- A site has no assigned crew table: scoped rows are workers with site logs.
create or replace function public.payroll_attendance_matrix(
  p_period_start date, p_period_end date, p_project_id uuid default null
) returns jsonb language plpgsql stable security invoker set search_path = '' as $$
declare
  v_attendance_count bigint;
  v_worker_count bigint;
  v_payroll_count bigint;
  v_result jsonb;
begin
  if not coalesce(public.is_founder(), false) then
    raise exception 'Founder access is required.' using errcode = '42501';
  end if;
  if p_period_start is null or p_period_end is null or p_period_end < p_period_start then
    raise exception 'Invalid attendance period.' using errcode = '22023';
  end if;
  if p_period_end - p_period_start > 92 then
    raise exception 'Choose a period of at most 93 days for the matrix.' using errcode = '22023';
  end if;
  if p_project_id is not null and not exists(select 1 from public.projects where id = p_project_id) then
    raise exception 'Selected site is unavailable.' using errcode = '22023';
  end if;
  select count(*) into v_attendance_count from public.attendance a
  where a.date between p_period_start and p_period_end and (p_project_id is null or a.project_id = p_project_id);
  if v_attendance_count > 10000 then
    raise exception 'Too many attendance records for the matrix. Choose a narrower period or site.' using errcode = '54000';
  end if;
  with period_attendance as materialized (
    select a.worker_id from public.attendance a
    where a.date between p_period_start and p_period_end and (p_project_id is null or a.project_id = p_project_id)
  )
  select count(*) into v_worker_count from public.workers w
  where (p_project_id is null and w.active)
     or exists (select 1 from period_attendance a where a.worker_id = w.id);
  if v_worker_count > 10000 or v_worker_count * (p_period_end - p_period_start + 1) > 10000 then
    raise exception 'Matrix is too large to display safely. Choose a narrower period or site.' using errcode = '54000';
  end if;
  with period_attendance as materialized (
    select a.worker_id from public.attendance a
    where a.date between p_period_start and p_period_end and (p_project_id is null or a.project_id = p_project_id)
  ), candidates as materialized (
    select w.id from public.workers w where (p_project_id is null and w.active)
      or exists (select 1 from period_attendance a where a.worker_id = w.id)
  )
  select count(*) into v_payroll_count from public.payroll p
  join candidates w on w.id = p.worker_id
  where p.period_start = p_period_start and p.period_end = p_period_end;
  if v_payroll_count > 10000 then
    raise exception 'Too many period vouchers for the matrix. Choose a narrower site or review vouchers.' using errcode = '54000';
  end if;

  with period_attendance as materialized (
    select a.id,a.worker_id,a.project_id,a.date,a.status from public.attendance a
    where a.date between p_period_start and p_period_end and (p_project_id is null or a.project_id = p_project_id)
  ), candidates as materialized (
    select w.id,w.name,w.position,w.active,w.pay_rate,w.pay_rate_type from public.workers w
    where (p_project_id is null and w.active)
      or exists (select 1 from period_attendance a where a.worker_id = w.id)
  ), sites as materialized (
    select p.id,p.name from public.projects p where p.id = p_project_id
      or exists (select 1 from period_attendance a where a.project_id = p.id)
  ), vouchers as materialized (
    select p.id,p.worker_id,p.gross_pay,p.net_pay,p.status from public.payroll p
    where p.period_start = p_period_start and p.period_end = p_period_end
      and exists(select 1 from candidates w where w.id = p.worker_id)
  )
  select jsonb_build_object(
    'attendance',coalesce((select jsonb_agg(to_jsonb(a)) from period_attendance a),'[]'::jsonb),
    'workers',coalesce((select jsonb_agg(to_jsonb(w)) from candidates w),'[]'::jsonb),
    'projects',coalesce((select jsonb_agg(to_jsonb(p)) from sites p),'[]'::jsonb),
    'vouchers',coalesce((select jsonb_agg(to_jsonb(v)) from vouchers v),'[]'::jsonb)
  ) into v_result;
  if octet_length(v_result::text) > 8388608 then
    raise exception 'Matrix response is too large. Choose a narrower period or site.' using errcode = '54000';
  end if;
  return v_result;
end;
$$;
revoke all on function public.payroll_attendance_matrix(date,date,uuid) from public,anon;
grant execute on function public.payroll_attendance_matrix(date,date,uuid) to authenticated;


-- @@ source: 20261104000000_visible_projects.sql

-- Phase 1: additive. Deploy this read function before the matching app.
-- It does not by itself restrict existing direct table access.
CREATE OR REPLACE FUNCTION public.visible_projects()
RETURNS TABLE (
  id uuid, name text, client_id uuid, location text, budget_estimate numeric,
  status text, start_date date, target_completion_date date, created_at timestamptz
)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
  SELECT p.id, p.name,
         CASE WHEN public.is_founder() THEN p.client_id ELSE NULL END,
         p.location,
         CASE WHEN public.is_founder() THEN p.budget_estimate ELSE NULL END,
         p.status, p.start_date, p.target_completion_date, p.created_at
  FROM public.projects AS p
  WHERE auth.uid() IS NOT NULL
    AND (public.is_founder() OR public.is_supervisor_assigned(p.id));
$$;
REVOKE ALL ON FUNCTION public.visible_projects() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.visible_projects() TO authenticated;


-- @@ source: 20261104000001_project_column_privacy.sql

-- Phase 2: breaking access change. Apply only after the app using
-- visible_projects() is deployed and users have refreshed. See rollout guide.
-- Refuse to remove direct access if the replacement function is not ready.
DO $$
BEGIN
  IF to_regprocedure('public.visible_projects()') IS NULL
     OR NOT EXISTS (SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('public.visible_projects()') AND prosecdef)
     OR NOT coalesce(has_function_privilege('authenticated',to_regprocedure('public.visible_projects()'),'EXECUTE'),false)
     OR coalesce(has_function_privilege('anon',to_regprocedure('public.visible_projects()'),'EXECUTE'),true) THEN
    RAISE EXCEPTION 'Install and verify visible_projects before restricting project columns.';
  END IF;
END $$;
-- Revoking a table grant does not remove independent column-level grants.
REVOKE SELECT ON public.projects FROM PUBLIC, anon, authenticated;
REVOKE SELECT (id, name, client_id, location, budget_estimate, status, start_date, target_completion_date, created_at)
  ON public.projects FROM PUBLIC, anon, authenticated;
GRANT SELECT (id, name, location, status, start_date, target_completion_date, created_at)
  ON public.projects TO authenticated;


-- @@ source: 20261104000002_login_cooldown.sql

-- Additive prerequisite for the app's shared, per-account-and-network password
-- cooldown. The app must not depend on this until it is installed and checked.
-- This does not limit direct requests to Supabase Auth; provider protections
-- remain necessary. No passwords, email addresses or IP addresses are stored.
CREATE TABLE IF NOT EXISTS public.login_cooldown_buckets (
  bucket_key text PRIMARY KEY CHECK (bucket_key ~ '^[0-9a-f]{64}$'),
  failures integer NOT NULL DEFAULT 0 CHECK (failures BETWEEN 0 AND 5),
  last_failure_at timestamptz,
  locked_until timestamptz,
  touched_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.login_cooldown_reservations (
  token uuid PRIMARY KEY,
  bucket_key text NOT NULL REFERENCES public.login_cooldown_buckets(bucket_key) ON DELETE CASCADE,
  expires_at timestamptz NOT NULL
);
CREATE INDEX IF NOT EXISTS login_cooldown_reservations_bucket_idx ON public.login_cooldown_reservations(bucket_key);
ALTER TABLE public.login_cooldown_buckets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.login_cooldown_reservations ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.login_cooldown_buckets, public.login_cooldown_reservations FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.reserve_login_attempt(p_bucket text, p_token uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.login_cooldown_buckets%ROWTYPE; v_now timestamptz := clock_timestamp(); v_pending integer;
BEGIN
  IF p_bucket IS NULL OR p_bucket !~ '^[0-9a-f]{64}$' OR p_token IS NULL THEN RAISE EXCEPTION 'Invalid login guard input'; END IF;
  IF random() < 0.01 AND pg_try_advisory_xact_lock(hashtextextended('asinta_login_guard_cleanup', 0)) THEN
    DELETE FROM public.login_cooldown_buckets WHERE bucket_key IN (
      SELECT bucket_key FROM public.login_cooldown_buckets
      WHERE touched_at < v_now - interval '1 day'
      ORDER BY touched_at LIMIT 100 FOR UPDATE SKIP LOCKED
    );
  END IF;
  INSERT INTO public.login_cooldown_buckets(bucket_key,touched_at) VALUES (p_bucket,v_now) ON CONFLICT (bucket_key) DO NOTHING;
  SELECT * INTO b FROM public.login_cooldown_buckets WHERE bucket_key=p_bucket FOR UPDATE;
  v_now := clock_timestamp();
  DELETE FROM public.login_cooldown_reservations WHERE bucket_key=p_bucket AND expires_at <= v_now;
  IF b.locked_until IS NOT NULL AND b.locked_until > v_now THEN
    UPDATE public.login_cooldown_buckets SET touched_at=v_now WHERE bucket_key=p_bucket;
    RETURN jsonb_build_object('allowed',false,'retry_after',greatest(1,ceil(extract(epoch FROM b.locked_until-v_now))::integer));
  END IF;
  IF b.locked_until IS NOT NULL OR (b.last_failure_at IS NOT NULL AND b.last_failure_at <= v_now - interval '15 minutes') THEN
    UPDATE public.login_cooldown_buckets SET failures=0,last_failure_at=NULL,locked_until=NULL WHERE bucket_key=p_bucket;
    b.failures := 0;
  END IF;
  SELECT count(*) INTO v_pending FROM public.login_cooldown_reservations WHERE bucket_key=p_bucket;
  IF b.failures + v_pending >= 5 THEN
    RETURN jsonb_build_object('allowed',false,'retry_after',2);
  END IF;
  INSERT INTO public.login_cooldown_reservations(token,bucket_key,expires_at) VALUES(p_token,p_bucket,v_now+interval '2 minutes');
  UPDATE public.login_cooldown_buckets SET touched_at=v_now WHERE bucket_key=p_bucket;
  RETURN jsonb_build_object('allowed',true,'retry_after',0);
END $$;

CREATE OR REPLACE FUNCTION public.finish_login_attempt(p_bucket text,p_token uuid,p_outcome text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE b public.login_cooldown_buckets%ROWTYPE; v_now timestamptz := clock_timestamp(); v_deleted integer;
BEGIN
  IF p_bucket IS NULL OR p_bucket !~ '^[0-9a-f]{64}$' OR p_token IS NULL OR p_outcome IS NULL OR p_outcome NOT IN ('failure','success','unknown') THEN RAISE EXCEPTION 'Invalid login guard input'; END IF;
  SELECT * INTO b FROM public.login_cooldown_buckets WHERE bucket_key=p_bucket FOR UPDATE;
  IF NOT FOUND THEN RETURN jsonb_build_object('confirmed',false); END IF;
  v_now := clock_timestamp();
  DELETE FROM public.login_cooldown_reservations WHERE bucket_key=p_bucket AND token=p_token AND expires_at>v_now;
  GET DIAGNOSTICS v_deleted = ROW_COUNT;
  IF v_deleted=0 THEN RETURN jsonb_build_object('confirmed',false); END IF;
  IF p_outcome='failure' THEN
    UPDATE public.login_cooldown_buckets SET failures=least(failures+1,5),last_failure_at=v_now,locked_until=CASE WHEN failures+1>=5 THEN v_now+interval '5 minutes' ELSE locked_until END,touched_at=v_now WHERE bucket_key=p_bucket RETURNING * INTO b;
  ELSIF p_outcome='success' THEN
    UPDATE public.login_cooldown_buckets SET failures=0,last_failure_at=NULL,locked_until=NULL,touched_at=v_now WHERE bucket_key=p_bucket RETURNING * INTO b;
  ELSE
    UPDATE public.login_cooldown_buckets SET touched_at=v_now WHERE bucket_key=p_bucket;
  END IF;
  RETURN jsonb_build_object('confirmed',true,'retry_after',CASE WHEN b.locked_until>v_now THEN greatest(1,ceil(extract(epoch FROM b.locked_until-v_now))::integer) ELSE 0 END);
END $$;
REVOKE ALL ON FUNCTION public.reserve_login_attempt(text,uuid), public.finish_login_attempt(text,uuid,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.reserve_login_attempt(text,uuid), public.finish_login_attempt(text,uuid,text) TO service_role;


-- @@ source: 20261105000000_session_assurance_prerequisite.sql

-- Additive MFA-assurance prerequisite. This migration does not restrict any
-- existing access or change an account. It must be installed and verified before
-- an application calls the function. Hosted migration versions may differ;
-- follow the documented rollout, not an unconditional `supabase db push`.
--
-- Only the authenticated caller's own verified-factor presence is consulted.
-- The return value is boolean; factor identifiers, types and secrets are never
-- returned. auth.uid() and auth.jwt() reflect Supabase-verified request claims.
CREATE OR REPLACE FUNCTION public.session_assurance_satisfied()
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT CASE
    WHEN auth.uid() IS NULL THEN false
    WHEN (auth.jwt()->>'aal') NOT IN ('aal1', 'aal2') OR (auth.jwt()->>'aal') IS NULL THEN false
    WHEN (auth.jwt()->>'aal') = 'aal2' THEN true
    ELSE NOT EXISTS (
      SELECT 1 FROM auth.mfa_factors AS factor
      WHERE factor.user_id = auth.uid() AND factor.status = 'verified'
    )
  END;
$$;

REVOKE ALL ON FUNCTION public.session_assurance_satisfied() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.session_assurance_satisfied() TO authenticated;


-- @@ source: 20261105000001_mfa_table_storage_policies.sql

-- DRAFT: DO NOT APPLY TO A HOSTED PROJECT until the full MFA rollout is ready.
-- Requires the session_assurance_satisfied() prerequisite. This is only table
-- RLS plus the audited role helpers used by selected privileged
-- functions. All other SECURITY DEFINER functions and service-role routes need
-- separate review; it is not sufficient to enable email recovery.
-- Existing permissive policies remain in force (the restrictive rules AND with
-- them). An unenrolled user can continue with aal1, while an enrolled user
-- requires aal2. The own profile read exception is only for MFA bootstrapping.

-- Refuse deployment if a listed table is missing or no longer has RLS, or
-- if an unexpected public relation is accessible to authenticated clients.
-- This does not discover definer functions; audit those separately.
DO $$
DECLARE
  t text;
  expected text[] := ARRAY['advance_requests', 'advances', 'attendance', 'audit_log', 'clients', 'email_logs', 'email_templates', 'expenses', 'invoices', 'payroll', 'project_supervisors', 'projects', 'reminder_dispatches', 'sms_logs', 'tools', 'user_notifications', 'vendor_memory', 'workers', 'users'];
BEGIN
  IF pg_catalog.to_regprocedure('public.session_assurance_satisfied()') IS NULL THEN
    RAISE EXCEPTION 'Missing session assurance prerequisite';
  END IF;
  FOREACH t IN ARRAY expected LOOP
    IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_class c
      JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public' AND c.relname = t
        AND c.relkind IN ('r','p') AND c.relrowsecurity) THEN
      RAISE EXCEPTION 'Expected RLS-enabled public table missing: %', t;
    END IF;
  END LOOP;
  IF EXISTS (SELECT 1 FROM pg_catalog.pg_class c
    JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public' AND c.relkind IN ('r','p','v','m')
      AND NOT (c.relname = ANY(expected))
      AND (pg_catalog.has_table_privilege('authenticated', c.oid, 'SELECT, INSERT, UPDATE, DELETE')
        OR pg_catalog.has_any_column_privilege('authenticated', c.oid, 'SELECT, INSERT, UPDATE'))) THEN
    RAISE EXCEPTION 'Unexpected authenticated-accessible public relation: review before deployment';
  END IF;
  -- SECURITY DEFINER bypasses RLS. Refuse unexpected callable functions; the
  -- named functions still require their bodies/grants to be reviewed at rollout.
  IF EXISTS (
    SELECT 1 FROM pg_catalog.pg_proc p
    JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.prosecdef
      AND (pg_catalog.has_function_privilege('authenticated', p.oid, 'EXECUTE')
        OR pg_catalog.has_function_privilege('anon', p.oid, 'EXECUTE'))
      AND NOT EXISTS (
        SELECT 1 FROM unnest(ARRAY[
          pg_catalog.to_regprocedure('public.session_assurance_satisfied()'),
          pg_catalog.to_regprocedure('public.current_user_role()'),
          pg_catalog.to_regprocedure('public.is_founder()'),
          pg_catalog.to_regprocedure('public.is_supervisor_assigned(uuid)'),
          pg_catalog.to_regprocedure('public.visible_projects()'),
          pg_catalog.to_regprocedure('public.approve_advance_requests(uuid[])'),
          pg_catalog.to_regprocedure('public.review_advance_request(uuid,text)'),
          pg_catalog.to_regprocedure('public.issue_advance_request(uuid)'),
          pg_catalog.to_regprocedure('public.record_advance_deduction_atomic(uuid,numeric)'),
          pg_catalog.to_regprocedure('public.set_advance_status_atomic(uuid,text)'),
          pg_catalog.to_regprocedure('public.set_payroll_status_atomic(uuid,text)'),
          pg_catalog.to_regprocedure('public.audit_advance_request_change()'),
          pg_catalog.to_regprocedure('public.notify_advance_request_event()'),
          pg_catalog.to_regprocedure('public.rls_auto_enable()')
        ]) AS allowed(function_oid) WHERE allowed.function_oid = p.oid
      )
  ) THEN
    RAISE EXCEPTION 'Unexpected callable SECURITY DEFINER function: review before deployment';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_class c
    JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'storage' AND c.relname = 'objects'
      AND c.relkind IN ('r','p') AND c.relrowsecurity) THEN
    RAISE EXCEPTION 'Expected RLS-enabled storage.objects missing';
  END IF;

  -- Hosted storage.objects is owned by supabase_storage_admin, not the
  -- migration executor. Its four existing receipt policies already call
  -- is_founder(). Require their *exact* reviewed definitions, and a private
  -- receipts bucket, before guarding that helper below. This is a one-time
  -- snapshot, NOT a restrictive storage policy: later storage policy/bucket
  -- changes must be re-audited and can otherwise bypass this protection.
  LOCK TABLE storage.objects, storage.buckets IN SHARE MODE;
  IF EXISTS (SELECT 1 FROM storage.buckets WHERE public IS DISTINCT FROM false)
    OR NOT EXISTS (SELECT 1 FROM storage.buckets WHERE id = 'receipts' AND public IS FALSE) THEN
    RAISE EXCEPTION 'Unexpected public bucket or missing private receipts bucket';
  END IF;
  PERFORM pg_catalog.set_config('search_path', '', true);
  IF (SELECT pg_catalog.count(*) FROM pg_catalog.pg_policy
      WHERE polrelid = 'storage.objects'::pg_catalog.regclass) <> 4
    OR (SELECT pg_catalog.count(*) FROM pg_catalog.pg_policy p
      WHERE p.polrelid = 'storage.objects'::pg_catalog.regclass
        AND p.polpermissive AND p.polroles = ARRAY['authenticated'::pg_catalog.regrole::pg_catalog.oid]
        AND ((p.polname = 'Founders can read expense receipts' AND p.polcmd = 'r')
          OR (p.polname = 'Founders can update expense receipts' AND p.polcmd = 'w')
          OR (p.polname = 'Founders can delete expense receipts' AND p.polcmd = 'd'))
        AND pg_catalog.pg_get_expr(p.polqual, p.polrelid) = $predicate$((bucket_id = 'receipts'::text) AND public.is_founder())$predicate$
        AND p.polwithcheck IS NULL) <> 3
    OR (SELECT pg_catalog.count(*) FROM pg_catalog.pg_policy p
      WHERE p.polrelid = 'storage.objects'::pg_catalog.regclass
        AND p.polpermissive AND p.polroles = ARRAY['authenticated'::pg_catalog.regrole::pg_catalog.oid]
        AND p.polname = 'Founders can upload expense receipts' AND p.polcmd = 'a'
        AND p.polqual IS NULL
        AND pg_catalog.pg_get_expr(p.polwithcheck, p.polrelid) = $predicate$((bucket_id = 'receipts'::text) AND public.is_founder())$predicate$) <> 1 THEN
    RAISE EXCEPTION 'Storage policies differ from the reviewed receipt-only policies';
  END IF;
END $$;

-- These helpers are used inside the currently audited privileged business
-- functions, which bypass table RLS. Evaluate assurance before role/site access.
-- Keep the return values non-null: older functions use IF NOT is_founder().
-- Every other callable definer function still requires an independent audit.
CREATE OR REPLACE FUNCTION public.is_founder()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT public.session_assurance_satisfied() IS TRUE AND EXISTS (
    SELECT 1 FROM public.users WHERE id = auth.uid() AND role = 'founder'
  );
$$;
CREATE OR REPLACE FUNCTION public.is_supervisor_assigned(proj_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT public.session_assurance_satisfied() IS TRUE AND EXISTS (
    SELECT 1 FROM public.project_supervisors WHERE supervisor_id = auth.uid() AND project_id = proj_id
  );
$$;

DROP POLICY IF EXISTS mfa_session_required ON public.advance_requests;
CREATE POLICY mfa_session_required ON public.advance_requests AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT public.session_assurance_satisfied()))
  WITH CHECK ((SELECT public.session_assurance_satisfied()));

DROP POLICY IF EXISTS mfa_session_required ON public.advances;
CREATE POLICY mfa_session_required ON public.advances AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT public.session_assurance_satisfied()))
  WITH CHECK ((SELECT public.session_assurance_satisfied()));

DROP POLICY IF EXISTS mfa_session_required ON public.attendance;
CREATE POLICY mfa_session_required ON public.attendance AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT public.session_assurance_satisfied()))
  WITH CHECK ((SELECT public.session_assurance_satisfied()));

DROP POLICY IF EXISTS mfa_session_required ON public.audit_log;
CREATE POLICY mfa_session_required ON public.audit_log AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT public.session_assurance_satisfied()))
  WITH CHECK ((SELECT public.session_assurance_satisfied()));

DROP POLICY IF EXISTS mfa_session_required ON public.clients;
CREATE POLICY mfa_session_required ON public.clients AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT public.session_assurance_satisfied()))
  WITH CHECK ((SELECT public.session_assurance_satisfied()));

DROP POLICY IF EXISTS mfa_session_required ON public.email_logs;
CREATE POLICY mfa_session_required ON public.email_logs AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT public.session_assurance_satisfied()))
  WITH CHECK ((SELECT public.session_assurance_satisfied()));

DROP POLICY IF EXISTS mfa_session_required ON public.email_templates;
CREATE POLICY mfa_session_required ON public.email_templates AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT public.session_assurance_satisfied()))
  WITH CHECK ((SELECT public.session_assurance_satisfied()));

DROP POLICY IF EXISTS mfa_session_required ON public.expenses;
CREATE POLICY mfa_session_required ON public.expenses AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT public.session_assurance_satisfied()))
  WITH CHECK ((SELECT public.session_assurance_satisfied()));

DROP POLICY IF EXISTS mfa_session_required ON public.invoices;
CREATE POLICY mfa_session_required ON public.invoices AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT public.session_assurance_satisfied()))
  WITH CHECK ((SELECT public.session_assurance_satisfied()));

DROP POLICY IF EXISTS mfa_session_required ON public.payroll;
CREATE POLICY mfa_session_required ON public.payroll AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT public.session_assurance_satisfied()))
  WITH CHECK ((SELECT public.session_assurance_satisfied()));

DROP POLICY IF EXISTS mfa_session_required ON public.project_supervisors;
CREATE POLICY mfa_session_required ON public.project_supervisors AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT public.session_assurance_satisfied()))
  WITH CHECK ((SELECT public.session_assurance_satisfied()));

DROP POLICY IF EXISTS mfa_session_required ON public.projects;
CREATE POLICY mfa_session_required ON public.projects AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT public.session_assurance_satisfied()))
  WITH CHECK ((SELECT public.session_assurance_satisfied()));

DROP POLICY IF EXISTS mfa_session_required ON public.reminder_dispatches;
CREATE POLICY mfa_session_required ON public.reminder_dispatches AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT public.session_assurance_satisfied()))
  WITH CHECK ((SELECT public.session_assurance_satisfied()));

DROP POLICY IF EXISTS mfa_session_required ON public.sms_logs;
CREATE POLICY mfa_session_required ON public.sms_logs AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT public.session_assurance_satisfied()))
  WITH CHECK ((SELECT public.session_assurance_satisfied()));

DROP POLICY IF EXISTS mfa_session_required ON public.tools;
CREATE POLICY mfa_session_required ON public.tools AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT public.session_assurance_satisfied()))
  WITH CHECK ((SELECT public.session_assurance_satisfied()));

DROP POLICY IF EXISTS mfa_session_required ON public.user_notifications;
CREATE POLICY mfa_session_required ON public.user_notifications AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT public.session_assurance_satisfied()))
  WITH CHECK ((SELECT public.session_assurance_satisfied()));

DROP POLICY IF EXISTS mfa_session_required ON public.vendor_memory;
CREATE POLICY mfa_session_required ON public.vendor_memory AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT public.session_assurance_satisfied()))
  WITH CHECK ((SELECT public.session_assurance_satisfied()));

DROP POLICY IF EXISTS mfa_session_required ON public.workers;
CREATE POLICY mfa_session_required ON public.workers AS RESTRICTIVE FOR ALL TO authenticated
  USING ((SELECT public.session_assurance_satisfied()))
  WITH CHECK ((SELECT public.session_assurance_satisfied()));

-- Only the signed-in user's own profile can be read at aal1 while a verified
-- factor awaits challenge. It does not grant profile access: existing permissive
-- policies still apply. Never allow writes through the bootstrap exception.
-- Role helpers below become false until MFA is complete. Explicitly permit a
-- caller to read their own profile for bootstrap; the restrictive policy below
-- still limits all other profile reads and writes. This is no broader than the
-- existing Founder and Supervisor own-profile access.
DROP POLICY IF EXISTS mfa_profile_bootstrap ON public.users;
CREATE POLICY mfa_profile_bootstrap ON public.users FOR SELECT TO authenticated
  USING (id = (SELECT auth.uid()));

DROP POLICY IF EXISTS mfa_profile_read ON public.users;
CREATE POLICY mfa_profile_read ON public.users AS RESTRICTIVE FOR SELECT TO authenticated
  USING (
    ((id = (SELECT auth.uid())) AND (SELECT auth.jwt()->>'aal') IN ('aal1', 'aal2'))
    OR (SELECT public.session_assurance_satisfied())
  );
DROP POLICY IF EXISTS mfa_profile_insert ON public.users;
CREATE POLICY mfa_profile_insert ON public.users AS RESTRICTIVE FOR INSERT TO authenticated
  WITH CHECK ((SELECT public.session_assurance_satisfied()));
DROP POLICY IF EXISTS mfa_profile_update ON public.users;
CREATE POLICY mfa_profile_update ON public.users AS RESTRICTIVE FOR UPDATE TO authenticated
  USING ((SELECT public.session_assurance_satisfied()))
  WITH CHECK ((SELECT public.session_assurance_satisfied()));
DROP POLICY IF EXISTS mfa_profile_delete ON public.users;
CREATE POLICY mfa_profile_delete ON public.users AS RESTRICTIVE FOR DELETE TO authenticated
  USING ((SELECT public.session_assurance_satisfied()));

-- Storage access is gated by the verified existing receipt policies calling
-- the guarded is_founder() helper. No storage.objects policy is created here.


-- @@ source: 20261105000002_expense_breakdown.sql

-- Optional receipt breakdown, stored with the expense in the same row. The
-- authoritative expense amount remains expenses.amount; items are descriptive
-- and are never summed into the ledger a second time. Existing rows remain
-- unchanged. No policies, grants or storage buckets are modified.
CREATE OR REPLACE FUNCTION public.expense_items_valid(items jsonb)
RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
  SELECT CASE
    WHEN items IS NULL THEN true
    WHEN pg_catalog.jsonb_typeof(items) IS DISTINCT FROM 'array' THEN false
    WHEN pg_catalog.jsonb_array_length(items) > 100 THEN false
    ELSE NOT EXISTS (
      SELECT 1 FROM pg_catalog.jsonb_array_elements(items) AS entry(item)
      WHERE pg_catalog.jsonb_typeof(item) IS DISTINCT FROM 'object'
        OR pg_catalog.jsonb_typeof(item->'name') IS DISTINCT FROM 'string'
        OR pg_catalog.length(pg_catalog.btrim(item->>'name')) NOT BETWEEN 1 AND 160
        OR CASE WHEN item->'quantity' IS NULL OR item->'quantity' = 'null'::jsonb THEN false
          ELSE pg_catalog.jsonb_typeof(item->'quantity') IS DISTINCT FROM 'string'
            OR pg_catalog.length(item->>'quantity') > 60 END
        OR CASE WHEN item->'amount' IS NULL OR item->'amount' = 'null'::jsonb THEN false
          WHEN pg_catalog.jsonb_typeof(item->'amount') IS DISTINCT FROM 'number' THEN true
          ELSE (item->>'amount')::numeric < 0 OR (item->>'amount')::numeric > 9999999999.99
            OR (item->>'amount')::numeric <> pg_catalog.round((item->>'amount')::numeric, 2) END
    )
  END;
$$;

ALTER TABLE public.expenses ADD COLUMN IF NOT EXISTS details text;
ALTER TABLE public.expenses ADD COLUMN IF NOT EXISTS line_items jsonb;
ALTER TABLE public.expenses DROP CONSTRAINT IF EXISTS expense_line_items_valid;
ALTER TABLE public.expenses ADD CONSTRAINT expense_line_items_valid CHECK (public.expense_items_valid(line_items));
ALTER TABLE public.expenses DROP CONSTRAINT IF EXISTS expense_details_length;
ALTER TABLE public.expenses ADD CONSTRAINT expense_details_length CHECK (details IS NULL OR pg_catalog.length(details) <= 5000);

-- A monotonic revision lets the new edit form fail closed instead of silently
-- overwriting an expense changed in another session, including old-client edits.
ALTER TABLE public.expenses ADD COLUMN IF NOT EXISTS revision bigint NOT NULL DEFAULT 0;
CREATE OR REPLACE FUNCTION public.bump_expense_revision()
RETURNS trigger LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
  NEW.revision := OLD.revision + 1;
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS bump_expense_revision ON public.expenses;
CREATE TRIGGER bump_expense_revision BEFORE UPDATE ON public.expenses
FOR EACH ROW EXECUTE FUNCTION public.bump_expense_revision();


-- @@ source: 20261106000000_expense_drafts.sql

-- One private, explicitly saved expense draft per Founder. Drafts are never
-- included in expenses or any financial total. No existing policy is changed.
CREATE TABLE public.expense_drafts (
  owner_id uuid PRIMARY KEY REFERENCES public.users(id) ON DELETE CASCADE,
  draft_id uuid NOT NULL UNIQUE,
  revision integer NOT NULL DEFAULT 1 CHECK (revision > 0),
  payload jsonb NOT NULL CHECK (pg_catalog.jsonb_typeof(payload) = 'object' AND pg_catalog.octet_length(payload::text) <= 100000),
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.expense_drafts ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.expense_drafts FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.expense_drafts TO authenticated;
GRANT ALL ON public.expense_drafts TO service_role;
CREATE POLICY "Founders manage their own expense draft" ON public.expense_drafts
  FOR ALL TO authenticated
  USING (owner_id = (SELECT auth.uid()) AND (SELECT public.is_founder()))
  WITH CHECK (owner_id = (SELECT auth.uid()) AND (SELECT public.is_founder()));
CREATE POLICY "mfa_session_required" ON public.expense_drafts AS RESTRICTIVE
  FOR ALL TO authenticated
  USING ((SELECT public.session_assurance_satisfied()))
  WITH CHECK ((SELECT public.session_assurance_satisfied()));


-- @@ source: 20261106000001_sms_template.sql

-- One firm-wide SMS template. This adds no changes to existing tables or sending settings.
CREATE TABLE public.sms_template_settings (
  singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton),
  message_template text NOT NULL CHECK (char_length(message_template) BETWEEN 1 AND 1000),
  revision integer NOT NULL DEFAULT 1 CHECK (revision > 0),
  updated_by uuid REFERENCES public.users(id),
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.sms_template_settings ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.sms_template_settings FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON public.sms_template_settings TO authenticated;
GRANT ALL ON public.sms_template_settings TO service_role;
CREATE POLICY "Founders manage SMS template" ON public.sms_template_settings
  FOR ALL TO authenticated USING ((SELECT public.is_founder()))
  WITH CHECK ((SELECT public.is_founder()));
CREATE POLICY "mfa_session_required" ON public.sms_template_settings AS RESTRICTIVE
  FOR ALL TO authenticated USING ((SELECT public.session_assurance_satisfied()))
  WITH CHECK ((SELECT public.session_assurance_satisfied()));


-- @@ source: 20261106000002_project_photos.sql

-- Isolated private storage. No existing project columns or storage policies change.
-- Only trusted server routes can access the metadata or the bucket; they verify
-- the caller's session assurance and visible project before using service_role.
-- Fail closed if a new broad Storage policy could expose this private bucket.
-- The reviewed existing policies are receipt-only; no new policy is installed.
DO $$
BEGIN
  LOCK TABLE storage.objects, storage.buckets IN SHARE MODE;
  PERFORM pg_catalog.set_config('search_path', '', true);
  IF (SELECT pg_catalog.count(*) FROM pg_catalog.pg_policy WHERE polrelid = 'storage.objects'::pg_catalog.regclass) <> 4
    OR (SELECT pg_catalog.count(*) FROM pg_catalog.pg_policy p
      WHERE p.polrelid = 'storage.objects'::pg_catalog.regclass
        AND p.polpermissive AND p.polroles = ARRAY['authenticated'::pg_catalog.regrole::pg_catalog.oid]
        AND ((p.polname = 'Founders can read expense receipts' AND p.polcmd = 'r')
          OR (p.polname = 'Founders can update expense receipts' AND p.polcmd = 'w')
          OR (p.polname = 'Founders can delete expense receipts' AND p.polcmd = 'd'))
        AND pg_catalog.pg_get_expr(p.polqual, p.polrelid) = $predicate$((bucket_id = 'receipts'::text) AND public.is_founder())$predicate$
        AND p.polwithcheck IS NULL) <> 3
    OR (SELECT pg_catalog.count(*) FROM pg_catalog.pg_policy p
      WHERE p.polrelid = 'storage.objects'::pg_catalog.regclass
        AND p.polpermissive AND p.polroles = ARRAY['authenticated'::pg_catalog.regrole::pg_catalog.oid]
        AND p.polname = 'Founders can upload expense receipts' AND p.polcmd = 'a'
        AND p.polqual IS NULL
        AND pg_catalog.pg_get_expr(p.polwithcheck, p.polrelid) = $predicate$((bucket_id = 'receipts'::text) AND public.is_founder())$predicate$) <> 1 THEN
    RAISE EXCEPTION 'Storage policies differ from the reviewed receipt-only policies';
  END IF;
END $$;

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('project-photos', 'project-photos', false, 3145728, ARRAY['image/jpeg','image/png','image/webp']);

CREATE TABLE public.project_photos (
  project_id uuid PRIMARY KEY REFERENCES public.projects(id) ON DELETE CASCADE,
  object_path text NOT NULL UNIQUE,
  version uuid NOT NULL DEFAULT gen_random_uuid(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.project_photos ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.project_photos FROM PUBLIC, anon, authenticated;
GRANT ALL ON public.project_photos TO service_role;


-- @@ source: 20261106000003_reminder_settings_foundation.sql

-- Safe foundation only: automatic sending cannot be switched on until a later,
-- separately reviewed migration removes the temporary rollout constraint.
CREATE TABLE public.reminder_settings (
  singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton),
  master_enabled boolean NOT NULL DEFAULT false,
  email_enabled boolean NOT NULL DEFAULT false,
  sms_enabled boolean NOT NULL DEFAULT false,
  revision integer NOT NULL DEFAULT 1 CHECK (revision > 0),
  updated_at timestamptz NOT NULL DEFAULT now(),
  updated_by uuid REFERENCES public.users(id),
  CONSTRAINT reminder_settings_rollout_locked CHECK (master_enabled = false)
);

INSERT INTO public.reminder_settings (singleton) VALUES (true);
ALTER TABLE public.reminder_settings ENABLE ROW LEVEL SECURITY;
-- Supabase projects may have broad default grants: explicitly remove them.
REVOKE ALL ON public.reminder_settings FROM PUBLIC, anon, authenticated;
GRANT SELECT, UPDATE ON public.reminder_settings TO authenticated;
GRANT SELECT, UPDATE ON public.reminder_settings TO service_role;
CREATE POLICY "Founders manage reminder settings" ON public.reminder_settings
  FOR ALL TO authenticated USING ((SELECT public.is_founder()))
  WITH CHECK ((SELECT public.is_founder()));
CREATE POLICY "mfa_session_required" ON public.reminder_settings AS RESTRICTIVE
  FOR ALL TO authenticated USING ((SELECT public.session_assurance_satisfied()))
  WITH CHECK ((SELECT public.session_assurance_satisfied()));

-- Revisions and change timestamps are server-controlled even for direct RLS
-- clients. The API uses revision in its UPDATE predicate to reject stale tabs.
CREATE FUNCTION public.stamp_reminder_settings() RETURNS trigger
LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
  NEW.singleton := OLD.singleton;
  NEW.revision := OLD.revision + 1;
  NEW.updated_at := now();
  NEW.updated_by := auth.uid();
  RETURN NEW;
END;
$$;
CREATE TRIGGER reminder_settings_stamp BEFORE UPDATE ON public.reminder_settings
  FOR EACH ROW EXECUTE FUNCTION public.stamp_reminder_settings();
REVOKE ALL ON FUNCTION public.stamp_reminder_settings() FROM PUBLIC, anon, authenticated;


-- @@ source: 20261107000000_team_update_repair.sql

-- Targeted repair for installations missing the guarded team-profile update.
-- The deletion RPC is intentionally NOT installed by this repair: later schema
-- additions need a fresh deletion dependency review. No existing rows are changed.
-- Serialize profile mutations and protect the last Founder, even for old
-- service-role clients using direct UPDATE/DELETE. Profile deletion and its
-- database cleanup are atomic; Supabase Auth removal remains a separate call.
CREATE SCHEMA IF NOT EXISTS app_private;
REVOKE ALL ON SCHEMA app_private FROM PUBLIC, anon, authenticated, service_role;
CREATE TABLE IF NOT EXISTS app_private.founder_guard (
  singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton),
  revision bigint NOT NULL DEFAULT 0
);
INSERT INTO app_private.founder_guard (singleton) VALUES (true) ON CONFLICT DO NOTHING;
REVOKE ALL ON app_private.founder_guard FROM PUBLIC, anon, authenticated, service_role;

-- Updating rather than merely locking the row also makes a concurrent stale
-- REPEATABLE READ transaction fail with serialization_failure rather than
-- letting it use a snapshot from before the previous change.
CREATE OR REPLACE FUNCTION app_private.lock_founder_guard()
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  UPDATE app_private.founder_guard SET revision = revision + 1 WHERE singleton = true;
  IF NOT FOUND THEN RAISE EXCEPTION 'Founder guard is unavailable.' USING ERRCODE = '55000'; END IF;
END;
$$;

CREATE OR REPLACE FUNCTION app_private.lock_user_mutations()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  PERFORM app_private.lock_founder_guard();
  RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION app_private.check_founder_after_update()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF EXISTS (SELECT 1 FROM old_user_rows WHERE role = 'founder') AND
     NOT EXISTS (SELECT 1 FROM public.users WHERE role = 'founder') THEN
    RAISE EXCEPTION 'Cannot remove the last Founder account.' USING ERRCODE = '23514';
  END IF;
  RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION app_private.check_founder_after_delete()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF EXISTS (SELECT 1 FROM deleted_user_rows WHERE role = 'founder') AND
     NOT EXISTS (SELECT 1 FROM public.users WHERE role = 'founder') THEN
    RAISE EXCEPTION 'Cannot remove the last Founder account.' USING ERRCODE = '23514';
  END IF;
  RETURN NULL;
END;
$$;

CREATE OR REPLACE FUNCTION app_private.prevent_user_truncate()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  RAISE EXCEPTION 'User profiles cannot be truncated.' USING ERRCODE = '23514';
END;
$$;

DROP TRIGGER IF EXISTS lock_user_mutations ON public.users;
CREATE TRIGGER lock_user_mutations BEFORE UPDATE OR DELETE ON public.users
FOR EACH STATEMENT EXECUTE FUNCTION app_private.lock_user_mutations();
DROP TRIGGER IF EXISTS check_founder_after_update ON public.users;
CREATE TRIGGER check_founder_after_update AFTER UPDATE ON public.users
REFERENCING OLD TABLE AS old_user_rows FOR EACH STATEMENT EXECUTE FUNCTION app_private.check_founder_after_update();
DROP TRIGGER IF EXISTS check_founder_after_delete ON public.users;
CREATE TRIGGER check_founder_after_delete AFTER DELETE ON public.users
REFERENCING OLD TABLE AS deleted_user_rows FOR EACH STATEMENT EXECUTE FUNCTION app_private.check_founder_after_delete();
DROP TRIGGER IF EXISTS prevent_user_truncate ON public.users;
CREATE TRIGGER prevent_user_truncate BEFORE TRUNCATE ON public.users
FOR EACH STATEMENT EXECUTE FUNCTION app_private.prevent_user_truncate();

-- Only the server-side service role may invoke these; the server authenticates
-- the caller and passes its user ID, which is re-checked under the guard.
CREATE OR REPLACE FUNCTION public.update_team_profile_guarded(p_actor uuid, p_target uuid, p_name text, p_role text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE v_target public.users%ROWTYPE; v_updated public.users%ROWTYPE;
BEGIN
  PERFORM app_private.lock_founder_guard();
  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id = p_actor AND role = 'founder') THEN
    RAISE EXCEPTION 'Founder access is required.' USING ERRCODE = '42501';
  END IF;
  IF p_target = p_actor AND p_role IS DISTINCT FROM 'founder' THEN
    RAISE EXCEPTION 'You cannot demote your own Founder account.' USING ERRCODE = '22023';
  END IF;
  IF p_name IS NULL OR length(btrim(p_name)) < 2 OR p_role IS NULL OR p_role NOT IN ('founder', 'supervisor') THEN
    RAISE EXCEPTION 'Invalid team profile.' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO v_target FROM public.users WHERE id = p_target FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Team account not found.' USING ERRCODE = 'P0002'; END IF;
  UPDATE public.users SET name = btrim(p_name), role = p_role WHERE id = p_target RETURNING * INTO v_updated;
  RETURN to_jsonb(v_updated);
END;
$$;


REVOKE ALL ON FUNCTION public.update_team_profile_guarded(uuid, uuid, text, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.update_team_profile_guarded(uuid, uuid, text, text) TO service_role;


-- @@ source: 20261107000001_atomic_supervisor_assignments.sql

-- Project assignments are replaced in one transaction, not a delete followed
-- by a separate insert. Caller authorization is verified by the server and
-- again under the same team-profile guard used by profile changes.
CREATE OR REPLACE FUNCTION public.replace_supervisor_projects_guarded(
  p_actor uuid, p_target uuid, p_projects uuid[]
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE v_projects uuid[];
BEGIN
  PERFORM app_private.lock_founder_guard();
  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id=p_actor AND role='founder') THEN
    RAISE EXCEPTION 'Founder access is required.' USING ERRCODE='42501';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id=p_target AND role='supervisor' FOR UPDATE) THEN
    RAISE EXCEPTION 'Supervisor account not found.' USING ERRCODE='22023';
  END IF;
  IF p_projects IS NULL OR cardinality(p_projects)>1000 OR array_position(p_projects, NULL) IS NOT NULL THEN
    RAISE EXCEPTION 'Invalid project list.' USING ERRCODE='22023';
  END IF;
  SELECT coalesce(array_agg(DISTINCT p ORDER BY p), ARRAY[]::uuid[]) INTO v_projects FROM unnest(p_projects) p;
  -- Prevent project deletion between validation and insertion.
  PERFORM id FROM public.projects WHERE id=ANY(v_projects) ORDER BY id FOR KEY SHARE;
  IF (SELECT count(*) FROM public.projects WHERE id=ANY(v_projects)) <> cardinality(v_projects) THEN
    RAISE EXCEPTION 'One or more projects are unavailable.' USING ERRCODE='22023';
  END IF;
  DELETE FROM public.project_supervisors WHERE supervisor_id=p_target AND NOT (project_id=ANY(v_projects));
  INSERT INTO public.project_supervisors (project_id, supervisor_id)
    SELECT p, p_target FROM unnest(v_projects) p ON CONFLICT (project_id,supervisor_id) DO NOTHING;
  RETURN jsonb_build_object('project_count',cardinality(v_projects));
END;
$$;
REVOKE ALL ON FUNCTION public.replace_supervisor_projects_guarded(uuid,uuid,uuid[]) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.replace_supervisor_projects_guarded(uuid,uuid,uuid[]) TO service_role;


-- @@ source: 20261107000002_project_worker_lists.sql

-- Explicit current project membership. No historic attendance is inferred.
CREATE TABLE public.project_worker_assignments (
  project_id uuid NOT NULL REFERENCES public.projects(id) ON DELETE CASCADE,
  worker_id uuid NOT NULL REFERENCES public.workers(id) ON DELETE RESTRICT,
  active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  updated_by uuid REFERENCES public.users(id) ON DELETE SET NULL,
  PRIMARY KEY(project_id,worker_id)
);
ALTER TABLE public.project_worker_assignments ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.project_worker_assignments FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.project_worker_assignments TO authenticated;
GRANT ALL ON public.project_worker_assignments TO service_role;
CREATE POLICY "Project members can view worker assignments" ON public.project_worker_assignments
  FOR SELECT TO authenticated USING ((SELECT public.is_founder()) OR public.is_supervisor_assigned(project_id));
CREATE POLICY "mfa_session_required" ON public.project_worker_assignments AS RESTRICTIVE
  FOR SELECT TO authenticated USING ((SELECT public.session_assurance_satisfied()));

-- These rows make a retry of the exact same registration request safe. They are
-- private to service-role functions and contain no names, pay or contact details.
CREATE TABLE app_private.project_worker_create_requests (
  request_id uuid PRIMARY KEY,
  actor_id uuid REFERENCES public.users(id) ON DELETE SET NULL,
  project_id uuid REFERENCES public.projects(id) ON DELETE CASCADE,
  worker_id uuid NOT NULL REFERENCES public.workers(id) ON DELETE RESTRICT,
  fingerprint text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
REVOKE ALL ON app_private.project_worker_create_requests FROM PUBLIC, anon, authenticated, service_role;

-- All functions below are server-only: the API checks verified Auth + MFA and
-- passes that identity; the database independently rechecks and locks scope.
CREATE FUNCTION app_private.lock_project_worker_access(p_actor uuid, p_project uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE v_role text;
BEGIN
  SELECT role INTO v_role FROM public.users WHERE id=p_actor FOR SHARE;
  IF v_role IS NULL OR v_role NOT IN ('founder','supervisor') THEN
    RAISE EXCEPTION 'Project access required' USING ERRCODE='42501';
  END IF;
  PERFORM id FROM public.projects WHERE id=p_project FOR KEY SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Project not found' USING ERRCODE='22023'; END IF;
  IF v_role='supervisor' THEN
    PERFORM 1 FROM public.project_supervisors WHERE supervisor_id=p_actor AND project_id=p_project FOR KEY SHARE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Project access required' USING ERRCODE='42501'; END IF;
  END IF;
END;
$$;
REVOKE ALL ON FUNCTION app_private.lock_project_worker_access(uuid,uuid) FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION public.set_project_worker_guarded(p_actor uuid,p_project uuid,p_worker uuid,p_active boolean)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE v_worker_active boolean;
BEGIN
  PERFORM app_private.lock_project_worker_access(p_actor,p_project);
  IF p_active IS NULL THEN RAISE EXCEPTION 'Invalid assignment' USING ERRCODE='22023'; END IF;
  SELECT active INTO v_worker_active FROM public.workers WHERE id=p_worker FOR SHARE;
  IF NOT FOUND OR (p_active AND v_worker_active IS NOT TRUE) THEN RAISE EXCEPTION 'Worker unavailable' USING ERRCODE='22023'; END IF;
  IF p_active THEN
    INSERT INTO public.project_worker_assignments(project_id,worker_id,active,updated_by)
      VALUES(p_project,p_worker,true,p_actor)
      ON CONFLICT (project_id,worker_id) DO UPDATE SET active=true,updated_at=now(),updated_by=p_actor;
  ELSE
    UPDATE public.project_worker_assignments SET active=false,updated_at=now(),updated_by=p_actor
      WHERE project_id=p_project AND worker_id=p_worker AND active=true;
  END IF;
  RETURN jsonb_build_object('worker_id',p_worker,'active',p_active);
END;
$$;
REVOKE ALL ON FUNCTION public.set_project_worker_guarded(uuid,uuid,uuid,boolean) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.set_project_worker_guarded(uuid,uuid,uuid,boolean) TO service_role;

CREATE FUNCTION public.create_project_worker_guarded(
  p_actor uuid,p_project uuid,p_request uuid,p_name text,p_position text,p_contact text,p_rate numeric,p_rate_type text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE v_previous app_private.project_worker_create_requests%ROWTYPE; v_fingerprint text;
BEGIN
  PERFORM app_private.lock_project_worker_access(p_actor,p_project);
  IF p_request IS NULL OR p_name IS NULL OR length(btrim(p_name)) NOT BETWEEN 2 AND 120
    OR p_position IS NULL OR length(btrim(p_position)) NOT BETWEEN 1 AND 120
    OR p_contact IS NULL OR length(btrim(p_contact)) > 100
    OR p_rate IS NULL OR p_rate < 0 OR p_rate > 99999999.99 OR p_rate <> trunc(p_rate,2)
    OR p_rate_type NOT IN ('daily','hourly') OR p_rate_type IS NULL THEN
    RAISE EXCEPTION 'Invalid worker details' USING ERRCODE='22023';
  END IF;
  v_fingerprint := md5(jsonb_build_array(btrim(p_name),btrim(p_position),btrim(p_contact),p_rate,p_rate_type)::text);
  PERFORM pg_advisory_xact_lock(hashtextextended('project-worker:' || p_request::text,0));
  SELECT * INTO v_previous FROM app_private.project_worker_create_requests WHERE request_id=p_request;
  IF FOUND THEN
    IF v_previous.actor_id IS DISTINCT FROM p_actor OR v_previous.project_id IS DISTINCT FROM p_project OR v_previous.fingerprint IS DISTINCT FROM v_fingerprint THEN
      RAISE EXCEPTION 'Registration request does not match' USING ERRCODE='22023';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM public.project_worker_assignments WHERE project_id=p_project AND worker_id=v_previous.worker_id AND active=true) THEN
      RAISE EXCEPTION 'Registration already completed; check project team' USING ERRCODE='22023';
    END IF;
    RETURN jsonb_build_object('worker_id',v_previous.worker_id,'replayed',true);
  END IF;
  -- A collision never updates an existing worker or their pay.
  INSERT INTO public.workers(id,name,position,contact_number,pay_rate,pay_rate_type,active)
    VALUES(p_request,btrim(p_name),btrim(p_position),COALESCE(NULLIF(btrim(p_contact),''),'—'),p_rate,p_rate_type,true);
  INSERT INTO public.project_worker_assignments(project_id,worker_id,active,updated_by)
    VALUES(p_project,p_request,true,p_actor);
  INSERT INTO app_private.project_worker_create_requests(request_id,actor_id,project_id,worker_id,fingerprint)
    VALUES(p_request,p_actor,p_project,p_request,v_fingerprint);
  RETURN jsonb_build_object('worker_id',p_request,'replayed',false);
END;
$$;
REVOKE ALL ON FUNCTION public.create_project_worker_guarded(uuid,uuid,uuid,text,text,text,numeric,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_project_worker_guarded(uuid,uuid,uuid,text,text,text,numeric,text) TO service_role;


-- @@ source: 20261107000003_guarded_team_removal.sql

-- This guard preserves attribution and historical records. It removes only an
-- unreferenced profile; project assignments and personal notifications are
-- explicitly allowed to cascade. Auth removal remains a separate API call.
CREATE OR REPLACE FUNCTION public.delete_team_profile_guarded(p_actor uuid, p_target uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  v_target public.users%ROWTYPE;
  v_actor_email text;
  v_ref record;
  v_referenced boolean;
BEGIN
  -- Each reference check must see commits that completed while waiting for the
  -- target row lock. Fail closed under stale transaction snapshots.
  IF current_setting('transaction_isolation') <> 'read committed' THEN
    RAISE EXCEPTION 'TEAM_REMOVAL_REQUIRES_READ_COMMITTED' USING ERRCODE = 'P1002';
  END IF;
  PERFORM app_private.lock_founder_guard();
  SELECT email INTO v_actor_email FROM public.users WHERE id = p_actor AND role = 'founder';
  IF NOT FOUND THEN RAISE EXCEPTION 'Founder access is required.' USING ERRCODE = '42501'; END IF;
  IF p_target IS NULL OR p_target = p_actor THEN RAISE EXCEPTION 'You cannot remove your own account.' USING ERRCODE = '22023'; END IF;
  SELECT * INTO v_target FROM public.users WHERE id = p_target FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Team account not found.' USING ERRCODE = 'P0002'; END IF;
  IF v_target.role = 'founder' AND (SELECT count(*) FROM public.users WHERE role = 'founder') <= 1 THEN
    RAISE EXCEPTION 'Cannot remove the last Founder account.' USING ERRCODE = '23514';
  END IF;
  -- Later custom triggers could have side effects beyond FK cascades.
  IF EXISTS (
    SELECT 1 FROM pg_trigger t
    WHERE NOT t.tgisinternal AND t.tgenabled <> 'D'
      AND t.tgrelid IN ('public.users'::regclass, 'public.project_supervisors'::regclass, 'public.user_notifications'::regclass)
      AND NOT (t.tgrelid = 'public.users'::regclass AND t.tgname IN ('lock_user_mutations', 'check_founder_after_update', 'check_founder_after_delete', 'prevent_user_truncate'))
  ) THEN RAISE EXCEPTION 'TEAM_REMOVAL_SCHEMA_REVIEW_REQUIRED' USING ERRCODE = 'P1002'; END IF;

  -- Enumerate *all* referencing foreign keys, including ones added later. A
  -- target row lock makes concurrent FK insertions wait until this transaction
  -- finishes. Unknown composite relationships fail closed rather than being
  -- accidentally cascaded or detached.
  FOR v_ref IN
    SELECT n.nspname, t.relname, c.conkey, c.confdeltype,
           a.attname AS column_name
    FROM pg_constraint c JOIN pg_class t ON t.oid = c.conrelid
    JOIN pg_namespace n ON n.oid = t.relnamespace
    LEFT JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = c.conkey[1]
    WHERE c.contype = 'f' AND c.confrelid = 'public.users'::regclass
  LOOP
    IF array_length(v_ref.conkey, 1) IS DISTINCT FROM 1 OR v_ref.column_name IS NULL THEN
      RAISE EXCEPTION 'TEAM_REMOVAL_SCHEMA_REVIEW_REQUIRED' USING ERRCODE = 'P1002';
    END IF;
    IF v_ref.nspname = 'public' AND v_ref.confdeltype = 'c' AND
      ((v_ref.relname = 'project_supervisors' AND v_ref.column_name = 'supervisor_id') OR
       (v_ref.relname = 'user_notifications' AND v_ref.column_name = 'recipient_id')) THEN
      -- Do not allow a later schema addition to turn these intentional
      -- cascades into indirect deletion or mutation of other records.
      IF EXISTS (SELECT 1 FROM pg_constraint child WHERE child.contype = 'f' AND child.confrelid = format('%I.%I', v_ref.nspname, v_ref.relname)::regclass) THEN
        RAISE EXCEPTION 'TEAM_REMOVAL_SCHEMA_REVIEW_REQUIRED' USING ERRCODE = 'P1002';
      END IF;
      CONTINUE;
    END IF;
    EXECUTE format('SELECT EXISTS (SELECT 1 FROM %I.%I WHERE %I = $1)', v_ref.nspname, v_ref.relname, v_ref.column_name)
      INTO v_referenced USING p_target;
    IF v_referenced THEN RAISE EXCEPTION 'TEAM_ACCOUNT_HAS_LINKED_RECORDS' USING ERRCODE = 'P1001'; END IF;
  END LOOP;

  DELETE FROM public.users WHERE id = p_target;
  INSERT INTO public.audit_log (actor_id, actor_email, action, table_name, record_id, before_row, after_row)
    VALUES (p_actor, v_actor_email, 'delete', 'users', p_target, to_jsonb(v_target), NULL);
  RETURN to_jsonb(v_target);
END;
$$;
REVOKE ALL ON FUNCTION public.delete_team_profile_guarded(uuid, uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.delete_team_profile_guarded(uuid, uuid) TO service_role;


-- @@ source: 20261107000004_reminder_channel_epochs.sql

-- Capture when each channel becomes effectively enabled (master AND channel).
-- The rollout constraint is deliberately unchanged: sending remains locked OFF.
ALTER TABLE public.reminder_settings
  ADD COLUMN email_effective_since timestamptz,
  ADD COLUMN sms_effective_since timestamptz,
  ADD CONSTRAINT reminder_email_epoch_consistent CHECK ((email_effective_since IS NOT NULL) = (master_enabled AND email_enabled)),
  ADD CONSTRAINT reminder_sms_epoch_consistent CHECK ((sms_effective_since IS NOT NULL) = (master_enabled AND sms_enabled));

CREATE OR REPLACE FUNCTION public.stamp_reminder_settings() RETURNS trigger
LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
  NEW.singleton := OLD.singleton;
  NEW.revision := OLD.revision + 1;
  NEW.updated_at := now();
  NEW.updated_by := auth.uid();
  -- Ignore all caller-supplied epochs, even on direct table updates.
  IF NEW.master_enabled AND NEW.email_enabled THEN
    NEW.email_effective_since := CASE WHEN OLD.master_enabled AND OLD.email_enabled THEN OLD.email_effective_since ELSE clock_timestamp() END;
  ELSE NEW.email_effective_since := NULL; END IF;
  IF NEW.master_enabled AND NEW.sms_enabled THEN
    NEW.sms_effective_since := CASE WHEN OLD.master_enabled AND OLD.sms_enabled THEN OLD.sms_effective_since ELSE clock_timestamp() END;
  ELSE NEW.sms_effective_since := NULL; END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.stamp_reminder_settings() FROM PUBLIC, anon, authenticated;


-- @@ source: 20261107000006_guarded_worker_removal.sql

-- Removal is an archive: preserve worker IDs, attendance, payroll and Bale.
-- This migration adds the mechanism only; it does not remove any worker.
ALTER TABLE public.workers ADD COLUMN removed_at timestamptz;
ALTER TABLE public.workers ADD CONSTRAINT removed_workers_are_inactive CHECK (removed_at IS NULL OR active = false);

CREATE OR REPLACE FUNCTION public.set_workers_removed_guarded(p_actor uuid, p_ids uuid[], p_remove boolean)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  v_actor_email text;
  v_id uuid;
  v_before public.workers%ROWTYPE;
  v_after public.workers%ROWTYPE;
  v_project_ids uuid[];
  v_status text;
  v_results jsonb := '[]'::jsonb;
BEGIN
  IF current_setting('transaction_isolation') <> 'read committed' THEN
    RAISE EXCEPTION 'WORKER_REMOVAL_REQUIRES_READ_COMMITTED' USING ERRCODE = 'P1002';
  END IF;
  PERFORM app_private.lock_founder_guard();
  SELECT email INTO v_actor_email FROM public.users WHERE id = p_actor AND role = 'founder';
  IF NOT FOUND THEN RAISE EXCEPTION 'Founder access is required.' USING ERRCODE = '42501'; END IF;
  IF p_remove IS NULL OR p_ids IS NULL OR cardinality(p_ids) < 1 OR cardinality(p_ids) > 100
    OR array_position(p_ids,NULL) IS NOT NULL OR (SELECT count(DISTINCT id) FROM unnest(p_ids) AS id) <> cardinality(p_ids) THEN
    RAISE EXCEPTION 'Invalid worker selection.' USING ERRCODE = '22023';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_trigger t WHERE t.tgrelid IN ('public.workers'::regclass,'public.project_worker_assignments'::regclass) AND NOT t.tgisinternal AND t.tgenabled <> 'D') THEN
    RAISE EXCEPTION 'WORKER_REMOVAL_SCHEMA_REVIEW_REQUIRED' USING ERRCODE = 'P1002';
  END IF;
  FOR v_id IN SELECT id FROM unnest(p_ids) id ORDER BY id LOOP
    SELECT * INTO v_before FROM public.workers WHERE id=v_id FOR UPDATE;
    IF NOT FOUND THEN
      v_results := v_results || jsonb_build_array(jsonb_build_object('id',v_id,'status','missing'));
      CONTINUE;
    END IF;
    IF p_remove AND v_before.removed_at IS NOT NULL THEN
      v_results := v_results || jsonb_build_array(jsonb_build_object('id',v_id,'status','already_removed'));
      CONTINUE;
    ELSIF NOT p_remove AND v_before.removed_at IS NULL THEN
      v_results := v_results || jsonb_build_array(jsonb_build_object('id',v_id,'status','already_available'));
      CONTINUE;
    END IF;
    v_project_ids := ARRAY[]::uuid[];
    IF p_remove THEN
      -- Keep the assignment rows for history, but remove current team access.
      WITH changed AS (
        UPDATE public.project_worker_assignments SET active=false,updated_at=now(),updated_by=p_actor
        WHERE worker_id=v_id AND active=true RETURNING project_id
      ) SELECT coalesce(array_agg(project_id ORDER BY project_id),ARRAY[]::uuid[]) INTO v_project_ids FROM changed;
      UPDATE public.workers SET active=false,removed_at=now() WHERE id=v_id RETURNING * INTO v_after;
      v_status := 'removed';
    ELSE
      -- Restoration is intentionally inactive. Re-activation and project team
      -- assignment remain separate, explicit decisions.
      UPDATE public.workers SET active=false,removed_at=NULL WHERE id=v_id RETURNING * INTO v_after;
      v_status := 'restored';
    END IF;
    INSERT INTO public.audit_log(actor_id,actor_email,action,table_name,record_id,before_row,after_row)
      VALUES(p_actor,v_actor_email,'update','workers',v_id,to_jsonb(v_before),jsonb_build_object('worker',to_jsonb(v_after),'removed_from_project_ids',to_jsonb(v_project_ids)));
    v_results := v_results || jsonb_build_array(jsonb_build_object('id',v_id,'status',v_status));
  END LOOP;
  RETURN jsonb_build_object('results',v_results);
END;
$$;
REVOKE ALL ON FUNCTION public.set_workers_removed_guarded(uuid,uuid[],boolean) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.set_workers_removed_guarded(uuid,uuid[],boolean) TO service_role;
-- No routine client-side hard deletion: history must remain linked to workers.
REVOKE DELETE ON public.workers FROM PUBLIC, anon, authenticated;


-- @@ source: 20261117000001_expense_soft_delete.sql

-- Soft delete support for expenses
-- Adds removed_at column so expenses can be marked as removed instead of hard-deleted
-- Preserves financial audit trail while hiding removed expenses from the ledger

ALTER TABLE public.expenses ADD COLUMN IF NOT EXISTS removed_at timestamptz;

-- Index for faster filtering of active (non-removed) expenses
CREATE INDEX IF NOT EXISTS idx_expenses_removed_at ON public.expenses(removed_at);

-- Comment for documentation
COMMENT ON COLUMN public.expenses.removed_at IS 'Timestamp when the expense was soft-deleted. NULL means active.';


-- @@ source: 20261223000000_repair_advance_deduction_rpc.sql

-- Repair: restore the two advance RPCs that 20261102000000_atomic_payroll_payments.sql
-- defines but that are missing from installations built from an earlier variant
-- of that migration (or where it was only partially applied).
--
-- Symptom on such an installation: PostgREST answers
--   "Could not find the function public.record_advance_deduction_atomic(p_advance_id, p_amount) in the schema cache"
-- (PGRST202) when recording a manual deduction, and the same for
-- set_advance_status_atomic. The function is not merely stale in PostgREST's
-- cache — it is absent from pg_proc altogether, so reloading the cache alone
-- cannot help. set_payroll_status_atomic is already present on those
-- installations, so it is intentionally NOT re-asserted here.
--
-- Idempotent: both functions use CREATE OR REPLACE and the grants are
-- re-issued, so this is safe to run on an installation that already has them.
-- No rows are changed. Requires public.advances, public.workers,
-- public.audit_log and public.is_founder() (all from the base schema and the
-- security hardening); if any is missing this fails loudly instead of
-- half-restoring the ledger path.
--
-- The function bodies below are verbatim copies of the definitions in
-- 20261102000000_atomic_payroll_payments.sql — keep them in sync if that
-- migration is ever amended.

CREATE OR REPLACE FUNCTION public.record_advance_deduction_atomic(p_advance_id uuid, p_amount numeric)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_worker_id uuid;
  v_before public.advances%ROWTYPE;
  v_after public.advances%ROWTYPE;
  v_email text;
BEGIN
  IF public.is_founder() IS NOT TRUE THEN RAISE EXCEPTION 'Founder access is required.' USING ERRCODE = '42501'; END IF;
  IF p_amount IS NULL OR p_amount <= 0 OR p_amount <> round(p_amount, 2) THEN
    RAISE EXCEPTION 'Enter a positive deduction with at most two decimal places.' USING ERRCODE = '22023';
  END IF;
  SELECT worker_id INTO v_worker_id FROM public.advances WHERE id = p_advance_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Advance not found.' USING ERRCODE = 'P0002'; END IF;
  PERFORM 1 FROM public.workers WHERE id = v_worker_id FOR UPDATE;
  SELECT * INTO v_before FROM public.advances WHERE id = p_advance_id FOR UPDATE;
  IF NOT FOUND OR v_before.worker_id <> v_worker_id THEN
    RAISE EXCEPTION 'Advance changed. Refresh and retry.' USING ERRCODE = '40001';
  END IF;
  IF v_before.status NOT IN ('active', 'partially_deducted') OR p_amount > v_before.amount - v_before.amount_deducted THEN
    RAISE EXCEPTION 'The deduction exceeds the current active balance. Refresh and review the advance.' USING ERRCODE = '22023';
  END IF;
  UPDATE public.advances SET amount_deducted = amount_deducted + p_amount,
    status = CASE WHEN amount_deducted + p_amount >= amount THEN 'fully_deducted' ELSE 'partially_deducted' END
    WHERE id = p_advance_id RETURNING * INTO v_after;
  SELECT email INTO v_email FROM public.users WHERE id = auth.uid();
  INSERT INTO public.audit_log (actor_id, actor_email, action, table_name, record_id, before_row, after_row)
    VALUES (auth.uid(), v_email, 'update', 'advances', v_before.id, to_jsonb(v_before), to_jsonb(v_after));
  RETURN to_jsonb(v_after);
END;
$$;

CREATE OR REPLACE FUNCTION public.set_advance_status_atomic(p_advance_id uuid, p_status text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  v_worker_id uuid;
  v_before public.advances%ROWTYPE;
  v_after public.advances%ROWTYPE;
  v_email text;
BEGIN
  IF public.is_founder() IS NOT TRUE THEN RAISE EXCEPTION 'Founder access is required.' USING ERRCODE = '42501'; END IF;
  IF p_status IS NULL OR p_status NOT IN ('active', 'partially_deducted', 'fully_deducted', 'cancelled') THEN
    RAISE EXCEPTION 'Invalid advance status.' USING ERRCODE = '22023';
  END IF;
  SELECT worker_id INTO v_worker_id FROM public.advances WHERE id = p_advance_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Advance not found.' USING ERRCODE = 'P0002'; END IF;
  PERFORM 1 FROM public.workers WHERE id = v_worker_id FOR UPDATE;
  SELECT * INTO v_before FROM public.advances WHERE id = p_advance_id FOR UPDATE;
  IF NOT FOUND OR v_before.worker_id <> v_worker_id THEN
    RAISE EXCEPTION 'Advance changed. Refresh and retry.' USING ERRCODE = '40001';
  END IF;
  IF (p_status = 'active' AND v_before.amount_deducted <> 0)
     OR (p_status = 'partially_deducted' AND (v_before.amount_deducted <= 0 OR v_before.amount_deducted >= v_before.amount))
     OR (p_status = 'fully_deducted' AND v_before.amount_deducted <> v_before.amount) THEN
    RAISE EXCEPTION 'Advance status does not match its current balance.' USING ERRCODE = '22023';
  END IF;
  UPDATE public.advances SET status = p_status WHERE id = p_advance_id RETURNING * INTO v_after;
  SELECT email INTO v_email FROM public.users WHERE id = auth.uid();
  INSERT INTO public.audit_log (actor_id, actor_email, action, table_name, record_id, before_row, after_row)
    VALUES (auth.uid(), v_email, 'update', 'advances', v_before.id, to_jsonb(v_before), to_jsonb(v_after));
  RETURN to_jsonb(v_after);
END;
$$;

REVOKE ALL ON FUNCTION public.record_advance_deduction_atomic(uuid, numeric) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.set_advance_status_atomic(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_advance_deduction_atomic(uuid, numeric) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_advance_status_atomic(uuid, text) TO authenticated;

-- Ask PostgREST to rebuild its schema cache from the catalog so the restored
-- RPCs are visible to the app immediately. NOTIFY is delivered on commit,
-- which is exactly when the functions become visible in pg_proc.
NOTIFY pgrst, 'reload schema';


-- @@ source: 20261223000001_supervisor_leave_requests.sql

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

commit;
