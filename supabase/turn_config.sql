-- Reconstructed from the Supabase Table Editor's read-only Edit table view.
-- Non-id column nullability/constraints were not shown in that view and remain unverified.
CREATE TABLE public.turn_config (
  id int4 DEFAULT 1 PRIMARY KEY,
  host text,
  api_key text,
  region text DEFAULT 'middle_east'::text,
  updated_at timestamptz DEFAULT now()
);

ALTER TABLE public.turn_config ENABLE ROW LEVEL SECURITY;

-- The dashboard Policies page showed "No policies created yet" for public.turn_config.
-- The Table Editor showed RLS enabled. A read-only GET with the publishable key returned HTTP 401,
-- "permission denied for table turn_config"; that response is recorded but is not used to infer RLS.
-- No row data or api_key value is included here. Populate privately with the provider's
-- API key through an authorized server-side/service_role operation; keep it off clients.
