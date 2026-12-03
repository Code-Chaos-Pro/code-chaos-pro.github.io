-- Rôles : nom, couleur, logos, badge affiché ou non, droits. Les comptes reçoivent un ou plusieurs rôles.
-- À exécuter une fois dans Supabase (SQL Editor). Peut être relancé sans risque.
-- Suppose que public.profils a les colonnes id (= auth.users.id) et pseudo, et que mon_profil() renvoie « dev ».

create table if not exists public.roles (
  id       uuid primary key default gen_random_uuid(),
  nom      text not null check (char_length(nom) between 1 and 30),
  couleur  text not null default '#f59e0b' check (couleur ~ '^#[0-9a-fA-F]{6}$'),
  icones   text[] not null default '{}',
  afficher boolean not null default true,
  droits   text[] not null default '{}',
  cree     timestamptz not null default now()
);
create table if not exists public.roles_comptes (
  compte uuid not null references auth.users (id) on delete cascade,
  role   uuid not null references public.roles (id) on delete cascade,
  primary key (compte, role)
);
alter table public.roles enable row level security;
alter table public.roles_comptes enable row level security;
revoke all on public.roles, public.roles_comptes from anon, authenticated; -- tout passe par les fonctions ci-dessous

-- Le statut de créateur vient de mon_profil() (la colonne « dev » qu'utilise le site), pas d'une colonne de profils.
create or replace function public.est_createur() returns boolean
language plpgsql security definer set search_path = public as $$
begin
  return coalesce((select m.dev from public.mon_profil() m limit 1), false);
end $$;

create or replace function public.a_droit(le_droit text) returns boolean
language sql stable security definer set search_path = public as $$
  select public.est_createur() or exists (
    select 1 from public.roles_comptes rc join public.roles r on r.id = rc.role
    where rc.compte = (select auth.uid()) and le_droit = any (r.droits))
$$;

create or replace function public.mes_droits() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'createur', public.est_createur(),
    'droits', coalesce((select jsonb_agg(distinct d) from public.roles_comptes rc
       join public.roles r on r.id = rc.role, unnest(r.droits) d where rc.compte = (select auth.uid())), '[]'::jsonb))
$$;

create or replace function public.roles_lister() returns table (id uuid, nom text, couleur text, icones text[], afficher boolean, droits text[], membres bigint)
language plpgsql stable security definer set search_path = public as $$
begin
  if not (public.a_droit('gerer_roles') or public.a_droit('attribuer_roles')) then raise exception 'interdit'; end if;
  return query select r.id, r.nom, r.couleur, r.icones, r.afficher, r.droits, (select count(*) from public.roles_comptes rc where rc.role = r.id)
    from public.roles r order by r.cree;
end $$;

create or replace function public.roles_comptes_lister() returns table (compte uuid, role uuid)
language plpgsql stable security definer set search_path = public as $$
begin
  if not (public.a_droit('gerer_roles') or public.a_droit('attribuer_roles')) then raise exception 'interdit'; end if;
  return query select rc.compte, rc.role from public.roles_comptes rc;
end $$;

create or replace function public.role_enregistrer(p_id uuid, p_nom text, p_couleur text, p_icones text[], p_afficher boolean, p_droits text[]) returns uuid
language plpgsql security definer set search_path = public as $$
declare valides text[] := array['acces_sites','acces_logiciels','acces_jeux','gerer_roles','attribuer_roles','tickets','avis','moderation_comptes'];
        l_id uuid;
begin
  if not public.a_droit('gerer_roles') then raise exception 'interdit'; end if;
  if exists (select 1 from unnest(p_droits) d where d <> all (valides)) then raise exception 'droit inconnu'; end if;
  -- Seul le créateur donne la gestion des rôles (pas d'escalade de droits).
  if not public.est_createur() and (p_droits && array['gerer_roles','attribuer_roles']) then raise exception 'interdit'; end if;
  if p_id is null then
    insert into public.roles (nom, couleur, icones, afficher, droits) values (btrim(p_nom), p_couleur, p_icones, p_afficher, p_droits) returning id into l_id;
  else
    update public.roles set nom = btrim(p_nom), couleur = p_couleur, icones = p_icones, afficher = p_afficher, droits = p_droits where id = p_id returning id into l_id;
  end if;
  return l_id;
end $$;

create or replace function public.role_supprimer(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.a_droit('gerer_roles') then raise exception 'interdit'; end if;
  delete from public.roles where id = p_id;
end $$;

create or replace function public.roles_attribuer(le_compte uuid, les_roles uuid[]) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.a_droit('attribuer_roles') and not public.a_droit('gerer_roles') then raise exception 'interdit'; end if;
  if not public.est_createur() and exists (select 1 from public.roles r where r.id = any (les_roles) and r.droits && array['gerer_roles','attribuer_roles']) then raise exception 'interdit'; end if;
  delete from public.roles_comptes where compte = le_compte;
  insert into public.roles_comptes (compte, role) select le_compte, r.id from public.roles r where r.id = any (les_roles);
end $$;

-- Public : seulement les rôles dont le badge est affiché, pour les pseudonymes demandés (100 au plus).
create or replace function public.roles_badges(pseudos text[]) returns table (pseudo text, nom text, couleur text, icones text[])
language sql stable security definer set search_path = public as $$
  select p.pseudo, r.nom, r.couleur, r.icones
  from public.profils p join public.roles_comptes rc on rc.compte = p.id join public.roles r on r.id = rc.role
  where r.afficher and p.pseudo = any (pseudos[1:100]) order by r.cree
$$;

revoke all on function public.est_createur(), public.a_droit(text), public.mes_droits(), public.roles_lister(), public.roles_comptes_lister(),
  public.role_enregistrer(uuid, text, text, text[], boolean, text[]), public.role_supprimer(uuid), public.roles_attribuer(uuid, uuid[]), public.roles_badges(text[]) from public;
grant execute on function public.mes_droits(), public.roles_badges(text[]) to anon, authenticated;
grant execute on function public.est_createur(), public.a_droit(text), public.roles_lister(), public.roles_comptes_lister(),
  public.role_enregistrer(uuid, text, text, text[], boolean, text[]), public.role_supprimer(uuid), public.roles_attribuer(uuid, uuid[]) to authenticated;
