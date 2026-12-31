-- Private mapping between existing X-Order tenant identities and TavoloFlow's EF model.
-- These tables contain no credentials; authentication remains with Supabase Auth.
CREATE TABLE IF NOT EXISTS tavoloflow.xorder_restaurant_links (
    xorder_restaurant_id uuid PRIMARY KEY REFERENCES public.restaurants(id) ON DELETE CASCADE,
    tavoloflow_restaurant_id uuid NOT NULL UNIQUE,
    created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS tavoloflow.xorder_user_links (
    supabase_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    xorder_restaurant_id uuid NOT NULL REFERENCES public.restaurants(id) ON DELETE CASCADE,
    tavoloflow_user_id uuid NOT NULL UNIQUE,
    created_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (supabase_user_id, xorder_restaurant_id)
);

CREATE INDEX IF NOT EXISTS ix_xorder_user_links_restaurant
    ON tavoloflow.xorder_user_links (xorder_restaurant_id);

ALTER TABLE tavoloflow.xorder_restaurant_links ENABLE ROW LEVEL SECURITY;
ALTER TABLE tavoloflow.xorder_user_links ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE tavoloflow.xorder_restaurant_links FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE tavoloflow.xorder_user_links FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE tavoloflow.xorder_restaurant_links TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE tavoloflow.xorder_user_links TO service_role;
