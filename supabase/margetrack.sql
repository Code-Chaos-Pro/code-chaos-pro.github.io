-- MargeTrack : une ligne par compte, lisible et modifiable seulement par son propriétaire.
-- À exécuter une fois dans Supabase (SQL Editor). Peut être relancé sans risque.
create table if not exists public.margetrack_donnees (
  compte  uuid primary key references auth.users (id) on delete cascade,
  donnees jsonb not null default '{}'::jsonb,
  maj     timestamptz not null default now(),
  constraint margetrack_taille check (pg_column_size(donnees) < 2000000)
);

alter table public.margetrack_donnees enable row level security;

revoke all on public.margetrack_donnees from anon;
grant select, insert, update, delete on public.margetrack_donnees to authenticated;

drop policy if exists "margetrack lire" on public.margetrack_donnees;
drop policy if exists "margetrack ajouter" on public.margetrack_donnees;
drop policy if exists "margetrack modifier" on public.margetrack_donnees;
drop policy if exists "margetrack supprimer" on public.margetrack_donnees;

create policy "margetrack lire"      on public.margetrack_donnees for select to authenticated using (compte = (select auth.uid()));
create policy "margetrack ajouter"   on public.margetrack_donnees for insert to authenticated with check (compte = (select auth.uid()));
create policy "margetrack modifier"  on public.margetrack_donnees for update to authenticated using (compte = (select auth.uid())) with check (compte = (select auth.uid()));
create policy "margetrack supprimer" on public.margetrack_donnees for delete to authenticated using (compte = (select auth.uid()));
