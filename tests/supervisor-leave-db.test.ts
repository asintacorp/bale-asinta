import { PGlite } from '@electric-sql/pglite';
import { readFileSync } from 'node:fs';
import { afterEach, beforeEach, describe, expect, it } from 'vitest';

// Executable PostgreSQL test for the leave migration: RLS + RPC rules, not
// a substitute for hosted multi-connection testing.
const founder = '00000000-0000-0000-0000-000000000001';
const founder2 = '00000000-0000-0000-0000-000000000002';
const supervisor = '00000000-0000-0000-0000-000000000003';
const otherSupervisor = '00000000-0000-0000-0000-000000000004';
const worker = '00000000-0000-0000-0000-000000000005';
const migration = readFileSync('supabase/migrations/20261223000001_supervisor_leave_requests.sql', 'utf8');
let db: PGlite;

async function query<T = Record<string, unknown>>(sql: string, params: unknown[] = []) {
  return db.query<T>(sql, params);
}

async function asUser(id: string) {
  await db.exec(`SELECT set_config('request.jwt.claim.sub', '${id}', false); SET ROLE authenticated;`);
}

beforeEach(async () => {
  db = new PGlite();
  await db.exec(`
    CREATE ROLE anon; CREATE ROLE authenticated;
    CREATE SCHEMA auth;
    CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$
      SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
    $$;
    CREATE TABLE public.users(id uuid primary key, name text, email text, role text);
    CREATE FUNCTION public.is_founder() RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER AS $$
      SELECT EXISTS(SELECT 1 FROM public.users WHERE id = auth.uid() AND role = 'founder')
    $$;
    CREATE TABLE public.workers(id uuid primary key, name text);
    CREATE TABLE public.payroll(id uuid primary key, worker_id uuid, period_start date, period_end date, status text);
    CREATE TABLE public.audit_log(id uuid default gen_random_uuid(), actor_id uuid, actor_email text, action text,
      table_name text, record_id uuid, before_row jsonb, after_row jsonb, created_at timestamptz default now());
    CREATE TABLE public.user_notifications (
      id uuid primary key default gen_random_uuid(),
      recipient_id uuid not null, event_type text not null,
      advance_request_id uuid, worker_id uuid, project_id uuid,
      requested_amount numeric(10,2) not null,
      created_at timestamptz not null default now(), read_at timestamptz,
      CONSTRAINT user_notifications_event_type_check CHECK (event_type IN (
        'advance_request_submitted','advance_request_approved','advance_request_rejected','advance_request_issued')),
      CONSTRAINT user_notifications_event_once UNIQUE (recipient_id, advance_request_id, event_type)
    );
    GRANT USAGE ON SCHEMA public, auth TO authenticated, anon;
    INSERT INTO public.users VALUES
      ('${founder}', 'Founder One', 'founder@example.test', 'founder'),
      ('${founder2}', 'Founder Two', 'founder2@example.test', 'founder'),
      ('${supervisor}', 'Supervisor One', 'supervisor@example.test', 'supervisor'),
      ('${otherSupervisor}', 'Supervisor Two', 'other@example.test', 'supervisor');
    INSERT INTO public.workers VALUES ('${worker}', 'Supervisor One');
  `);
  await db.exec(migration);
}, 30000);

afterEach(async () => { await db.close(); });

describe('supervisor leave filing (PostgreSQL)', () => {
  it('lets a Supervisor file and notifies every Founder', async () => {
    await asUser(supervisor);
    const created = await query<{ result: { id: string; status: string; start_date: string } }>(
      'SELECT public.submit_supervisor_leave_request($1, $2, $3) AS result',
      ['2026-12-28', '2026-12-30', 'Family matter']
    );
    expect(created.rows[0].result.status).toBe('pending');

    await db.exec('RESET ROLE');
    const notes = await query<{ recipient_id: string; event_type: string }>(
      "SELECT recipient_id, event_type FROM public.user_notifications WHERE event_type = 'leave_request_submitted' ORDER BY recipient_id"
    );
    expect(notes.rows.map((row) => row.recipient_id)).toEqual([founder, founder2]);
    expect((await query<{ n: string }>('SELECT count(*)::text AS n FROM public.audit_log')).rows[0].n).toBe('1');
  });

  it('rejects invalid ranges, past starts and non-Supervisors', async () => {
    await asUser(supervisor);
    await expect(query('SELECT public.submit_supervisor_leave_request($1, $2, $3)', ['2026-12-30', '2026-12-28', 'x'])).rejects.toThrow(/earlier/);
    await expect(query('SELECT public.submit_supervisor_leave_request($1, $2, $3)', ['2020-01-01', '2020-01-02', 'x'])).rejects.toThrow(/past/);
    await expect(query('SELECT public.submit_supervisor_leave_request($1, $2, $3)', ['2026-12-28', '2026-12-29', '  '])).rejects.toThrow(/reason/);

    await asUser(founder);
    await expect(query('SELECT public.submit_supervisor_leave_request($1, $2, $3)', ['2026-12-28', '2026-12-29', 'x'])).rejects.toThrow(/Only Supervisors/);
  });

  it('blocks overlapping pending/approved requests but not rejected ones', async () => {
    await asUser(supervisor);
    await query('SELECT public.submit_supervisor_leave_request($1, $2, $3)', ['2026-12-28', '2026-12-30', 'first']);
    await expect(query('SELECT public.submit_supervisor_leave_request($1, $2, $3)', ['2026-12-30', '2026-12-31', 'overlap'])).rejects.toThrow(/overlaps/);

    await asUser(founder);
    const pending = await query<{ id: string }>('SELECT id FROM public.supervisor_leave_requests');
    await query('SELECT public.review_supervisor_leave_request($1, $2, $3)', [pending.rows[0].id, 'rejected', 'Not covered']);

    await asUser(supervisor);
    await query('SELECT public.submit_supervisor_leave_request($1, $2, $3)', ['2026-12-28', '2026-12-30', 'retry after rejection']);
  });

  it('lets only Founders review, once, and notifies the Supervisor', async () => {
    await asUser(supervisor);
    const created = await query<{ result: { id: string } }>(
      'SELECT public.submit_supervisor_leave_request($1, $2, $3) AS result', ['2026-12-28', '2026-12-29', 'Rest']
    );
    const id = created.rows[0].result.id;

    await expect(query('SELECT public.review_supervisor_leave_request($1, $2, $3)', [id, 'approved', null])).rejects.toThrow(/Founder/);

    await asUser(founder);
    const reviewed = await query<{ result: { status: string; reviewed_by: string; payroll_conflict: boolean } }>(
      'SELECT public.review_supervisor_leave_request($1, $2, $3) AS result', [id, 'approved', 'Cover arranged']
    );
    expect(reviewed.rows[0].result.status).toBe('approved');
    expect(reviewed.rows[0].result.reviewed_by).toBe(founder);
    expect(reviewed.rows[0].result.payroll_conflict).toBe(false);
    await expect(query('SELECT public.review_supervisor_leave_request($1, $2, $3)', [id, 'rejected', null])).rejects.toThrow(/already processed/);

    await db.exec('RESET ROLE');
    expect((await query<{ n: string }>("SELECT count(*)::text AS n FROM public.user_notifications WHERE event_type = 'leave_request_approved'")).rows[0].n).toBe('1');
  });

  it('flags overlap with finalized payroll without changing the voucher', async () => {
    await db.exec(`INSERT INTO public.payroll VALUES ('00000000-0000-0000-0000-000000000006', '${worker}', '2026-12-28', '2026-12-31', 'paid')`);
    await asUser(supervisor);
    const created = await query<{ result: { id: string } }>(
      'SELECT public.submit_supervisor_leave_request($1, $2, $3) AS result', ['2026-12-28', '2026-12-29', 'Rest']
    );
    await asUser(founder);
    const reviewed = await query<{ result: { payroll_conflict: boolean } }>(
      'SELECT public.review_supervisor_leave_request($1, $2, $3) AS result', [created.rows[0].result.id, 'approved', null]
    );
    expect(reviewed.rows[0].result.payroll_conflict).toBe(true);
    await db.exec('RESET ROLE');
    expect((await query<{ status: string }>('SELECT status FROM public.payroll')).rows[0].status).toBe('paid');
  });

  it('keeps other Supervisors out of each other’s requests under RLS', async () => {
    await asUser(supervisor);
    await query('SELECT public.submit_supervisor_leave_request($1, $2, $3)', ['2026-12-28', '2026-12-29', 'Private']);

    await asUser(otherSupervisor);
    expect((await query('SELECT * FROM public.supervisor_leave_requests')).rows).toHaveLength(0);

    await asUser(founder);
    expect((await query('SELECT * FROM public.supervisor_leave_requests')).rows).toHaveLength(1);
  });
});
