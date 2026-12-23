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
