-- Dee's Kingdom · 小邮箱 — Supabase setup
-- Run once in Supabase: SQL Editor → New query → paste everything → Run.
-- Before running, change the two codes in the LAST statement. Do NOT commit real codes:
-- this repository is public.

-- 1. Tables ---------------------------------------------------------------
create table if not exists public.families (
  id         uuid primary key default gen_random_uuid(),
  name       text not null default 'Dee''s Kingdom',
  join_code  text not null unique,   -- family members type this once
  host_code  text not null unique,   -- only the host knows this
  created_at timestamptz not null default now()
);

create table if not exists public.memberships (
  family_id uuid not null references public.families(id) on delete cascade,
  user_id   uuid not null references auth.users(id) on delete cascade default auth.uid(),
  role      text not null default 'member' check (role in ('member', 'host')),
  joined_at timestamptz not null default now(),
  primary key (family_id, user_id)
);

-- Every record of the app (members, presence, visits, mail, events, config)
-- is one JSON document: (collection, id) → data.
create table if not exists public.docs (
  family_id  uuid not null references public.families(id) on delete cascade,
  coll       text not null,
  id         text not null,
  data       jsonb not null,
  updated_at timestamptz not null default now(),
  primary key (family_id, coll, id)
);
alter table public.docs replica identity full;

-- 2. Helpers --------------------------------------------------------------
create or replace function public.is_member(f uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from memberships where family_id = f and user_id = auth.uid())
$$;

create or replace function public.is_host(f uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from memberships where family_id = f and user_id = auth.uid() and role = 'host')
$$;

-- Codes compare ignoring case, spaces and full-width/half-width differences.
create or replace function public.norm_code(t text) returns text
language sql immutable as $$ select lower(regexp_replace(normalize(coalesce(t, ''), NFKC), '\s+', '', 'g')) $$;

-- Join a family with the invite code (or the host code, which makes you host).
create or replace function public.join_family(code text)
returns table (family_id uuid, role text, family_name text)
language plpgsql security definer set search_path = public as $$
#variable_conflict use_column
declare fam families; r text;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select * into fam from families f where norm_code(f.join_code) = norm_code(code) or norm_code(f.host_code) = norm_code(code);
  if not found then raise exception 'wrong code'; end if;
  r := case when norm_code(fam.host_code) = norm_code(code) then 'host' else 'member' end;
  insert into memberships as m (family_id, user_id, role) values (fam.id, auth.uid(), r)
    on conflict on constraint memberships_pkey do update set role = case when excluded.role = 'host' then 'host' else m.role end;
  return query select fam.id, (select ms.role from memberships ms where ms.family_id = fam.id and ms.user_id = auth.uid()), fam.name;
end $$;
revoke all on function public.join_family(text) from public, anon;
grant execute on function public.join_family(text) to authenticated;

-- 3. Row level security ---------------------------------------------------
alter table public.families    enable row level security;   -- no policies: codes are never readable
alter table public.memberships enable row level security;
alter table public.docs        enable row level security;

drop policy if exists own_membership on public.memberships;
create policy own_membership on public.memberships for select to authenticated using (user_id = auth.uid());

drop policy if exists docs_read   on public.docs;
drop policy if exists docs_insert on public.docs;
drop policy if exists docs_update on public.docs;
drop policy if exists docs_delete on public.docs;
create policy docs_read on public.docs for select to authenticated
  using (public.is_member(family_id));
create policy docs_insert on public.docs for insert to authenticated
  with check (public.is_member(family_id) and (coll not in ('events', 'config') or public.is_host(family_id)));
create policy docs_update on public.docs for update to authenticated
  using      (public.is_member(family_id) and (coll not in ('events', 'config') or public.is_host(family_id)))
  with check (public.is_member(family_id) and (coll not in ('events', 'config') or public.is_host(family_id)));
create policy docs_delete on public.docs for delete to authenticated
  using (public.is_member(family_id) and (coll not in ('events', 'config', 'members') or public.is_host(family_id)));

-- 4. Live updates ---------------------------------------------------------
do $$ begin
  alter publication supabase_realtime add table public.docs;
exception when duplicate_object then null; end $$;

-- 5. Postcard photos ------------------------------------------------------
-- Public bucket with unguessable file names; only family members can upload.
insert into storage.buckets (id, name, public) values ('photos', 'photos', true)
  on conflict (id) do nothing;
drop policy if exists photos_upload on storage.objects;
create policy photos_upload on storage.objects for insert to authenticated
  with check (bucket_id = 'photos' and public.is_member(((storage.foldername(name))[1])::uuid));

-- 6. Your family — CHANGE BOTH CODES before running ------------------------
insert into public.families (name, join_code, host_code)
values ('Dee''s Kingdom', '改成家人邀请码', '改成只有你知道的主人密码');
