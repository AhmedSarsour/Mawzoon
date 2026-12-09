the following is used for whenever adding sql:

SUPABASE_ACCESS_TOKEN="$(cat ~/.dar-deploy/token)" SUPABASE_DB_PASSWORD="$(cat
~/.dar-deploy/dbpass)" npx supabase db push

the one next for supabase deploy functions:
SUPABASE_ACCESS_TOKEN="$(cat ~/.dar-deploy/token)" SUPABASE_DB_PASSWORD="$(cat
~/.dar-deploy/dbpass)" supabase functions deploy
