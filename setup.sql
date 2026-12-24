-- Biotechnology Agriculture: Supabase setup
-- Run this entire file in Supabase Dashboard -> SQL Editor -> New query.
-- Public visitors can READ lectures and public files.
-- Only user IDs explicitly inserted into public.admin_users can add/edit/delete.

create extension if not exists pgcrypto;

create table if not exists public.admin_users (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

create table if not exists public.lectures (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  subject_id text not null check (subject_id in ('genetics','botany','chemistry','rural','communication','management')),
  resource_type text not null check (resource_type in ('lecture','video')),
  description text not null default '',
  external_url text,
  file_path text,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  constraint lectures_has_content check (
    (external_url is not null and length(trim(external_url)) > 0)
    or (file_path is not null and length(trim(file_path)) > 0)
  )
);

alter table public.admin_users enable row level security;
alter table public.lectures enable row level security;

-- Explicit table privileges; RLS below still decides which rows/actions are allowed.
grant select on public.lectures to anon, authenticated;
grant insert, update, delete on public.lectures to authenticated;
grant select on public.admin_users to authenticated;

create or replace function public.is_admin()
returns boolean
language sql
security definer
stable
set search_path = public
as $$
  select exists (
    select 1 from public.admin_users
    where user_id = auth.uid()
  );
$$;

revoke all on function public.is_admin() from public;
grant execute on function public.is_admin() to anon, authenticated;

drop policy if exists "Admins can read own admin record" on public.admin_users;
create policy "Admins can read own admin record"
on public.admin_users for select to authenticated
using (user_id = auth.uid());

drop policy if exists "Anyone can read lectures" on public.lectures;
create policy "Anyone can read lectures"
on public.lectures for select to anon, authenticated
using (true);

drop policy if exists "Admins can add lectures" on public.lectures;
create policy "Admins can add lectures"
on public.lectures for insert to authenticated
with check (public.is_admin() and created_by = auth.uid());

drop policy if exists "Admins can update lectures" on public.lectures;
create policy "Admins can update lectures"
on public.lectures for update to authenticated
using (public.is_admin())
with check (public.is_admin());

drop policy if exists "Admins can delete lectures" on public.lectures;
create policy "Admins can delete lectures"
on public.lectures for delete to authenticated
using (public.is_admin());

-- Public bucket: visitors can watch/download shared files without an account.
insert into storage.buckets (id, name, public)
values ('study-materials', 'study-materials', true)
on conflict (id) do update set public = true;

drop policy if exists "Public can view study materials" on storage.objects;
create policy "Public can view study materials"
on storage.objects for select to anon, authenticated
using (bucket_id = 'study-materials');

drop policy if exists "Admins can upload study materials" on storage.objects;
create policy "Admins can upload study materials"
on storage.objects for insert to authenticated
with check (bucket_id = 'study-materials' and public.is_admin());

drop policy if exists "Admins can update study materials" on storage.objects;
create policy "Admins can update study materials"
on storage.objects for update to authenticated
using (bucket_id = 'study-materials' and public.is_admin())
with check (bucket_id = 'study-materials' and public.is_admin());

drop policy if exists "Admins can delete study materials" on storage.objects;
create policy "Admins can delete study materials"
on storage.objects for delete to authenticated
using (bucket_id = 'study-materials' and public.is_admin());

-- IMPORTANT: after creating your admin user in Supabase Authentication -> Users,
-- replace the email below with YOUR admin email and run this insert.
-- Do NOT put a service_role/secret key in the website.
-- insert into public.admin_users (user_id)
-- select id from auth.users where email = 'YOUR_ADMIN_EMAIL'
-- on conflict (user_id) do nothing;
