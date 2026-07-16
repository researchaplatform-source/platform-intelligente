-- =============================================================================
-- Researcha — Complete Supabase Schema (single-file migration)
-- =============================================================================
-- Generated: 2026-07-16
-- Purpose: Fresh install on a new Supabase project (paste in SQL Editor or psql)
--
-- BEFORE RUNNING:
--   1. Dashboard -> Database -> Extensions -> enable: pgcrypto, vector
--   2. Run this entire file once on an empty public schema
--
-- For incremental history, see: supabase/migrations/archive/
-- For team docs: docs/handover/05-database-and-supabase.md
-- =============================================================================


-- =============================================================================
-- SECTION: 20260408120000_researcha_initial.sql
-- =============================================================================

-- =============================================================================
-- Researcha â€” initial schema for Supabase (PostgreSQL + Auth + RLS)
-- Paste this entire file into: Supabase Dashboard â†’ SQL Editor â†’ New query â†’ Run
-- Or: supabase db push (CLI) if you use local Supabase.
--
-- BEFORE RUNNING: Dashboard â†’ Database â†’ Extensions â†’ enable:
--   - pgcrypto (often already on)
--   - vector  (for RAG embeddings; optional if you defer AI)
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Extensions
-- -----------------------------------------------------------------------------
create extension if not exists "pgcrypto";
create extension if not exists "vector";

-- -----------------------------------------------------------------------------
-- 2. Enumerations
-- -----------------------------------------------------------------------------
do $$ begin
  create type public.app_role as enum ('user', 'editor', 'admin');
exception when duplicate_object then null;
end $$;

do $$ begin
  create type public.plan_tier as enum ('simple', 'premium', 'corporate');
exception when duplicate_object then null;
end $$;

do $$ begin
  create type public.report_status as enum ('draft', 'review', 'published', 'archived');
exception when duplicate_object then null;
end $$;

do $$ begin
  create type public.entitlement_source as enum ('purchase', 'subscription', 'admin_grant', 'promo');
exception when duplicate_object then null;
end $$;

do $$ begin
  create type public.blog_post_status as enum ('draft', 'scheduled', 'published', 'archived');
exception when duplicate_object then null;
end $$;

do $$ begin
  create type public.import_job_status as enum ('pending', 'processing', 'completed', 'failed');
exception when duplicate_object then null;
end $$;

do $$ begin
  create type public.subscription_status as enum ('active', 'past_due', 'canceled', 'trialing', 'incomplete');
exception when duplicate_object then null;
end $$;

-- -----------------------------------------------------------------------------
-- 3. Core: organizations & profiles (profiles mirror auth.users)
-- -----------------------------------------------------------------------------
create table if not exists public.organizations (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  billing_email text,
  seat_limit int check (seat_limit is null or seat_limit > 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  full_name text,
  locale text not null default 'en',
  avatar_url text,
  notification_email text,
  digest_frequency text not null default 'off'
    check (digest_frequency in ('off', 'daily', 'weekly')),
  app_role public.app_role not null default 'user',
  default_organization_id uuid references public.organizations (id) on delete set null,
  suspended_until timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists profiles_app_role_idx on public.profiles (app_role);

create table if not exists public.organization_members (
  organization_id uuid not null references public.organizations (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  member_role text not null default 'member'
    check (member_role in ('owner', 'admin', 'member', 'billing')),
  created_at timestamptz not null default now(),
  primary key (organization_id, user_id)
);

create index if not exists organization_members_user_idx on public.organization_members (user_id);

-- -----------------------------------------------------------------------------
-- 4. Catalogue: sectors & reports (public metadata; PDF paths in report_assets)
-- -----------------------------------------------------------------------------
create table if not exists public.sectors (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  name text not null,
  description text,
  sort_order int not null default 0,
  featured boolean not null default false,
  is_published boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.reports (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  sector_id uuid references public.sectors (id) on delete set null,
  title text not null,
  summary text,
  status public.report_status not null default 'draft',
  preview_pct int not null default 10 check (preview_pct >= 0 and preview_pct <= 100),
  price_cents int not null default 0 check (price_cents >= 0),
  currency text not null default 'DZD',
  published_at timestamptz,
  view_count bigint not null default 0,
  created_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  search_vector tsvector generated always as (
    to_tsvector(
      'simple',
      coalesce(title, '') || ' ' || coalesce(summary, '')
    )
  ) stored
);

create index if not exists reports_sector_idx on public.reports (sector_id);
create index if not exists reports_status_idx on public.reports (status);
create index if not exists reports_search_idx on public.reports using gin (search_vector);

-- Split storage keys from public catalogue row (RLS differs per asset type)
create table if not exists public.report_assets (
  report_id uuid not null references public.reports (id) on delete cascade,
  asset_type text not null check (asset_type in ('preview_pdf', 'full_pdf')),
  storage_path text not null,
  content_type text default 'application/pdf',
  bytes bigint,
  created_at timestamptz not null default now(),
  primary key (report_id, asset_type)
);

-- -----------------------------------------------------------------------------
-- 5. Commerce: subscriptions, purchases, invoices, payment webhook log
-- -----------------------------------------------------------------------------
create table if not exists public.subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references public.profiles (id) on delete cascade,
  organization_id uuid references public.organizations (id) on delete cascade,
  plan_tier public.plan_tier not null,
  status public.subscription_status not null default 'active',
  stripe_customer_id text,
  stripe_subscription_id text,
  current_period_start timestamptz,
  current_period_end timestamptz,
  report_quota int,
  metadata jsonb not null default '{}',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (
    (user_id is not null and organization_id is null)
    or (user_id is null and organization_id is not null)
  )
);

create index if not exists subscriptions_user_idx on public.subscriptions (user_id);
create index if not exists subscriptions_org_idx on public.subscriptions (organization_id);

create table if not exists public.purchases (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  report_id uuid references public.reports (id) on delete set null,
  amount_cents int not null check (amount_cents >= 0),
  currency text not null default 'DZD',
  provider text not null default 'stripe',
  provider_payment_id text,
  status text not null default 'pending',
  metadata jsonb not null default '{}',
  created_at timestamptz not null default now()
);

create index if not exists purchases_user_idx on public.purchases (user_id);

create table if not exists public.invoices (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references public.profiles (id) on delete cascade,
  organization_id uuid references public.organizations (id) on delete cascade,
  amount_cents int not null,
  currency text not null default 'DZD',
  pdf_url text,
  stripe_invoice_id text,
  created_at timestamptz not null default now(),
  check (user_id is not null or organization_id is not null)
);

create table if not exists public.payment_events (
  id uuid primary key default gen_random_uuid(),
  provider text not null,
  event_id text,
  payload jsonb not null,
  processed_at timestamptz,
  error text,
  created_at timestamptz not null default now()
);

create unique index if not exists payment_events_provider_event_uidx
  on public.payment_events (provider, event_id)
  where event_id is not null;

-- -----------------------------------------------------------------------------
-- 6. Entitlements & access
-- -----------------------------------------------------------------------------
create table if not exists public.user_report_entitlements (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  report_id uuid not null references public.reports (id) on delete cascade,
  source public.entitlement_source not null,
  granted_at timestamptz not null default now(),
  expires_at timestamptz,
  notes text,
  unique (user_id, report_id)
);

create index if not exists entitlements_report_idx on public.user_report_entitlements (report_id);

-- -----------------------------------------------------------------------------
-- 7. Subscriber features: watchlist, search history, usage events (stats + GDPR)
-- -----------------------------------------------------------------------------
create table if not exists public.watchlist_items (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  sector_id uuid references public.sectors (id) on delete cascade,
  report_id uuid references public.reports (id) on delete cascade,
  created_at timestamptz not null default now(),
  check (sector_id is not null or report_id is not null)
);

create index if not exists watchlist_user_idx on public.watchlist_items (user_id);

create table if not exists public.user_search_history (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  query text not null,
  filters jsonb not null default '{}',
  created_at timestamptz not null default now()
);

create index if not exists user_search_history_user_created_idx
  on public.user_search_history (user_id, created_at desc);

create table if not exists public.usage_events (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  event_type text not null,
  report_id uuid references public.reports (id) on delete set null,
  metadata jsonb not null default '{}',
  created_at timestamptz not null default now()
);

create index if not exists usage_events_user_created_idx
  on public.usage_events (user_id, created_at desc);

-- -----------------------------------------------------------------------------
-- 8. Blog (admin-managed marketing content)
-- -----------------------------------------------------------------------------
create table if not exists public.blog_posts (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  title text not null,
  excerpt text,
  body text,
  status public.blog_post_status not null default 'draft',
  author_id uuid references public.profiles (id) on delete set null,
  published_at timestamptz,
  seo jsonb not null default '{}',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists blog_posts_status_idx on public.blog_posts (status);

-- -----------------------------------------------------------------------------
-- 9. Promotions & import jobs
-- -----------------------------------------------------------------------------
create table if not exists public.promotions (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  description text,
  percent_off numeric(5,2) check (percent_off is null or (percent_off > 0 and percent_off <= 100)),
  amount_off_cents int check (amount_off_cents is null or amount_off_cents >= 0),
  starts_at timestamptz,
  ends_at timestamptz,
  max_redemptions int,
  redemptions_count int not null default 0,
  metadata jsonb not null default '{}',
  created_at timestamptz not null default now()
);

create table if not exists public.import_jobs (
  id uuid primary key default gen_random_uuid(),
  created_by uuid not null references public.profiles (id) on delete cascade,
  status public.import_job_status not null default 'pending',
  manifest jsonb not null default '{}',
  error_log text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- -----------------------------------------------------------------------------
-- 10. Admin audit (append-only for humans; protect with RLS + no UPDATE policies)
-- -----------------------------------------------------------------------------
create table if not exists public.admin_audit_log (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid not null references public.profiles (id) on delete set null,
  action text not null,
  entity_type text not null,
  entity_id text,
  diff jsonb,
  ip_address inet,
  created_at timestamptz not null default now()
);

create index if not exists admin_audit_log_created_idx on public.admin_audit_log (created_at desc);

-- -----------------------------------------------------------------------------
-- 11. AI (conversations; RAG chunks â€” embeddings optional dimension)
-- -----------------------------------------------------------------------------
create table if not exists public.ai_conversations (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  title text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.ai_messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.ai_conversations (id) on delete cascade,
  role text not null check (role in ('user', 'assistant', 'system')),
  content text not null,
  citations jsonb,
  created_at timestamptz not null default now()
);

create index if not exists ai_messages_conversation_idx on public.ai_messages (conversation_id, created_at);

-- Vector size 1536 = OpenAI text-embedding-3-small / ada-002 class; change if your model differs
create table if not exists public.report_chunks (
  id uuid primary key default gen_random_uuid(),
  report_id uuid not null references public.reports (id) on delete cascade,
  chunk_index int not null,
  content text not null,
  token_count int,
  embedding vector(1536),
  created_at timestamptz not null default now(),
  unique (report_id, chunk_index)
);

create index if not exists report_chunks_report_idx on public.report_chunks (report_id);

-- Optional later (after data): ivfflat index for similarity search
-- create index report_chunks_embedding_idx on public.report_chunks
--   using ivfflat (embedding vector_cosine_ops) with (lists = 100);

-- -----------------------------------------------------------------------------
-- 12. Platform settings (feature flags, webhooks config â€” admin only)
-- -----------------------------------------------------------------------------
create table if not exists public.platform_settings (
  key text primary key,
  value jsonb not null default '{}',
  updated_at timestamptz not null default now()
);

-- -----------------------------------------------------------------------------
-- 13. Triggers: new auth user â†’ profile; updated_at
-- -----------------------------------------------------------------------------
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, full_name, locale)
  values (
    new.id,
    coalesce(
      new.raw_user_meta_data->>'full_name',
      new.raw_user_meta_data->>'name',
      split_part(new.email, '@', 1)
    ),
    coalesce(new.raw_user_meta_data->>'locale', 'en')
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- updated_at triggers
do $t$
declare
  r record;
begin
  for r in
    select unnest(array[
      'organizations',
      'profiles',
      'sectors',
      'reports',
      'subscriptions',
      'import_jobs',
      'blog_posts',
      'ai_conversations'
    ]) as tbl
  loop
    execute format('
      drop trigger if exists trg_%I_updated_at on public.%I;
      create trigger trg_%I_updated_at
        before update on public.%I
        for each row execute function public.set_updated_at();
    ', r.tbl, r.tbl, r.tbl, r.tbl);
  end loop;
end;
$t$;

-- -----------------------------------------------------------------------------
-- 14. Helper functions for RLS (SECURITY DEFINER â€” run as migration owner)
-- -----------------------------------------------------------------------------
create or replace function public.is_staff()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select p.app_role in ('admin', 'editor') from public.profiles p where p.id = auth.uid()),
    false
  );
$$;

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select p.app_role = 'admin' from public.profiles p where p.id = auth.uid()),
    false
  );
$$;

create or replace function public.has_report_entitlement(p_report_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.user_report_entitlements e
    where e.user_id = auth.uid()
      and e.report_id = p_report_id
      and (e.expires_at is null or e.expires_at > now())
  );
$$;

grant execute on function public.is_staff() to authenticated, anon;
grant execute on function public.is_admin() to authenticated, anon;
grant execute on function public.has_report_entitlement(uuid) to authenticated, anon;

-- -----------------------------------------------------------------------------
-- 15. Row Level Security
-- -----------------------------------------------------------------------------
alter table public.organizations enable row level security;
alter table public.profiles enable row level security;
alter table public.organization_members enable row level security;
alter table public.sectors enable row level security;
alter table public.reports enable row level security;
alter table public.report_assets enable row level security;
alter table public.subscriptions enable row level security;
alter table public.purchases enable row level security;
alter table public.invoices enable row level security;
alter table public.payment_events enable row level security;
alter table public.user_report_entitlements enable row level security;
alter table public.watchlist_items enable row level security;
alter table public.user_search_history enable row level security;
alter table public.usage_events enable row level security;
alter table public.blog_posts enable row level security;
alter table public.promotions enable row level security;
alter table public.import_jobs enable row level security;
alter table public.admin_audit_log enable row level security;
alter table public.ai_conversations enable row level security;
alter table public.ai_messages enable row level security;
alter table public.report_chunks enable row level security;
alter table public.platform_settings enable row level security;

-- --- profiles ---
drop policy if exists "profiles_select_own_or_staff" on public.profiles;
create policy "profiles_select_own_or_staff"
  on public.profiles for select
  using (auth.uid() = id or public.is_staff());

drop policy if exists "profiles_insert_self" on public.profiles;
create policy "profiles_insert_self"
  on public.profiles for insert
  with check (auth.uid() = id);

drop policy if exists "profiles_update_own" on public.profiles;
create policy "profiles_update_own"
  on public.profiles for update
  using (auth.uid() = id)
  with check (auth.uid() = id);

drop policy if exists "profiles_update_admin" on public.profiles;
create policy "profiles_update_admin"
  on public.profiles for update
  using (public.is_admin());

-- --- organizations ---
drop policy if exists "orgs_select_member_or_staff" on public.organizations;
create policy "orgs_select_member_or_staff"
  on public.organizations for select
  using (
    public.is_staff()
    or exists (
      select 1 from public.organization_members m
      where m.organization_id = organizations.id and m.user_id = auth.uid()
    )
  );

drop policy if exists "orgs_staff_write" on public.organizations;
create policy "orgs_staff_write"
  on public.organizations for all
  using (public.is_staff())
  with check (public.is_staff());

-- --- organization_members ---
drop policy if exists "org_members_select" on public.organization_members;
create policy "org_members_select"
  on public.organization_members for select
  using (
    public.is_staff()
    or user_id = auth.uid()
    or exists (
      select 1 from public.organization_members m
      where m.organization_id = organization_members.organization_id
        and m.user_id = auth.uid()
    )
  );

drop policy if exists "org_members_staff_write" on public.organization_members;
create policy "org_members_staff_write"
  on public.organization_members for all
  using (public.is_staff())
  with check (public.is_staff());

-- --- sectors (public read published; staff full) ---
drop policy if exists "sectors_public_read" on public.sectors;
create policy "sectors_public_read"
  on public.sectors for select
  using (is_published = true);

drop policy if exists "sectors_staff_all" on public.sectors;
create policy "sectors_staff_all"
  on public.sectors for all
  using (public.is_staff())
  with check (public.is_staff());

-- --- reports (catalogue: public sees published rows only) ---
drop policy if exists "reports_public_read_published" on public.reports;
create policy "reports_public_read_published"
  on public.reports for select
  using (status = 'published');

drop policy if exists "reports_staff_all" on public.reports;
create policy "reports_staff_all"
  on public.reports for all
  using (public.is_staff())
  with check (public.is_staff());

-- --- report_assets (preview public for published; full PDF if entitled or staff) ---
drop policy if exists "report_assets_preview_public" on public.report_assets;
create policy "report_assets_preview_public"
  on public.report_assets for select
  using (
    asset_type = 'preview_pdf'
    and exists (
      select 1 from public.reports r
      where r.id = report_assets.report_id and r.status = 'published'
    )
  );

drop policy if exists "report_assets_full_entitled" on public.report_assets;
create policy "report_assets_full_entitled"
  on public.report_assets for select
  using (
    asset_type = 'full_pdf'
    and public.has_report_entitlement(report_id)
  );

drop policy if exists "report_assets_staff_all" on public.report_assets;
create policy "report_assets_staff_all"
  on public.report_assets for all
  using (public.is_staff())
  with check (public.is_staff());

-- --- subscriptions ---
drop policy if exists "subscriptions_select_scope" on public.subscriptions;
create policy "subscriptions_select_scope"
  on public.subscriptions for select
  using (
    public.is_staff()
    or user_id = auth.uid()
    or exists (
      select 1 from public.organization_members m
      where m.organization_id = subscriptions.organization_id
        and m.user_id = auth.uid()
    )
  );

drop policy if exists "subscriptions_staff_write" on public.subscriptions;
create policy "subscriptions_staff_write"
  on public.subscriptions for all
  using (public.is_staff())
  with check (public.is_staff());

-- --- purchases & invoices ---
drop policy if exists "purchases_own" on public.purchases;
create policy "purchases_own"
  on public.purchases for select
  using (user_id = auth.uid() or public.is_staff());

drop policy if exists "purchases_staff_insert" on public.purchases;
create policy "purchases_staff_insert"
  on public.purchases for insert
  with check (public.is_staff());

-- allow webhook edge function (service role) â€” typically bypasses RLS; app may use RPC
drop policy if exists "purchases_user_insert" on public.purchases;
create policy "purchases_user_insert"
  on public.purchases for insert
  with check (user_id = auth.uid());

drop policy if exists "invoices_select" on public.invoices;
create policy "invoices_select"
  on public.invoices for select
  using (
    public.is_staff()
    or user_id = auth.uid()
    or (
      organization_id is not null
      and exists (
        select 1 from public.organization_members m
        where m.organization_id = invoices.organization_id
          and m.user_id = auth.uid()
      )
    )
  );

drop policy if exists "invoices_staff_write" on public.invoices;
create policy "invoices_staff_write"
  on public.invoices for all
  using (public.is_staff())
  with check (public.is_staff());

-- --- payment_events: no client access (service_role bypasses RLS) ---
-- RLS on with zero policies â‡’ deny for anon/authenticated

-- --- entitlements ---
drop policy if exists "entitlements_select_own" on public.user_report_entitlements;
create policy "entitlements_select_own"
  on public.user_report_entitlements for select
  using (user_id = auth.uid() or public.is_staff());

drop policy if exists "entitlements_staff_write" on public.user_report_entitlements;
create policy "entitlements_staff_write"
  on public.user_report_entitlements for all
  using (public.is_staff())
  with check (public.is_staff());

-- --- watchlist, search history, usage ---
drop policy if exists "watchlist_own" on public.watchlist_items;
create policy "watchlist_own"
  on public.watchlist_items for all
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

drop policy if exists "watchlist_staff" on public.watchlist_items;
create policy "watchlist_staff"
  on public.watchlist_items for select
  using (public.is_staff());

drop policy if exists "search_history_own" on public.user_search_history;
create policy "search_history_own"
  on public.user_search_history for all
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

drop policy if exists "usage_events_own_select" on public.usage_events;
create policy "usage_events_own_select"
  on public.usage_events for select
  using (user_id = auth.uid() or public.is_staff());

drop policy if exists "usage_events_own_insert" on public.usage_events;
create policy "usage_events_own_insert"
  on public.usage_events for insert
  with check (user_id = auth.uid());

-- --- blog ---
drop policy if exists "blog_public_published" on public.blog_posts;
create policy "blog_public_published"
  on public.blog_posts for select
  using (status = 'published' and published_at is not null and published_at <= now());

drop policy if exists "blog_staff_all" on public.blog_posts;
create policy "blog_staff_all"
  on public.blog_posts for all
  using (public.is_staff())
  with check (public.is_staff());

-- --- promotions & import_jobs (staff only) ---
drop policy if exists "promotions_staff" on public.promotions;
create policy "promotions_staff"
  on public.promotions for all
  using (public.is_staff())
  with check (public.is_staff());

drop policy if exists "import_jobs_staff" on public.import_jobs;
create policy "import_jobs_staff"
  on public.import_jobs for all
  using (public.is_staff())
  with check (public.is_staff());

-- --- audit log ---
drop policy if exists "audit_select_staff" on public.admin_audit_log;
create policy "audit_select_staff"
  on public.admin_audit_log for select
  using (public.is_staff());

drop policy if exists "audit_insert_staff" on public.admin_audit_log;
create policy "audit_insert_staff"
  on public.admin_audit_log for insert
  with check (public.is_staff() and actor_id = auth.uid());

-- --- AI ---
drop policy if exists "ai_conv_own" on public.ai_conversations;
create policy "ai_conv_own"
  on public.ai_conversations for all
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

drop policy if exists "ai_conv_staff" on public.ai_conversations;
create policy "ai_conv_staff"
  on public.ai_conversations for select
  using (public.is_staff());

drop policy if exists "ai_messages_select" on public.ai_messages;
create policy "ai_messages_select"
  on public.ai_messages for select
  using (
    exists (
      select 1 from public.ai_conversations c
      where c.id = ai_messages.conversation_id
        and (c.user_id = auth.uid() or public.is_staff())
    )
  );

drop policy if exists "ai_messages_insert_owner" on public.ai_messages;
create policy "ai_messages_insert_owner"
  on public.ai_messages for insert
  with check (
    exists (
      select 1 from public.ai_conversations c
      where c.id = ai_messages.conversation_id
        and c.user_id = auth.uid()
    )
  );

drop policy if exists "ai_messages_insert_staff" on public.ai_messages;
create policy "ai_messages_insert_staff"
  on public.ai_messages for insert
  with check (public.is_staff());

drop policy if exists "ai_messages_modify" on public.ai_messages;
create policy "ai_messages_modify"
  on public.ai_messages for update
  using (
    exists (
      select 1 from public.ai_conversations c
      where c.id = ai_messages.conversation_id
        and c.user_id = auth.uid()
    )
    or public.is_staff()
  )
  with check (
    exists (
      select 1 from public.ai_conversations c
      where c.id = ai_messages.conversation_id
        and c.user_id = auth.uid()
    )
    or public.is_staff()
  );

drop policy if exists "ai_messages_delete" on public.ai_messages;
create policy "ai_messages_delete"
  on public.ai_messages for delete
  using (
    exists (
      select 1 from public.ai_conversations c
      where c.id = ai_messages.conversation_id
        and c.user_id = auth.uid()
    )
    or public.is_admin()
  );

-- --- report_chunks: entitled users + staff (RAG retrieval must still filter in app) ---
drop policy if exists "report_chunks_entitled" on public.report_chunks;
create policy "report_chunks_entitled"
  on public.report_chunks for select
  using (public.has_report_entitlement(report_id));

drop policy if exists "report_chunks_staff" on public.report_chunks;
create policy "report_chunks_staff"
  on public.report_chunks for all
  using (public.is_staff())
  with check (public.is_staff());

-- --- platform_settings (admin only) ---
drop policy if exists "platform_settings_admin" on public.platform_settings;
create policy "platform_settings_admin"
  on public.platform_settings for all
  using (public.is_admin())
  with check (public.is_admin());

-- -----------------------------------------------------------------------------
-- 16. Grants (API roles)
-- -----------------------------------------------------------------------------
grant usage on schema public to postgres, anon, authenticated, service_role;

grant select, insert, update, delete on all tables in schema public to postgres, service_role;
grant select on all tables in schema public to anon, authenticated;

-- Writes are enforced by RLS per table
grant insert, update, delete on all tables in schema public to authenticated;

-- Sequences / defaults
grant usage on all sequences in schema public to authenticated, service_role;

-- -----------------------------------------------------------------------------
-- 17. Optional seed: plan catalogue row in platform_settings (edit freely)
-- -----------------------------------------------------------------------------
insert into public.platform_settings (key, value)
values (
  'plan_catalog',
  '{
    "simple": { "report_quota": 5, "exports": false, "ai": "limited" },
    "premium": { "report_quota": 20, "exports": true, "ai": "full" },
    "corporate": { "report_quota": null, "exports": true, "ai": "full", "seats": true }
  }'::jsonb
)
on conflict (key) do nothing;

-- =============================================================================
-- Done. Next steps:
-- 1) SQL: update your user to admin â€” see context/SUPABASE_SETUP.md
-- 2) Edge Functions / webhooks: use service_role server-side only
-- =============================================================================



-- =============================================================================
-- SECTION: 20260521100000_report_pdf_storage.sql
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Report PDFs â€” Storage bucket + RLS on storage.objects
-- Path convention: {report_id}/full.pdf (matches report_assets.storage_path)
-- -----------------------------------------------------------------------------

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'report-pdfs',
  'report-pdfs',
  false,
  52428800, -- 50 MB
  array['application/pdf']::text[]
)
on conflict (id) do update set
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

-- Staff: full manage bucket
drop policy if exists "report_pdfs_staff_select" on storage.objects;
create policy "report_pdfs_staff_select"
  on storage.objects for select
  to authenticated
  using (
    bucket_id = 'report-pdfs'
    and exists (
      select 1 from public.profiles p
      where p.id = auth.uid() and p.app_role in ('admin', 'editor')
    )
  );

drop policy if exists "report_pdfs_staff_insert" on storage.objects;
create policy "report_pdfs_staff_insert"
  on storage.objects for insert
  to authenticated
  with check (
    bucket_id = 'report-pdfs'
    and exists (
      select 1 from public.profiles p
      where p.id = auth.uid() and p.app_role in ('admin', 'editor')
    )
  );

drop policy if exists "report_pdfs_staff_update" on storage.objects;
create policy "report_pdfs_staff_update"
  on storage.objects for update
  to authenticated
  using (
    bucket_id = 'report-pdfs'
    and exists (
      select 1 from public.profiles p
      where p.id = auth.uid() and p.app_role in ('admin', 'editor')
    )
  )
  with check (
    bucket_id = 'report-pdfs'
    and exists (
      select 1 from public.profiles p
      where p.id = auth.uid() and p.app_role in ('admin', 'editor')
    )
  );

drop policy if exists "report_pdfs_staff_delete" on storage.objects;
create policy "report_pdfs_staff_delete"
  on storage.objects for delete
  to authenticated
  using (
    bucket_id = 'report-pdfs'
    and exists (
      select 1 from public.profiles p
      where p.id = auth.uid() and p.app_role in ('admin', 'editor')
    )
  );

-- Anonymous + logged-in readers: preview PDF only, published report
drop policy if exists "report_pdfs_public_preview_read" on storage.objects;
create policy "report_pdfs_public_preview_read"
  on storage.objects for select
  to anon, authenticated
  using (
    bucket_id = 'report-pdfs'
    and exists (
      select 1
      from public.report_assets ra
      inner join public.reports r on r.id = ra.report_id
      where ra.storage_path = name
        and ra.asset_type = 'preview_pdf'
        and r.status = 'published'
    )
  );

-- Full PDF: staff or entitled subscriber
drop policy if exists "report_pdfs_full_read_entitled" on storage.objects;
create policy "report_pdfs_full_read_entitled"
  on storage.objects for select
  to authenticated
  using (
    bucket_id = 'report-pdfs'
    and (
      exists (
        select 1 from public.profiles p
        where p.id = auth.uid() and p.app_role in ('admin', 'editor')
      )
      or exists (
        select 1 from public.report_assets ra
        where ra.storage_path = name
          and ra.asset_type = 'full_pdf'
          and public.has_report_entitlement(ra.report_id)
      )
    )
  );



-- =============================================================================
-- SECTION: 20260522120000_fix_org_members_rls_recursion.sql
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Fix RLS infinite recursion: policies on organization_members and other tables
-- used EXISTS (SELECT ... FROM organization_members ...) which re-entered the
-- same table's SELECT policy â†’ Postgres error â†’ PostgREST 500 on subscriptions, etc.
-- -----------------------------------------------------------------------------

create or replace function public.user_is_org_member(p_organization_id uuid, p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.organization_members om
    where om.organization_id = p_organization_id
      and om.user_id = p_user_id
  );
$$;

grant execute on function public.user_is_org_member(uuid, uuid) to authenticated, anon, service_role;

-- organizations
drop policy if exists "orgs_select_member_or_staff" on public.organizations;
create policy "orgs_select_member_or_staff"
  on public.organizations for select
  using (
    public.is_staff()
    or public.user_is_org_member(organizations.id, auth.uid())
  );

-- organization_members
drop policy if exists "org_members_select" on public.organization_members;
create policy "org_members_select"
  on public.organization_members for select
  using (
    public.is_staff()
    or user_id = auth.uid()
    or public.user_is_org_member(organization_members.organization_id, auth.uid())
  );

-- subscriptions
drop policy if exists "subscriptions_select_scope" on public.subscriptions;
create policy "subscriptions_select_scope"
  on public.subscriptions for select
  using (
    public.is_staff()
    or user_id = auth.uid()
    or (
      organization_id is not null
      and public.user_is_org_member(subscriptions.organization_id, auth.uid())
    )
  );

-- invoices
drop policy if exists "invoices_select" on public.invoices;
create policy "invoices_select"
  on public.invoices for select
  using (
    public.is_staff()
    or user_id = auth.uid()
    or (
      organization_id is not null
      and public.user_is_org_member(invoices.organization_id, auth.uid())
    )
  );



-- =============================================================================
-- SECTION: 20260523140000_admin_storage_usage_rpc.sql
-- =============================================================================

-- Staff-only: total file bytes across all Storage objects (for admin dashboard).
-- Plan quota is not exposed by Postgres; set VITE_SUPABASE_STORAGE_QUOTA_BYTES in the app.

create or replace function public.admin_storage_usage_bytes()
returns bigint
language plpgsql
stable
security definer
set search_path = storage, public
as $$
declare
  total bigint;
begin
  if not public.is_staff() then
    raise exception 'not allowed' using errcode = '42501';
  end if;

  select coalesce(
    sum(
      greatest(
        0,
        coalesce(nullif(o.metadata->>'size', '')::bigint, 0)
      )
    ),
    0
  )::bigint
  into total
  from storage.objects o;

  return coalesce(total, 0);
end;
$$;

revoke all on function public.admin_storage_usage_bytes() from public;
grant execute on function public.admin_storage_usage_bytes() to authenticated;

comment on function public.admin_storage_usage_bytes() is
  'Returns sum of storage.objects metadata size (bytes) for admin UI; staff only.';



-- =============================================================================
-- SECTION: 20260524120000_report_images_sector_icons.sql
-- =============================================================================

-- Report gallery images (external URLs, e.g. imgBB) + sector icon URL

alter table public.sectors
  add column if not exists icon_image_url text;

comment on column public.sectors.icon_image_url is 'Optional sector card icon (https URL from imgBB or other CDN).';

create table if not exists public.report_images (
  id uuid primary key default gen_random_uuid(),
  report_id uuid not null references public.reports (id) on delete cascade,
  image_url text not null,
  sort_order int not null default 0,
  created_at timestamptz not null default now()
);

create index if not exists report_images_report_sort_idx
  on public.report_images (report_id, sort_order, created_at);

comment on table public.report_images is 'Gallery images for a report; URLs typically from imgBB.';

alter table public.report_images enable row level security;

drop policy if exists "report_images_public_read_published" on public.report_images;
create policy "report_images_public_read_published"
  on public.report_images for select
  using (
    exists (
      select 1 from public.reports r
      where r.id = report_images.report_id
        and r.status = 'published'
    )
  );

drop policy if exists "report_images_staff_all" on public.report_images;
create policy "report_images_staff_all"
  on public.report_images for all
  using (public.is_staff())
  with check (public.is_staff());



-- =============================================================================
-- SECTION: 20260525100000_reports_thumbnail_image.sql
-- =============================================================================

-- Optional catalogue card / listing thumbnail (URL; usually one of report_images)

alter table public.reports add column if not exists thumbnail_image_url text;

comment on column public.reports.thumbnail_image_url is 'Optional hero/listing image URL (often matches a gallery image on imgBB).';



-- =============================================================================
-- SECTION: 20260526120000_blog_posts_cover_sources_storage.sql
-- =============================================================================

-- Blog: cover image URL + structured sources (links or uploaded file URLs)
-- Storage bucket for non-image attachments (PDF, docs) referenced from posts

alter table public.blog_posts add column if not exists cover_image_url text;
alter table public.blog_posts add column if not exists sources jsonb not null default '[]'::jsonb;

comment on column public.blog_posts.cover_image_url is 'Optional hero image (https URL, e.g. from imgBB).';
comment on column public.blog_posts.sources is 'JSON array of { "label": string, "url": string } for references and downloads.';

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'blog-sources',
  'blog-sources',
  true,
  26214400,
  null
)
on conflict (id) do update set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "blog_sources_public_read" on storage.objects;
create policy "blog_sources_public_read"
  on storage.objects for select
  to anon, authenticated
  using (bucket_id = 'blog-sources');

drop policy if exists "blog_sources_staff_insert" on storage.objects;
create policy "blog_sources_staff_insert"
  on storage.objects for insert
  to authenticated
  with check (
    bucket_id = 'blog-sources'
    and exists (
      select 1 from public.profiles p
      where p.id = auth.uid() and p.app_role in ('admin', 'editor')
    )
  );

drop policy if exists "blog_sources_staff_update" on storage.objects;
create policy "blog_sources_staff_update"
  on storage.objects for update
  to authenticated
  using (
    bucket_id = 'blog-sources'
    and exists (
      select 1 from public.profiles p
      where p.id = auth.uid() and p.app_role in ('admin', 'editor')
    )
  )
  with check (
    bucket_id = 'blog-sources'
    and exists (
      select 1 from public.profiles p
      where p.id = auth.uid() and p.app_role in ('admin', 'editor')
    )
  );

drop policy if exists "blog_sources_staff_delete" on storage.objects;
create policy "blog_sources_staff_delete"
  on storage.objects for delete
  to authenticated
  using (
    bucket_id = 'blog-sources'
    and exists (
      select 1 from public.profiles p
      where p.id = auth.uid() and p.app_role in ('admin', 'editor')
    )
  );



-- =============================================================================
-- SECTION: 20260527120000_payments_rib_receipts.sql
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Manual bank-transfer (RIB) payment flow: sector monthly price, payment_requests
-- queue, receipt storage, public bank RIB setting, sector-aware entitlements.
-- -----------------------------------------------------------------------------

-- 1. Sector monthly subscription price (DZD by default)
alter table public.sectors add column if not exists subscription_price_cents int not null default 0;
alter table public.sectors add column if not exists currency text not null default 'DZD';
alter table public.sectors add constraint sectors_price_nonneg check (subscription_price_cents >= 0) not valid;

comment on column public.sectors.subscription_price_cents is 'Monthly subscription price in minor currency units (e.g. centimes for DZD).';

-- 2. Allow entitlements to grant access by sector (subscription) OR by report (one-off)
alter table public.user_report_entitlements alter column report_id drop not null;
alter table public.user_report_entitlements add column if not exists sector_id uuid references public.sectors(id) on delete cascade;
alter table public.user_report_entitlements drop constraint if exists user_report_entitlements_report_id_user_id_key;
alter table public.user_report_entitlements drop constraint if exists user_report_entitlements_user_id_report_id_key;
alter table public.user_report_entitlements add constraint entitlements_target_check check (report_id is not null or sector_id is not null) not valid;

create unique index if not exists entitlements_user_report_uniq
    on public.user_report_entitlements (user_id, report_id) where report_id is not null;
create unique index if not exists entitlements_user_sector_uniq
    on public.user_report_entitlements (user_id, sector_id) where sector_id is not null;
create index if not exists entitlements_sector_idx on public.user_report_entitlements (sector_id);

-- 3. Updated `has_report_entitlement`: report grant OR sector subscription
create or replace function public.has_report_entitlement(p_report_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.user_report_entitlements e
    where e.user_id = auth.uid()
      and (e.expires_at is null or e.expires_at > now())
      and (
        e.report_id = p_report_id
        or (
          e.sector_id is not null
          and e.sector_id = (select r.sector_id from public.reports r where r.id = p_report_id)
        )
      )
  );
$$;

grant execute on function public.has_report_entitlement(uuid) to authenticated, anon;

-- 4. Payment requests queue (one row per receipt the client uploads)
create table if not exists public.payment_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('report','sector_subscription')),
  report_id uuid references public.reports(id) on delete set null,
  sector_id uuid references public.sectors(id) on delete set null,
  amount_cents int not null check (amount_cents >= 0),
  currency text not null default 'DZD',
  receipt_storage_path text not null,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  reviewed_by uuid references public.profiles(id) on delete set null,
  reviewed_at timestamptz,
  admin_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (
    (kind = 'report' and report_id is not null and sector_id is null)
    or (kind = 'sector_subscription' and sector_id is not null and report_id is null)
  )
);

create index if not exists payment_requests_user_idx on public.payment_requests (user_id);
create index if not exists payment_requests_status_idx on public.payment_requests (status);

-- updated_at trigger (mirrors the loop in the initial migration)
drop trigger if exists trg_payment_requests_updated_at on public.payment_requests;
create trigger trg_payment_requests_updated_at
  before update on public.payment_requests
  for each row execute function public.set_updated_at();

alter table public.payment_requests enable row level security;

drop policy if exists "payment_requests_select_own_or_staff" on public.payment_requests;
create policy "payment_requests_select_own_or_staff"
  on public.payment_requests for select
  using (user_id = auth.uid() or public.is_staff());

drop policy if exists "payment_requests_insert_own" on public.payment_requests;
create policy "payment_requests_insert_own"
  on public.payment_requests for insert
  with check (user_id = auth.uid() and status = 'pending');

drop policy if exists "payment_requests_staff_update" on public.payment_requests;
create policy "payment_requests_staff_update"
  on public.payment_requests for update
  using (public.is_staff())
  with check (public.is_staff());

drop policy if exists "payment_requests_staff_delete" on public.payment_requests;
create policy "payment_requests_staff_delete"
  on public.payment_requests for delete
  using (public.is_staff());

-- 5. Public bank RIB setting (readable by anyone on the checkout page;
-- writable by admin via the existing admin-only `platform_settings_admin` policy)
drop policy if exists "platform_settings_public_read" on public.platform_settings;
create policy "platform_settings_public_read"
  on public.platform_settings for select
  to anon, authenticated
  using (key in ('bank_rib'));

insert into public.platform_settings (key, value)
values (
  'bank_rib',
  '{
    "bank_name": "",
    "account_holder": "",
    "rib": "",
    "iban": "",
    "swift": "",
    "notes": ""
  }'::jsonb
)
on conflict (key) do nothing;

-- 6. Storage bucket for payment receipts (private; owner upload + staff manage)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'payment-receipts',
  'payment-receipts',
  false,
  10485760, -- 10 MB
  array['image/jpeg','image/png','image/webp','image/gif','application/pdf']::text[]
)
on conflict (id) do update set
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types,
  public = excluded.public;

drop policy if exists "payment_receipts_owner_insert" on storage.objects;
create policy "payment_receipts_owner_insert"
  on storage.objects for insert
  to authenticated
  with check (
    bucket_id = 'payment-receipts'
    and split_part(name, '/', 1) = auth.uid()::text
  );

drop policy if exists "payment_receipts_owner_read" on storage.objects;
create policy "payment_receipts_owner_read"
  on storage.objects for select
  to authenticated
  using (
    bucket_id = 'payment-receipts'
    and (
      split_part(name, '/', 1) = auth.uid()::text
      or exists (
        select 1 from public.profiles p
        where p.id = auth.uid() and p.app_role in ('admin','editor')
      )
    )
  );

drop policy if exists "payment_receipts_staff_update" on storage.objects;
create policy "payment_receipts_staff_update"
  on storage.objects for update
  to authenticated
  using (
    bucket_id = 'payment-receipts'
    and exists (
      select 1 from public.profiles p
      where p.id = auth.uid() and p.app_role in ('admin','editor')
    )
  )
  with check (
    bucket_id = 'payment-receipts'
    and exists (
      select 1 from public.profiles p
      where p.id = auth.uid() and p.app_role in ('admin','editor')
    )
  );

drop policy if exists "payment_receipts_staff_delete" on storage.objects;
create policy "payment_receipts_staff_delete"
  on storage.objects for delete
  to authenticated
  using (
    bucket_id = 'payment-receipts'
    and exists (
      select 1 from public.profiles p
      where p.id = auth.uid() and p.app_role in ('admin','editor')
    )
  );



-- =============================================================================
-- SECTION: 20260528100000_usage_events_analytics_notes_and_index.sql
-- =============================================================================

-- First-party product analytics (Supabase). Not GA4: GA4 uses VITE_GA_MEASUREMENT_ID in the
-- frontend and sends hits to Google; nothing here stores GA4 payloads.
-- This migration only documents the table and adds an index for time-bounded selects
-- (admin traffic chart, counts) that filter on created_at.

comment on table public.usage_events is
  'Client-recorded usage (e.g. report_open). Staff may SELECT all rows via RLS (is_staff). '
  'GA4 is configured separately (env); this table is not a GA4 mirror.';

comment on column public.usage_events.event_type is
  'Short event name from the app (e.g. report_open, search).';

comment on column public.usage_events.metadata is
  'Optional JSON payload for the event.';

-- Admin and aggregates query by created_at ranges (e.g. last 7/30 days).
-- Existing usage_events_user_created_idx supports per-user timelines; this supports global time scans.
create index if not exists usage_events_created_at_idx
  on public.usage_events (created_at desc);



-- =============================================================================
-- SECTION: 20260528130000_user_subscription_and_account_rls.sql
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Subscriber self-service: cancel platform/sector access, delete own account
-- -----------------------------------------------------------------------------

create or replace function public.cancel_my_platform_subscription()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'Not authenticated';
  end if;
  update public.subscriptions
  set
    status = 'canceled',
    updated_at = now(),
    metadata = coalesce(metadata, '{}'::jsonb) || jsonb_build_object('canceled_by_user_at', now())
  where user_id = uid
    and status in ('active', 'trialing', 'past_due');
end;
$$;

create or replace function public.cancel_my_sector_access(p_entitlement_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'Not authenticated';
  end if;
  if p_entitlement_id is null then
    raise exception 'Entitlement id required';
  end if;
  update public.user_report_entitlements
  set
    expires_at = now(),
    notes = trim(both from coalesce(notes, '') || ' Â· Canceled by account holder ' || to_char(now(), 'YYYY-MM-DD'))
  where id = p_entitlement_id
    and user_id = uid
    and sector_id is not null
    and (expires_at is null or expires_at > now());
  if not found then
    raise exception 'Active sector subscription not found';
  end if;
end;
$$;

create or replace function public.delete_own_account()
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'Not authenticated';
  end if;
  delete from auth.users where id = uid;
end;
$$;

revoke all on function public.cancel_my_platform_subscription() from public;
revoke all on function public.cancel_my_sector_access(uuid) from public;
revoke all on function public.delete_own_account() from public;

grant execute on function public.cancel_my_platform_subscription() to authenticated;
grant execute on function public.cancel_my_sector_access(uuid) to authenticated;
grant execute on function public.delete_own_account() to authenticated;



-- =============================================================================
-- SECTION: 20260528150000_admin_storage_inventory.sql
-- =============================================================================

-- Admin storage inventory: classify files, flag orphans / rejected receipts, allow cleanup.

create or replace function public.admin_storage_inventory()
returns jsonb
language plpgsql
stable
security definer
set search_path = storage, public
as $$
declare
  result jsonb;
begin
  if not public.is_admin() then
    raise exception 'not allowed' using errcode = '42501';
  end if;

  select coalesce(
    jsonb_agg(row_data order by (row_data->>'bytes')::bigint desc),
    '[]'::jsonb
  )
  into result
  from (
    select jsonb_build_object(
      'bucket', row.bucket,
      'path', row.path,
      'bytes', row.bytes,
      'created_at', row.created_at,
      'mime_type', row.mime_type,
      'file_category', row.file_category,
      'tied_type', row.tied_type,
      'tied_label', row.tied_label,
      'tied_entity_id', row.tied_entity_id,
      'needed', row.needed,
      'reason', row.reason
    ) as row_data
    from (
      select
        base.bucket,
        base.path,
        base.bytes,
        base.created_at,
        base.mime_type,
        base.file_category,
        base.tied_type,
        base.tied_label,
        base.tied_entity_id,
        case
          when base.bucket = 'report-pdfs' and base.report_id is null then false
          when base.bucket = 'report-pdfs' and base.report_status = 'archived' then false
          when base.bucket = 'payment-receipts' and base.payment_id is null then false
          when base.bucket = 'payment-receipts' and base.payment_status = 'rejected' then false
          when base.bucket = 'blog-sources' and base.blog_id is null then false
          else true
        end as needed,
        case
          when base.bucket = 'report-pdfs' and base.report_id is null then 'orphan_report_pdf'
          when base.bucket = 'report-pdfs' and base.report_status = 'archived' then 'archived_report_pdf'
          when base.bucket = 'payment-receipts' and base.payment_id is null then 'orphan_receipt'
          when base.bucket = 'payment-receipts' and base.payment_status = 'rejected' then 'rejected_receipt'
          when base.bucket = 'blog-sources' and base.blog_id is null then 'orphan_blog_source'
          else null
        end as reason
      from (
        select
          o.bucket_id as bucket,
          o.name as path,
          greatest(0, coalesce(nullif(o.metadata->>'size', '')::bigint, 0)) as bytes,
          o.created_at,
          coalesce(o.metadata->>'mimetype', '') as mime_type,
          case o.bucket_id
            when 'report-pdfs' then 'pdf'
            when 'payment-receipts' then
              case
                when coalesce(o.metadata->>'mimetype', '') like 'image/%' then 'image'
                when coalesce(o.metadata->>'mimetype', '') = 'application/pdf' then 'pdf'
                else 'receipt'
              end
            when 'blog-sources' then
              case
                when coalesce(o.metadata->>'mimetype', '') like 'image/%' then 'image'
                when coalesce(o.metadata->>'mimetype', '') = 'application/pdf' then 'pdf'
                else 'document'
              end
            else 'document'
          end as file_category,
          case o.bucket_id
            when 'report-pdfs' then 'report'
            when 'payment-receipts' then 'payment'
            when 'blog-sources' then 'blog'
            else 'none'
          end as tied_type,
          coalesce(
            case o.bucket_id
              when 'report-pdfs' then
                case
                  when rep.report_id is not null then coalesce(rep.report_title, 'Report') || ' (' || coalesce(rep.report_status::text, '?') || ')'
                  else 'No linked report'
                end
              when 'payment-receipts' then
                case
                  when pr.id is not null then 'Payment ' || pr.status || ' â€” ' || coalesce(pr_profile.full_name, pr.user_id::text)
                  else 'No payment record'
                end
              when 'blog-sources' then
                case
                  when blog.blog_id is not null then coalesce(blog.blog_title, 'Blog post')
                  else 'No blog post link'
                end
              else o.name
            end,
            o.name
          ) as tied_label,
          case o.bucket_id
            when 'report-pdfs' then rep.report_id::text
            when 'payment-receipts' then pr.id::text
            when 'blog-sources' then blog.blog_id::text
            else null
          end as tied_entity_id,
          rep.report_id,
          rep.report_status,
          pr.id as payment_id,
          pr.status as payment_status,
          blog.blog_id,
          blog.blog_title
        from storage.objects o
        left join lateral (
          select
            ra.report_id,
            r.title as report_title,
            r.status as report_status
          from public.report_assets ra
          left join public.reports r on r.id = ra.report_id
          where ra.storage_path = o.name
          limit 1
        ) rep on o.bucket_id = 'report-pdfs'
        left join public.payment_requests pr
          on o.bucket_id = 'payment-receipts' and pr.receipt_storage_path = o.name
        left join public.profiles pr_profile on pr_profile.id = pr.user_id
        left join lateral (
          select
            bp.id as blog_id,
            bp.title as blog_title
          from public.blog_posts bp,
            lateral jsonb_array_elements(coalesce(bp.sources, '[]'::jsonb)) elem
          where elem->>'url' like '%' || o.name
          limit 1
        ) blog on o.bucket_id = 'blog-sources'
        where o.bucket_id in ('report-pdfs', 'payment-receipts', 'blog-sources')
      ) base
    ) row
  ) rows;

  return coalesce(result, '[]'::jsonb);
end;
$$;

create or replace function public.admin_delete_storage_file(p_bucket text, p_path text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = storage, public
as $$
declare
  inv jsonb;
  item jsonb;
  needed boolean;
  deleted_count int;
begin
  if not public.is_admin() then
    raise exception 'not allowed' using errcode = '42501';
  end if;

  if p_bucket is null or p_path is null or length(trim(p_path)) = 0 then
    raise exception 'bucket and path required' using errcode = '22023';
  end if;

  if p_bucket not in ('report-pdfs', 'payment-receipts', 'blog-sources') then
    raise exception 'unsupported bucket' using errcode = '22023';
  end if;

  inv := public.admin_storage_inventory();
  select elem
  into item
  from jsonb_array_elements(inv) elem
  where elem->>'bucket' = p_bucket and elem->>'path' = p_path
  limit 1;

  if item is null then
    raise exception 'file not found in inventory' using errcode = 'P0002';
  end if;

  needed := coalesce((item->>'needed')::boolean, true);
  if needed then
    raise exception 'cannot delete needed file; mark as not needed first or use force in a future version'
      using errcode = '42501';
  end if;

  delete from storage.objects
  where bucket_id = p_bucket and name = p_path;

  get diagnostics deleted_count = row_count;

  if p_bucket = 'report-pdfs' then
    delete from public.report_assets where storage_path = p_path;
  elsif p_bucket = 'payment-receipts' then
    delete from public.payment_requests
    where receipt_storage_path = p_path and status = 'rejected';
  elsif p_bucket = 'blog-sources' then
    update public.blog_posts bp
    set sources = coalesce(
      (
        select jsonb_agg(elem order by ord)
        from (
          select elem, row_number() over () as ord
          from jsonb_array_elements(coalesce(bp.sources, '[]'::jsonb)) elem
          where elem->>'url' not like '%' || p_path
        ) kept
      ),
      '[]'::jsonb
    )
    where exists (
      select 1
      from jsonb_array_elements(coalesce(bp.sources, '[]'::jsonb)) elem
      where elem->>'url' like '%' || p_path
    );
  end if;

  return jsonb_build_object(
    'ok', true,
    'bucket', p_bucket,
    'path', p_path,
    'storage_deleted', deleted_count > 0
  );
end;
$$;

revoke all on function public.admin_storage_inventory() from public;
revoke all on function public.admin_delete_storage_file(text, text) from public;
grant execute on function public.admin_storage_inventory() to authenticated;
grant execute on function public.admin_delete_storage_file(text, text) to authenticated;

comment on function public.admin_storage_inventory() is
  'Lists Supabase storage objects with size, category, linkage, and needed/not-needed flag (admin only).';

comment on function public.admin_delete_storage_file(text, text) is
  'Deletes a not-needed storage object and cleans related DB rows (admin only).';



-- =============================================================================
-- SECTION: 20260528160000_fix_admin_storage_inventory_path.sql
-- =============================================================================

-- Fix: storage.objects uses column "name", not "path".

create or replace function public.admin_storage_inventory()
returns jsonb
language plpgsql
stable
security definer
set search_path = storage, public
as $$
declare
  result jsonb;
begin
  if not public.is_admin() then
    raise exception 'not allowed' using errcode = '42501';
  end if;

  select coalesce(
    jsonb_agg(row_data order by (row_data->>'bytes')::bigint desc),
    '[]'::jsonb
  )
  into result
  from (
    select jsonb_build_object(
      'bucket', row.bucket,
      'path', row.path,
      'bytes', row.bytes,
      'created_at', row.created_at,
      'mime_type', row.mime_type,
      'file_category', row.file_category,
      'tied_type', row.tied_type,
      'tied_label', row.tied_label,
      'tied_entity_id', row.tied_entity_id,
      'needed', row.needed,
      'reason', row.reason
    ) as row_data
    from (
      select
        base.bucket,
        base.path,
        base.bytes,
        base.created_at,
        base.mime_type,
        base.file_category,
        base.tied_type,
        base.tied_label,
        base.tied_entity_id,
        case
          when base.bucket = 'report-pdfs' and base.report_id is null then false
          when base.bucket = 'report-pdfs' and base.report_status = 'archived' then false
          when base.bucket = 'payment-receipts' and base.payment_id is null then false
          when base.bucket = 'payment-receipts' and base.payment_status = 'rejected' then false
          when base.bucket = 'blog-sources' and base.blog_id is null then false
          else true
        end as needed,
        case
          when base.bucket = 'report-pdfs' and base.report_id is null then 'orphan_report_pdf'
          when base.bucket = 'report-pdfs' and base.report_status = 'archived' then 'archived_report_pdf'
          when base.bucket = 'payment-receipts' and base.payment_id is null then 'orphan_receipt'
          when base.bucket = 'payment-receipts' and base.payment_status = 'rejected' then 'rejected_receipt'
          when base.bucket = 'blog-sources' and base.blog_id is null then 'orphan_blog_source'
          else null
        end as reason
      from (
        select
          o.bucket_id as bucket,
          o.name as path,
          greatest(0, coalesce(nullif(o.metadata->>'size', '')::bigint, 0)) as bytes,
          o.created_at,
          coalesce(o.metadata->>'mimetype', '') as mime_type,
          case o.bucket_id
            when 'report-pdfs' then 'pdf'
            when 'payment-receipts' then
              case
                when coalesce(o.metadata->>'mimetype', '') like 'image/%' then 'image'
                when coalesce(o.metadata->>'mimetype', '') = 'application/pdf' then 'pdf'
                else 'receipt'
              end
            when 'blog-sources' then
              case
                when coalesce(o.metadata->>'mimetype', '') like 'image/%' then 'image'
                when coalesce(o.metadata->>'mimetype', '') = 'application/pdf' then 'pdf'
                else 'document'
              end
            else 'document'
          end as file_category,
          case o.bucket_id
            when 'report-pdfs' then 'report'
            when 'payment-receipts' then 'payment'
            when 'blog-sources' then 'blog'
            else 'none'
          end as tied_type,
          coalesce(
            case o.bucket_id
              when 'report-pdfs' then
                case
                  when rep.report_id is not null then coalesce(rep.report_title, 'Report') || ' (' || coalesce(rep.report_status::text, '?') || ')'
                  else 'No linked report'
                end
              when 'payment-receipts' then
                case
                  when pr.id is not null then 'Payment ' || pr.status || ' â€” ' || coalesce(pr_profile.full_name, pr.user_id::text)
                  else 'No payment record'
                end
              when 'blog-sources' then
                case
                  when blog.blog_id is not null then coalesce(blog.blog_title, 'Blog post')
                  else 'No blog post link'
                end
              else o.name
            end,
            o.name
          ) as tied_label,
          case o.bucket_id
            when 'report-pdfs' then rep.report_id::text
            when 'payment-receipts' then pr.id::text
            when 'blog-sources' then blog.blog_id::text
            else null
          end as tied_entity_id,
          rep.report_id,
          rep.report_status,
          pr.id as payment_id,
          pr.status as payment_status,
          blog.blog_id,
          blog.blog_title
        from storage.objects o
        left join lateral (
          select
            ra.report_id,
            r.title as report_title,
            r.status as report_status
          from public.report_assets ra
          left join public.reports r on r.id = ra.report_id
          where ra.storage_path = o.name
          limit 1
        ) rep on o.bucket_id = 'report-pdfs'
        left join public.payment_requests pr
          on o.bucket_id = 'payment-receipts' and pr.receipt_storage_path = o.name
        left join public.profiles pr_profile on pr_profile.id = pr.user_id
        left join lateral (
          select
            bp.id as blog_id,
            bp.title as blog_title
          from public.blog_posts bp,
            lateral jsonb_array_elements(coalesce(bp.sources, '[]'::jsonb)) elem
          where elem->>'url' like '%' || o.name
          limit 1
        ) blog on o.bucket_id = 'blog-sources'
        where o.bucket_id in ('report-pdfs', 'payment-receipts', 'blog-sources')
      ) base
    ) row
  ) rows;

  return coalesce(result, '[]'::jsonb);
end;
$$;



-- =============================================================================
-- SECTION: 20260528170000_popular_reports_by_sales.sql
-- =============================================================================

-- Public catalogue: top published reports by sales (purchases + approved report payments).

create or replace function public.popular_reports_by_sales(p_limit int default 12)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  with sales as (
    select report_id, count(*)::bigint as sales_count
    from (
      select report_id
      from public.purchases
      where report_id is not null
      union all
      select report_id
      from public.payment_requests
      where kind = 'report'
        and status = 'approved'
        and report_id is not null
    ) sold
    group by report_id
  ),
  ranked as (
    select
      r.id,
      r.slug,
      r.title,
      coalesce(s.sales_count, 0) as sales_count
    from public.reports r
    left join sales s on s.report_id = r.id
    where r.status = 'published'
    order by coalesce(s.sales_count, 0) desc, r.view_count desc, r.published_at desc nulls last
    limit greatest(1, least(coalesce(p_limit, 12), 24))
  )
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', id,
        'slug', slug,
        'title', title,
        'sales_count', sales_count
      )
    ),
    '[]'::jsonb
  )
  from ranked;
$$;

revoke all on function public.popular_reports_by_sales(int) from public;
grant execute on function public.popular_reports_by_sales(int) to anon, authenticated;

comment on function public.popular_reports_by_sales(int) is
  'Returns top published reports by purchase count (purchases + approved report payment_requests).';



-- =============================================================================
-- SECTION: 20260528180000_corporate_messages.sql
-- =============================================================================

-- Corporate services contact form (homepage) â†’ staff inbox on admin overview.

create table if not exists public.corporate_messages (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  email text not null,
  subject text not null,
  body text not null,
  status text not null default 'new' check (status in ('new', 'read')),
  read_at timestamptz,
  read_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);

create index if not exists corporate_messages_created_idx on public.corporate_messages (created_at desc);
create index if not exists corporate_messages_status_idx on public.corporate_messages (status) where status = 'new';

alter table public.corporate_messages enable row level security;

drop policy if exists "corporate_messages_insert_public" on public.corporate_messages;
create policy "corporate_messages_insert_public"
  on public.corporate_messages for insert
  to anon, authenticated
  with check (
    char_length(trim(name)) >= 1
    and char_length(trim(email)) >= 3
    and char_length(trim(subject)) >= 1
    and char_length(trim(body)) >= 1
    and status = 'new'
  );

drop policy if exists "corporate_messages_select_staff" on public.corporate_messages;
create policy "corporate_messages_select_staff"
  on public.corporate_messages for select
  to authenticated
  using (public.is_staff());

drop policy if exists "corporate_messages_update_staff" on public.corporate_messages;
create policy "corporate_messages_update_staff"
  on public.corporate_messages for update
  to authenticated
  using (public.is_staff())
  with check (public.is_staff());

comment on table public.corporate_messages is
  'Inbound corporate / B2B contact requests from the public homepage form.';



-- =============================================================================
-- SECTION: 20260528190000_payment_notifications.sql
-- =============================================================================

-- In-app notifications for payment requests + helper for staff/user alerts.

create table if not exists public.in_app_notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  category text not null default 'payment' check (category in ('payment', 'system')),
  title text not null,
  body text not null,
  href text,
  entity_type text,
  entity_id uuid,
  read_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists in_app_notifications_user_unread_idx
  on public.in_app_notifications (user_id, created_at desc)
  where read_at is null;

create index if not exists in_app_notifications_user_created_idx
  on public.in_app_notifications (user_id, created_at desc);

alter table public.in_app_notifications enable row level security;

drop policy if exists "in_app_notifications_select_own" on public.in_app_notifications;
create policy "in_app_notifications_select_own"
  on public.in_app_notifications for select
  to authenticated
  using (user_id = auth.uid());

drop policy if exists "in_app_notifications_update_own" on public.in_app_notifications;
create policy "in_app_notifications_update_own"
  on public.in_app_notifications for update
  to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

-- Inserts only via security definer triggers / RPCs below.

create or replace function public.payment_request_item_label(p_kind text, p_report_id uuid, p_sector_id uuid)
returns text
language sql
stable
set search_path = public
as $$
  select case
    when p_kind = 'report' then coalesce((select title from public.reports where id = p_report_id), 'Report')
    when p_kind = 'sector_subscription' then coalesce((select name from public.sectors where id = p_sector_id), 'Sector subscription')
    else p_kind
  end;
$$;

create or replace function public.trg_notify_staff_new_payment_request()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_label text;
  v_amount text;
begin
  v_label := public.payment_request_item_label(NEW.kind, NEW.report_id, NEW.sector_id);
  v_amount := trim(to_char(NEW.amount_cents / 100.0, '999999990.99')) || ' ' || coalesce(NEW.currency, 'DZD');

  insert into public.in_app_notifications (user_id, category, title, body, href, entity_type, entity_id)
  select
    p.id,
    'payment',
    'Nouvelle demande de paiement',
    'Un client a envoyÃ© un reÃ§u pour Â« ' || v_label || ' Â» (' || v_amount || '). Ã€ traiter dans la file des paiements.',
    '/admin/payments',
    'payment_request',
    NEW.id
  from public.profiles p
  where p.app_role in ('admin', 'editor');

  return NEW;
end;
$$;

create or replace function public.trg_notify_user_payment_reviewed()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_label text;
  v_title text;
  v_body text;
begin
  if OLD.status is distinct from 'pending' or NEW.status not in ('approved', 'rejected') then
    return NEW;
  end if;

  v_label := public.payment_request_item_label(NEW.kind, NEW.report_id, NEW.sector_id);

  if NEW.status = 'approved' then
    v_title := 'Paiement approuvÃ©';
    v_body := 'Votre paiement pour Â« ' || v_label || ' Â» a Ã©tÃ© approuvÃ©. Vous avez maintenant accÃ¨s â€” consultez votre bibliothÃ¨que.';
  else
    v_title := 'Paiement refusÃ©';
    v_body := 'Votre paiement pour Â« ' || v_label || ' Â» n''a pas Ã©tÃ© approuvÃ©.';
    if NEW.admin_note is not null and length(trim(NEW.admin_note)) > 0 then
      v_body := v_body || ' Note: ' || NEW.admin_note;
    end if;
  end if;

  insert into public.in_app_notifications (user_id, category, title, body, href, entity_type, entity_id)
  values (
    NEW.user_id,
    'payment',
    v_title,
    v_body,
    '/dashboard/payments',
    'payment_request',
    NEW.id
  );

  return NEW;
end;
$$;

drop trigger if exists trg_payment_requests_notify_staff on public.payment_requests;
create trigger trg_payment_requests_notify_staff
  after insert on public.payment_requests
  for each row
  execute function public.trg_notify_staff_new_payment_request();

drop trigger if exists trg_payment_requests_notify_user on public.payment_requests;
create trigger trg_payment_requests_notify_user
  after update of status on public.payment_requests
  for each row
  execute function public.trg_notify_user_payment_reviewed();

comment on table public.in_app_notifications is
  'Per-user inbox (admins + clients). Payment triggers populate rows; emails sent via payment-notify edge function.';



-- =============================================================================
-- SECTION: 20260529100000_payment_notify_staff_rpc.sql
-- =============================================================================

-- Allow authenticated clients to resolve staff emails for payment notification emails (EmailJS from browser).
-- Returns only email + locale for admin/editor profiles.

create or replace function public.list_payment_notify_staff()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  result jsonb;
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'email',
        coalesce(nullif(trim(p.notification_email), ''), au.email::text),
        'locale',
        coalesce(nullif(trim(p.locale), ''), 'en')
      )
    ),
    '[]'::jsonb
  )
  into result
  from public.profiles p
  join auth.users au on au.id = p.id
  where p.app_role in ('admin', 'editor')
    and coalesce(nullif(trim(p.notification_email), ''), au.email::text) is not null;

  return result;
end;
$$;

revoke all on function public.list_payment_notify_staff() from public;
grant execute on function public.list_payment_notify_staff() to authenticated;

-- Resolve notify email for a user (self or staff reading client on payment review).
create or replace function public.get_payment_notify_email(p_user_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email text;
  v_locale text;
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;

  if auth.uid() <> p_user_id and not public.is_staff() then
    raise exception 'forbidden';
  end if;

  select
    coalesce(nullif(trim(p.notification_email), ''), au.email::text),
    coalesce(nullif(trim(p.locale), ''), 'en')
  into v_email, v_locale
  from public.profiles p
  join auth.users au on au.id = p.id
  where p.id = p_user_id;

  if v_email is null then
    return null;
  end if;

  return jsonb_build_object('email', v_email, 'locale', v_locale);
end;
$$;

revoke all on function public.get_payment_notify_email(uuid) from public;
grant execute on function public.get_payment_notify_email(uuid) to authenticated;



-- =============================================================================
-- SECTION: 20260529120000_payment_sector_bundle.sql
-- =============================================================================

-- One payment_request row for multi-sector checkout (sector_bundle).

alter table public.payment_requests
  add column if not exists bundle_sector_ids uuid[];

alter table public.payment_requests drop constraint if exists payment_requests_kind_check;
alter table public.payment_requests drop constraint if exists payment_requests_check;

alter table public.payment_requests
  add constraint payment_requests_check check (
    kind in ('report', 'sector_subscription', 'sector_bundle')
    and (
    (kind = 'report' and report_id is not null and sector_id is null and bundle_sector_ids is null)
    or (
      kind = 'sector_subscription'
      and sector_id is not null
      and report_id is null
      and bundle_sector_ids is null
    )
    or (
      kind = 'sector_bundle'
      and report_id is null
      and sector_id is null
      and bundle_sector_ids is not null
      and cardinality(bundle_sector_ids) >= 1
    )
    )
  );

comment on column public.payment_requests.bundle_sector_ids is
  'For kind=sector_bundle: all sector UUIDs included in one combined payment.';

create or replace function public.payment_request_item_label(
  p_kind text,
  p_report_id uuid,
  p_sector_id uuid,
  p_bundle_sector_ids uuid[] default null
)
returns text
language sql
stable
set search_path = public
as $$
  select case
    when p_kind = 'report' then coalesce((select title from public.reports where id = p_report_id), 'Report')
    when p_kind = 'sector_subscription' then coalesce((select name from public.sectors where id = p_sector_id), 'Sector subscription')
    when p_kind = 'sector_bundle' then
      'Sector bundle (' || coalesce(cardinality(p_bundle_sector_ids), 0)::text || ' sectors)'
    else p_kind
  end;
$$;

create or replace function public.trg_notify_staff_new_payment_request()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_label text;
  v_amount text;
begin
  v_label := public.payment_request_item_label(NEW.kind, NEW.report_id, NEW.sector_id, NEW.bundle_sector_ids);
  v_amount := trim(to_char(NEW.amount_cents / 100.0, '999999990.99')) || ' ' || coalesce(NEW.currency, 'DZD');

  insert into public.in_app_notifications (user_id, category, title, body, href, entity_type, entity_id)
  select
    p.id,
    'payment',
    'Nouvelle demande de paiement',
    'Un client a envoyÃ© un reÃ§u pour Â« ' || v_label || ' Â» (' || v_amount || '). Ã€ traiter dans la file des paiements.',
    '/admin/payments',
    'payment_request',
    NEW.id
  from public.profiles p
  where p.app_role in ('admin', 'editor');

  return NEW;
end;
$$;

create or replace function public.trg_notify_user_payment_reviewed()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_label text;
  v_amount text;
  v_title text;
  v_body text;
begin
  if OLD.status is not distinct from NEW.status then
    return NEW;
  end if;
  if NEW.status not in ('approved', 'rejected') then
    return NEW;
  end if;

  v_label := public.payment_request_item_label(NEW.kind, NEW.report_id, NEW.sector_id, NEW.bundle_sector_ids);
  v_amount := trim(to_char(NEW.amount_cents / 100.0, '999999990.99')) || ' ' || coalesce(NEW.currency, 'DZD');

  if NEW.status = 'approved' then
    v_title := 'Paiement validÃ©';
    v_body := 'Votre paiement pour Â« ' || v_label || ' Â» (' || v_amount || ') a Ã©tÃ© validÃ©.';
  else
    v_title := 'Paiement refusÃ©';
    v_body := 'Votre paiement pour Â« ' || v_label || ' Â» (' || v_amount || ') n''a pas pu Ãªtre validÃ©.';
    if NEW.admin_note is not null and trim(NEW.admin_note) <> '' then
      v_body := v_body || ' Note : ' || NEW.admin_note;
    end if;
  end if;

  insert into public.in_app_notifications (user_id, category, title, body, href, entity_type, entity_id)
  values (NEW.user_id, 'payment', v_title, v_body, '/profile', 'payment_request', NEW.id);

  return NEW;
end;
$$;



-- =============================================================================
-- SECTION: 20260530120000_fix_sector_cancel_expiry.sql
-- =============================================================================

-- Sector cancel: set expiry in the past so client and has_report_entitlement agree immediately
-- (expires_at = now() can still look active when client clock lags the server).

create or replace function public.cancel_my_sector_access(p_entitlement_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'Not authenticated';
  end if;
  if p_entitlement_id is null then
    raise exception 'Entitlement id required';
  end if;
  update public.user_report_entitlements
  set
    expires_at = now() - interval '1 second',
    notes = trim(both from coalesce(notes, '') || ' Â· Canceled by account holder ' || to_char(now(), 'YYYY-MM-DD'))
  where id = p_entitlement_id
    and user_id = uid
    and sector_id is not null
    and (expires_at is null or expires_at > now());
  if not found then
    raise exception 'Active sector subscription not found';
  end if;
end;
$$;



-- =============================================================================
-- SECTION: 20260531120000_rag_match_chunks.sql
-- =============================================================================

-- RAG similarity search over report_chunks (pgvector cosine distance).

create index if not exists report_chunks_embedding_hnsw_idx
  on public.report_chunks
  using hnsw (embedding vector_cosine_ops);

create or replace function public.match_report_chunks(
  query_embedding vector(1536),
  match_count int default 8,
  filter_report_ids uuid[] default null
)
returns table (
  id uuid,
  report_id uuid,
  chunk_index int,
  content text,
  similarity float
)
language sql
stable
security invoker
set search_path = public
as $$
  select
    rc.id,
    rc.report_id,
    rc.chunk_index,
    rc.content,
    (1 - (rc.embedding <=> query_embedding))::float as similarity
  from public.report_chunks rc
  where rc.embedding is not null
    and (
      filter_report_ids is null
      or cardinality(filter_report_ids) = 0
      or rc.report_id = any(filter_report_ids)
    )
  order by rc.embedding <=> query_embedding
  limit greatest(match_count, 1);
$$;

revoke all on function public.match_report_chunks(vector, int, uuid[]) from public;
grant execute on function public.match_report_chunks(vector, int, uuid[]) to authenticated;



-- =============================================================================
-- SECTION: 20260531130000_fix_match_report_chunks_service_role.sql
-- =============================================================================

-- Backend RAG calls match_report_chunks with the service_role key (not authenticated).
-- Previous migration only granted EXECUTE to authenticated â†’ PostgREST 500/permission errors.

create or replace function public.match_report_chunks(
  query_embedding vector(1536),
  match_count int default 8,
  filter_report_ids uuid[] default null
)
returns table (
  id uuid,
  report_id uuid,
  chunk_index int,
  content text,
  similarity float
)
language sql
stable
security definer
set search_path = public
as $$
  select
    rc.id,
    rc.report_id,
    rc.chunk_index,
    rc.content,
    (1 - (rc.embedding <=> query_embedding))::float as similarity
  from public.report_chunks rc
  where rc.embedding is not null
    and (
      filter_report_ids is null
      or cardinality(filter_report_ids) = 0
      or rc.report_id = any(filter_report_ids)
    )
  order by rc.embedding <=> query_embedding
  limit greatest(match_count, 1);
$$;

revoke all on function public.match_report_chunks(vector, int, uuid[]) from public;
revoke all on function public.match_report_chunks(vector, int, uuid[]) from authenticated;
grant execute on function public.match_report_chunks(vector, int, uuid[]) to service_role;



-- =============================================================================
-- SECTION: 20260531140000_ai_platform_settings.sql
-- =============================================================================

-- AI assistant configuration (admin-editable) + public limits for signed-in users.

insert into public.platform_settings (key, value)
values (
  'ai_settings',
  '{
    "chat_enabled": true,
    "groq_chat_model": "",
    "temperature": 0.3,
    "rag_top_k": 8,
    "rag_max_context_chars": 24000,
    "web_search_enabled": true,
    "web_search_max_results": 6,
    "web_search_max_context_chars": 12000,
    "charts_enabled": true,
    "message_limits": {
      "default": 15,
      "simple": 50,
      "premium": 500,
      "corporate": null
    }
  }'::jsonb
)
on conflict (key) do nothing;

insert into public.platform_settings (key, value)
values (
  'ai_user_limits',
  '{
    "chat_enabled": true,
    "message_limits": {
      "default": 15,
      "simple": 50,
      "premium": 500,
      "corporate": null
    }
  }'::jsonb
)
on conflict (key) do nothing;

drop policy if exists "platform_settings_public_read" on public.platform_settings;
create policy "platform_settings_public_read"
  on public.platform_settings for select
  to anon, authenticated
  using (key in ('bank_rib', 'ai_user_limits'));


