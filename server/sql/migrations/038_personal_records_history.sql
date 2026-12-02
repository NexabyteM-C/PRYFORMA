-- 038_personal_records_history.sql
--
-- Keep the FULL history of every RM / personal record the athlete registers.
-- Previously a UNIQUE(athlete_id, exercise_id, record_type) constraint forced an
-- upsert that OVERWROTE the prior mark, so only the latest value survived and the
-- evolution chart had a single point. Dropping it lets each registration be its
-- own row; the "current best" is derived at read time (MAX value_numeric, or MIN
-- for min_time) instead of relying on a single stored row.

ALTER TABLE public.personal_records
  DROP CONSTRAINT IF EXISTS personal_records_athlete_exercise_type_key;

-- Supports the per-exercise history + evolution queries and the best-per-group
-- derivation.
CREATE INDEX IF NOT EXISTS idx_pr_athlete_exercise_type
  ON public.personal_records (athlete_id, exercise_id, record_type, achieved_at DESC);
