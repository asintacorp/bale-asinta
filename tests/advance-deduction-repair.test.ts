import { PGlite } from '@electric-sql/pglite';
import { readFileSync } from 'node:fs';
import { afterEach, beforeEach, describe, expect, it } from 'vitest';

// Regression test for the live PGRST202 reported as:
//   "Record advance deduction failed: Could not find the function
//    public.record_advance_deduction_atomic(p_advance_id, p_amount) in the schema cache"
//
// The live project (ftpbdvbmvvktiwbocqix) had set_payroll_status_atomic but
// neither record_advance_deduction_atomic nor set_advance_status_atomic —
// both were absent from pg_proc, so a PostgREST cache reload alone could
// not have fixed it. The repair migration must restore both, idempotently.
const founder = '00000000-0000-0000-0000-000000000001';
const supervisor = '00000000-0000-0000-0000-000000000002';
const worker = '00000000-0000-0000-0000-000000000003';
const payroll = '00000000-0000-0000-0000-000000000004';
const first = '00000000-0000-0000-0000-000000000005';
const second = '00000000-0000-0000-0000-000000000006';
const original = readFileSync('supabase/migrations/20261102000000_atomic_payroll_payments.sql', 'utf8');
const repair = readFileSync('supabase/migrations/20261223000000_repair_advance_deduction_rpc.sql', 'utf8');
let db: PGlite;

async function query<T = Record<string, unknown>>(sql: string, params: unknown[] = []) {
  return db.query<T>(sql, params);
}

beforeEach(async () => {
  db = new PGlite();
  await db.exec(`
    CREATE ROLE anon; CREATE ROLE authenticated;
    CREATE SCHEMA auth;
    CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$
      SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
    $$;
    CREATE TABLE public.users(id uuid primary key, email text, role text);
    CREATE FUNCTION public.is_founder() RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER AS $$
      SELECT EXISTS(SELECT 1 FROM public.users WHERE id = auth.uid() AND role = 'founder')
    $$;
    CREATE TABLE public.workers(id uuid primary key);
    CREATE TABLE public.advances(id uuid primary key, worker_id uuid not null references public.workers(id), project_id uuid,
      amount numeric(10,2) not null, amount_deducted numeric(10,2) not null default 0,
      reason text not null, date date not null, status text not null, created_at timestamptz default now());
    CREATE TABLE public.payroll(id uuid primary key, worker_id uuid not null references public.workers(id), period_start date not null,
      period_end date not null, gross_pay numeric(10,2) not null, bale_deduction numeric(10,2) not null,
      other_deductions numeric(10,2) not null, net_pay numeric(10,2) not null,
      status text not null, days_worked numeric(5,2), hours_worked numeric(6,2), notes text, created_at timestamptz default now());
    CREATE TABLE public.audit_log(id uuid default gen_random_uuid(), actor_id uuid, actor_email text, action text,
      table_name text, record_id uuid, before_row jsonb, after_row jsonb, created_at timestamptz default now());
    GRANT USAGE ON SCHEMA public, auth TO authenticated, anon;
    GRANT SELECT, INSERT, UPDATE, DELETE ON public.payroll, public.advances TO authenticated;
    INSERT INTO public.users VALUES ('${founder}', 'founder@example.test', 'founder'), ('${supervisor}', 'supervisor@example.test', 'supervisor');
    INSERT INTO public.workers VALUES ('${worker}');
    INSERT INTO public.payroll (id, worker_id, period_start, period_end, gross_pay, bale_deduction, other_deductions, net_pay, status)
      VALUES ('${payroll}', '${worker}', '2026-10-01', '2026-10-07', 500, 120.25, 0, 379.75, 'draft');
    INSERT INTO public.advances(id,worker_id,amount,amount_deducted,reason,date,status) VALUES
      ('${first}','${worker}',80.10,0,'first','2026-09-01','active'),
      ('${second}','${worker}',100.20,0,'second','2026-09-02','active');
  `);
  await db.exec(original);
  // Simulate the drifted live installation: set_payroll_status_atomic stays,
  // the two advance RPCs are gone entirely.
  await db.exec(`
    DROP FUNCTION public.record_advance_deduction_atomic(uuid, numeric);
    DROP FUNCTION public.set_advance_status_atomic(uuid, text);
  `);
  await db.exec(`SELECT set_config('request.jwt.claim.sub', '${founder}', false); SET ROLE authenticated;`);
}, 30000);

afterEach(async () => { await db.close(); });

// Migrations are applied as the schema owner, not as `authenticated` —
// the same as the Supabase migration runner / SQL editor against live.
async function applyRepair() {
  await db.exec('RESET ROLE');
  await db.exec(repair);
  await db.exec(`SELECT set_config('request.jwt.claim.sub', '${founder}', false); SET ROLE authenticated;`);
}

describe('advance deduction repair migration (PostgreSQL)', () => {
  it('restores both missing RPCs after they were dropped, and only then can deductions run', async () => {
    await expect(query('SELECT public.record_advance_deduction_atomic($1, 10)', [first])).rejects.toThrow(/does not exist/i);

    await applyRepair();

    await query('SELECT public.record_advance_deduction_atomic($1, 70)', [first]);
    expect((await query<{ amount_deducted: string; status: string }>('SELECT amount_deducted, status FROM public.advances WHERE id = $1', [first])).rows[0])
      .toEqual({ amount_deducted: '70.00', status: 'partially_deducted' });

    await query('SELECT public.record_advance_deduction_atomic($1, 10.10)', [first]);
    expect((await query<{ amount_deducted: string; status: string }>('SELECT amount_deducted, status FROM public.advances WHERE id = $1', [first])).rows[0])
      .toEqual({ amount_deducted: '80.10', status: 'fully_deducted' });
    await db.exec('RESET ROLE');
    expect((await query<{ n: string }>('SELECT count(*)::text AS n FROM public.audit_log WHERE table_name = \'advances\'')).rows[0].n).toBe('2');
  });

  it('restores set_advance_status_atomic with the same balance guards', async () => {
    await expect(query('SELECT public.set_advance_status_atomic($1, \'cancelled\')', [second])).rejects.toThrow(/does not exist/i);

    await applyRepair();

    await query('SELECT public.set_advance_status_atomic($1, \'cancelled\')', [second]);
    expect((await query<{ status: string }>('SELECT status FROM public.advances WHERE id = $1', [second])).rows[0].status).toBe('cancelled');
    await expect(query('SELECT public.set_advance_status_atomic($1, \'fully_deducted\')', [first])).rejects.toThrow(/does not match/);
  });

  it('is idempotent and still denies non-founders after a second run', async () => {
    await applyRepair();
    await applyRepair();

    await query('SELECT public.record_advance_deduction_atomic($1, 10)', [first]);
    expect((await query<{ amount_deducted: string }>('SELECT amount_deducted FROM public.advances WHERE id = $1', [first])).rows[0].amount_deducted).toBe('10.00');

    await db.exec(`SELECT set_config('request.jwt.claim.sub', '${supervisor}', false)`);
    await expect(query('SELECT public.record_advance_deduction_atomic($1, 10)', [first])).rejects.toThrow(/Founder access/);
    await expect(query('SELECT public.set_advance_status_atomic($1, \'cancelled\')', [second])).rejects.toThrow(/Founder access/);
  });

  it('keeps the original definitions verbatim and asks PostgREST to reload its cache', () => {
    for (const name of ['record_advance_deduction_atomic', 'set_advance_status_atomic']) {
      const take = (sql: string) => {
        const i = sql.indexOf(`CREATE OR REPLACE FUNCTION public.${name}`);
        return sql.slice(i, sql.indexOf('$$;', i) + 3);
      };
      expect(take(repair)).toBe(take(original));
    }
    expect(repair).toMatch(/REVOKE ALL ON FUNCTION public\.record_advance_deduction_atomic\(uuid, numeric\) FROM PUBLIC, anon/i);
    expect(repair).toMatch(/GRANT EXECUTE ON FUNCTION public\.record_advance_deduction_atomic\(uuid, numeric\) TO authenticated/i);
    expect(repair).toMatch(/REVOKE ALL ON FUNCTION public\.set_advance_status_atomic\(uuid, text\) FROM PUBLIC, anon/i);
    expect(repair).toMatch(/GRANT EXECUTE ON FUNCTION public\.set_advance_status_atomic\(uuid, text\) TO authenticated/i);
    expect(repair).toMatch(/NOTIFY pgrst, 'reload schema'/);
  });
});
