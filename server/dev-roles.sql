-- Stands in for what Supabase already provides. Local testing only.
create role anon nologin; create role authenticated nologin;
create role authenticator login password 'dev' noinherit; grant anon, authenticated to authenticator;
create schema auth; grant usage on schema auth, public to anon, authenticated;
create function auth.uid() returns uuid language sql stable as $$ select (nullif(current_setting('request.jwt.claims', true), '')::json ->> 'sub')::uuid $$;
grant execute on function auth.uid() to anon, authenticated;
