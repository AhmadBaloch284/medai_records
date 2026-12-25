-- =============================================================================
-- MediCare (medai_records) - Phase 2 Supabase Database Schema, RLS & RPCs
-- =============================================================================
-- Run this entire script ONCE in:
--   Supabase Dashboard -> SQL Editor -> New query -> Paste -> Run
--
-- What this script sets up:
--   1. Tables: profiles, reports, readings, access_tokens, token_attempts
--   2. Trigger: automatically creates a profile row on Supabase Auth sign-up
--   3. Row Level Security (RLS): patients see only their own data; doctors see
--      a patient's data ONLY with a valid, unexpired, unrevoked token
--   4. Server-side RPC functions using Postgres server time (now()):
--        - create_access_token (stores SHA-256 hash only, returns code once)
--        - redeem_access_token (5 wrong tries -> 10 minute lock)
--        - check_token_status  (returns active status + remaining seconds)
--        - revoke_access_token
--        - delete_my_account
--   5. Storage RLS policies for a PRIVATE bucket named: reports
--      (Create the private bucket "reports" in Storage BEFORE running or right
--       after running this script.)
-- =============================================================================

-- Enable pgcrypto for SHA-256 hashing & secure random token generation.
-- On Supabase, pgcrypto lives in the "extensions" schema.
create extension if not exists pgcrypto with schema extensions;

-- -----------------------------------------------------------------------------
-- 1. Tables
-- -----------------------------------------------------------------------------

create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  name text not null check (char_length(trim(name)) >= 3),
  email text not null unique,
  role text not null check (role in ('Patient', 'Doctor')),
  age integer check (age is null or (age >= 1 and age <= 120)),
  specialty text,
  created_at timestamptz not null default now()
);

create table if not exists public.reports (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  title text not null,
  category text not null check (category in ('Heart', 'Blood Pressure', 'Sugar')),
  storage_path text not null,
  uploaded_at timestamptz not null default now()
);

create index if not exists idx_reports_user_uploaded
  on public.reports (user_id, uploaded_at desc);

create table if not exists public.readings (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  type text not null check (type in ('Heart', 'Blood Pressure', 'Sugar')),
  value double precision not null,
  value2 double precision,
  recorded_at timestamptz not null default now()
);

create index if not exists idx_readings_user_type_date
  on public.readings (user_id, type, recorded_at asc);

create table if not exists public.access_tokens (
  id uuid primary key default gen_random_uuid(),
  patient_id uuid not null references public.profiles (id) on delete cascade,
  doctor_id uuid not null references public.profiles (id) on delete cascade,
  token_hash text not null,
  expires_at timestamptz not null,
  revoked boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists idx_access_tokens_lookup
  on public.access_tokens (token_hash, doctor_id)
  where revoked = false;

create index if not exists idx_access_tokens_pair
  on public.access_tokens (patient_id, doctor_id)
  where revoked = false;

-- Tracks failed token redemption attempts per doctor (brute-force protection).
create table if not exists public.token_attempts (
  doctor_id uuid primary key references public.profiles (id) on delete cascade,
  failed_count integer not null default 0,
  locked_until timestamptz
);

-- -----------------------------------------------------------------------------
-- 2. Helper functions
-- -----------------------------------------------------------------------------

-- SHA-256 hex digest of a normalized token.
create or replace function public.hash_token(p_token text)
returns text
language sql
immutable
set search_path = public, extensions, pg_temp
as $$
  select encode(extensions.digest(upper(trim(p_token)), 'sha256'), 'hex');
$$;

-- Returns true if p_doctor_id currently holds an active, unexpired, unrevoked
-- token for p_patient_id based on SERVER time (now()).
create or replace function public.has_active_token(p_patient_id uuid, p_doctor_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from public.access_tokens t
    where t.patient_id = p_patient_id
      and t.doctor_id = p_doctor_id
      and t.revoked = false
      and t.expires_at > now()
  );
$$;

-- Safely checks if a storage object path belongs to a patient the caller is
-- allowed to read (avoids crashing if a folder name is not a UUID).
create or replace function public.can_doctor_read_object(p_object_name text)
returns boolean
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v_folder text;
begin
  v_folder := split_part(p_object_name, '/', 1);
  if v_folder !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    return false;
  end if;
  return public.has_active_token(v_folder::uuid, auth.uid());
end;
$$;

-- -----------------------------------------------------------------------------
-- 3. Auto-create profile when a user signs up via Supabase Auth
-- -----------------------------------------------------------------------------

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_role text;
  v_name text;
  v_age integer;
  v_specialty text;
begin
  v_role := coalesce(new.raw_user_meta_data ->> 'role', 'Patient');
  if v_role not in ('Patient', 'Doctor') then
    v_role := 'Patient';
  end if;

  v_name := trim(coalesce(new.raw_user_meta_data ->> 'name', split_part(new.email, '@', 1)));
  if char_length(v_name) < 3 then
    v_name := v_name || ' User';
  end if;

  begin
    v_age := nullif(new.raw_user_meta_data ->> 'age', '')::integer;
  exception when others then
    v_age := null;
  end;

  v_specialty := nullif(trim(coalesce(new.raw_user_meta_data ->> 'specialty', '')), '');

  insert into public.profiles (id, name, email, role, age, specialty)
  values (new.id, v_name, lower(new.email), v_role, v_age, v_specialty)
  on conflict (id) do nothing;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();

-- -----------------------------------------------------------------------------
-- 4. Row Level Security (RLS)
-- -----------------------------------------------------------------------------

alter table public.profiles enable row level security;
alter table public.reports enable row level security;
alter table public.readings enable row level security;
alter table public.access_tokens enable row level security;
alter table public.token_attempts enable row level security;

-- profiles:
-- Users can view their own profile, all Doctor profiles (for matching),
-- and Doctors can view a Patient's profile while holding an active token.
drop policy if exists "profiles_select_own_or_doctors_or_granted" on public.profiles;
create policy "profiles_select_own_or_doctors_or_granted"
  on public.profiles for select
  to authenticated
  using (
    id = auth.uid()
    or role = 'Doctor'
    or public.has_active_token(id, auth.uid())
  );

-- Users can update only their own name/age/specialty (cannot change role/email).
drop policy if exists "profiles_update_own" on public.profiles;
create policy "profiles_update_own"
  on public.profiles for update
  to authenticated
  using (id = auth.uid())
  with check (
    id = auth.uid()
    and role = (select p.role from public.profiles p where p.id = auth.uid())
    and email = (select p.email from public.profiles p where p.id = auth.uid())
  );

-- reports:
drop policy if exists "reports_select_own_or_token" on public.reports;
create policy "reports_select_own_or_token"
  on public.reports for select
  to authenticated
  using (
    user_id = auth.uid()
    or public.has_active_token(user_id, auth.uid())
  );

drop policy if exists "reports_insert_own" on public.reports;
create policy "reports_insert_own"
  on public.reports for insert
  to authenticated
  with check (user_id = auth.uid());

drop policy if exists "reports_delete_own" on public.reports;
create policy "reports_delete_own"
  on public.reports for delete
  to authenticated
  using (user_id = auth.uid());

-- readings:
drop policy if exists "readings_select_own_or_token" on public.readings;
create policy "readings_select_own_or_token"
  on public.readings for select
  to authenticated
  using (
    user_id = auth.uid()
    or public.has_active_token(user_id, auth.uid())
  );

drop policy if exists "readings_insert_own" on public.readings;
create policy "readings_insert_own"
  on public.readings for insert
  to authenticated
  with check (user_id = auth.uid());

drop policy if exists "readings_delete_own" on public.readings;
create policy "readings_delete_own"
  on public.readings for delete
  to authenticated
  using (user_id = auth.uid());

-- access_tokens:
-- Direct access is restricted to the patient reading their own token metadata.
-- Creation, redemption, status check, and revocation go through RPCs below.
drop policy if exists "access_tokens_select_patient" on public.access_tokens;
create policy "access_tokens_select_patient"
  on public.access_tokens for select
  to authenticated
  using (patient_id = auth.uid());

-- token_attempts: no client policies at all (only SECURITY DEFINER RPCs touch it).

-- -----------------------------------------------------------------------------
-- 5. Server-side RPC functions (all time checks use Postgres now())
-- -----------------------------------------------------------------------------

-- Patient creates a 1-hour or 2-hour token for one specific doctor.
-- Only the SHA-256 hash is stored in the database; the plaintext code is
-- returned ONCE to the patient who created it.
create or replace function public.create_access_token(
  p_doctor_id uuid,
  p_hours integer
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions, pg_temp
as $$
declare
  v_patient_id uuid := auth.uid();
  v_patient_role text;
  v_doctor_role text;
  v_chars constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_bytes bytea;
  v_code text;
  v_hash text;
  v_expires timestamptz;
  v_id uuid;
  i integer;
begin
  if v_patient_id is null then
    raise exception 'Not authenticated';
  end if;

  select role into v_patient_role from public.profiles where id = v_patient_id;
  if v_patient_role <> 'Patient' then
    raise exception 'Only patients can generate access tokens';
  end if;

  select role into v_doctor_role from public.profiles where id = p_doctor_id;
  if v_doctor_role <> 'Doctor' then
    raise exception 'Selected user is not a doctor';
  end if;

  if p_hours not in (1, 2) then
    raise exception 'Duration must be 1 or 2 hours';
  end if;

  -- Revoke any older active token for this patient/doctor pair.
  update public.access_tokens
  set revoked = true
  where patient_id = v_patient_id
    and doctor_id = p_doctor_id
    and revoked = false;

  -- Generate a unique 6-character code using cryptographically secure bytes.
  loop
    v_bytes := extensions.gen_random_bytes(6);
    v_code := '';
    for i in 0..5 loop
      v_code := v_code || substr(v_chars, (get_byte(v_bytes, i) % length(v_chars)) + 1, 1);
    end loop;
    v_hash := public.hash_token(v_code);
    exit when not exists (
      select 1
      from public.access_tokens t
      where t.token_hash = v_hash
        and t.revoked = false
        and t.expires_at > now()
    );
  end loop;

  v_expires := now() + make_interval(hours => p_hours);

  insert into public.access_tokens (patient_id, doctor_id, token_hash, expires_at, revoked)
  values (v_patient_id, p_doctor_id, v_hash, v_expires, false)
  returning id into v_id;

  return jsonb_build_object(
    'id', v_id,
    'token', v_code,
    'patient_id', v_patient_id,
    'doctor_id', p_doctor_id,
    'expires_at', v_expires,
    'remaining_seconds', greatest(0, floor(extract(epoch from (v_expires - now())))::integer)
  );
end;
$$;

-- Patient checks if an active token already exists for a doctor.
-- Returns metadata + server remaining_seconds (NEVER returns plaintext token).
create or replace function public.get_active_token_info(p_doctor_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_row record;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated';
  end if;

  select id, patient_id, doctor_id, expires_at
  into v_row
  from public.access_tokens
  where patient_id = auth.uid()
    and doctor_id = p_doctor_id
    and revoked = false
    and expires_at > now()
  order by expires_at desc
  limit 1;

  if not found then
    return null;
  end if;

  return jsonb_build_object(
    'id', v_row.id,
    'patient_id', v_row.patient_id,
    'doctor_id', v_row.doctor_id,
    'expires_at', v_row.expires_at,
    'remaining_seconds', greatest(0, floor(extract(epoch from (v_row.expires_at - now())))::integer)
  );
end;
$$;

-- Doctor redeems a token. Validated strictly using SERVER time (now()).
-- Brute-force limit: 5 wrong attempts -> 10-minute lock.
create or replace function public.redeem_access_token(p_token text)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions, pg_temp
as $$
declare
  v_doctor_id uuid := auth.uid();
  v_doctor_role text;
  v_attempt record;
  v_hash text;
  v_grant record;
  v_failed integer;
  v_lock_mins integer;
begin
  if v_doctor_id is null then
    return jsonb_build_object('ok', false, 'error', 'Not authenticated.');
  end if;

  select role into v_doctor_role from public.profiles where id = v_doctor_id;
  if v_doctor_role <> 'Doctor' then
    return jsonb_build_object('ok', false, 'error', 'Only doctors can redeem access tokens.');
  end if;

  -- Check if doctor is currently locked out.
  select failed_count, locked_until
  into v_attempt
  from public.token_attempts
  where doctor_id = v_doctor_id;

  if found and v_attempt.locked_until is not null and v_attempt.locked_until > now() then
    v_lock_mins := greatest(1, ceil(extract(epoch from (v_attempt.locked_until - now())) / 60.0)::integer);
    return jsonb_build_object(
      'ok', false,
      'locked', true,
      'error', 'Too many wrong attempts. Try again in ' || v_lock_mins || ' minute(s).'
    );
  end if;

  v_hash := public.hash_token(p_token);

  select t.id as token_id, t.patient_id, t.expires_at, p.name as patient_name
  into v_grant
  from public.access_tokens t
  join public.profiles p on p.id = t.patient_id
  where t.token_hash = v_hash
    and t.doctor_id = v_doctor_id
    and t.revoked = false
    and t.expires_at > now()
  limit 1;

  if not found then
    -- Increment failed count (reset if an old lock already expired).
    v_failed := case
      when v_attempt.doctor_id is null or (v_attempt.locked_until is not null and v_attempt.locked_until <= now())
        then 1
      else coalesce(v_attempt.failed_count, 0) + 1
    end;

    insert into public.token_attempts (doctor_id, failed_count, locked_until)
    values (
      v_doctor_id,
      case when v_failed >= 5 then 5 else v_failed end,
      case when v_failed >= 5 then now() + interval '10 minutes' else null end
    )
    on conflict (doctor_id) do update
    set failed_count = excluded.failed_count,
        locked_until = excluded.locked_until;

    if v_failed >= 5 then
      return jsonb_build_object(
        'ok', false,
        'locked', true,
        'error', 'Too many wrong attempts. Locked for 10 minutes.'
      );
    end if;

    return jsonb_build_object(
      'ok', false,
      'locked', false,
      'attempts_left', 5 - v_failed,
      'error', 'Invalid or expired token. ' || (5 - v_failed) || ' attempt(s) left before lock.'
    );
  end if;

  -- Success: clear failed attempts.
  delete from public.token_attempts where doctor_id = v_doctor_id;

  return jsonb_build_object(
    'ok', true,
    'token_id', v_grant.token_id,
    'patient_id', v_grant.patient_id,
    'patient_name', v_grant.patient_name,
    'expires_at', v_grant.expires_at,
    'remaining_seconds', greatest(0, floor(extract(epoch from (v_grant.expires_at - now())))::integer)
  );
end;
$$;

-- Re-checks a token's validity and remaining seconds on the server.
create or replace function public.check_token_status(p_token_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_row record;
  v_active boolean;
  v_remaining integer;
begin
  if auth.uid() is null then
    return jsonb_build_object('active', false, 'remaining_seconds', 0);
  end if;

  select id, patient_id, doctor_id, expires_at, revoked
  into v_row
  from public.access_tokens
  where id = p_token_id
    and (doctor_id = auth.uid() or patient_id = auth.uid());

  if not found then
    return jsonb_build_object('active', false, 'remaining_seconds', 0);
  end if;

  v_active := (v_row.revoked = false) and (v_row.expires_at > now());
  v_remaining := case
    when v_active then greatest(0, floor(extract(epoch from (v_row.expires_at - now())))::integer)
    else 0
  end;

  return jsonb_build_object('active', v_active, 'remaining_seconds', v_remaining);
end;
$$;

-- Patient revokes their own token immediately.
create or replace function public.revoke_access_token(p_token_id uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if auth.uid() is null then
    raise exception 'Not authenticated';
  end if;

  update public.access_tokens
  set revoked = true
  where id = p_token_id
    and patient_id = auth.uid();
end;
$$;

-- Deletes the authenticated user and cascades all their DB records.
-- (The app deletes their PDF files from Storage right before calling this.)
create or replace function public.delete_my_account()
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if auth.uid() is null then
    raise exception 'Not authenticated';
  end if;
  delete from auth.users where id = auth.uid();
end;
$$;

-- Grant execute permissions only to authenticated users.
revoke all on function public.has_active_token(uuid, uuid) from public;
revoke all on function public.create_access_token(uuid, integer) from public;
revoke all on function public.get_active_token_info(uuid) from public;
revoke all on function public.redeem_access_token(text) from public;
revoke all on function public.check_token_status(uuid) from public;
revoke all on function public.revoke_access_token(uuid) from public;
revoke all on function public.delete_my_account() from public;

grant execute on function public.has_active_token(uuid, uuid) to authenticated;
grant execute on function public.create_access_token(uuid, integer) to authenticated;
grant execute on function public.get_active_token_info(uuid) to authenticated;
grant execute on function public.redeem_access_token(text) to authenticated;
grant execute on function public.check_token_status(uuid) to authenticated;
grant execute on function public.revoke_access_token(uuid) to authenticated;
grant execute on function public.delete_my_account() to authenticated;

-- -----------------------------------------------------------------------------
-- 6. Storage RLS policies for PRIVATE bucket named "reports"
-- -----------------------------------------------------------------------------
-- Create a PRIVATE bucket named "reports" in:
--   Supabase Dashboard -> Storage -> New bucket -> Name: reports -> Public: OFF

drop policy if exists "reports_storage_insert_own" on storage.objects;
create policy "reports_storage_insert_own"
  on storage.objects for insert
  to authenticated
  with check (
    bucket_id = 'reports'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists "reports_storage_select_own_or_token" on storage.objects;
create policy "reports_storage_select_own_or_token"
  on storage.objects for select
  to authenticated
  using (
    bucket_id = 'reports'
    and (
      (storage.foldername(name))[1] = auth.uid()::text
      or public.can_doctor_read_object(name)
    )
  );

drop policy if exists "reports_storage_delete_own" on storage.objects;
create policy "reports_storage_delete_own"
  on storage.objects for delete
  to authenticated
  using (
    bucket_id = 'reports'
    and (storage.foldername(name))[1] = auth.uid()::text
  );
