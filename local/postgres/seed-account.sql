-- Seed free tier plan for local development (idempotent)
INSERT INTO plan (name, stripe_price_id, max_projects, max_tokens_per_day, max_previews, unlimited_ai, active)
SELECT 'Free', 'free_local', 100, 50000, 10, false, true
WHERE NOT EXISTS (SELECT 1 FROM plan WHERE name = 'Free');
