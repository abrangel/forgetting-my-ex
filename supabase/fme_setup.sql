-- ============================================================
-- Forgetting My Ex — desahogo público (GitHub Pages + Supabase)
-- Pegar TODO en Supabase Dashboard → SQL Editor → Run.
-- ANTES de ejecutar: cambia 'CAMBIA-ESTA-CLAVE-DE-MODERACION'
-- por una clave tuya (solo tú la sabrás; se guarda su hash).
-- Seguro: RLS activo, anon NO toca tablas directo, solo RPCs.
-- ============================================================
create extension if not exists pgcrypto;

create table if not exists public.fme_posts (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(),
  nickname text not null,
  ex_nickname text not null,
  avatar text not null,
  destination text not null,
  ritual text not null,
  body text not null check (char_length(body) between 1 and 500),
  status text not null default 'published'
    check (status in ('published','pending','hidden','deleted')),
  author_hash text not null,
  report_count int not null default 0
);
create table if not exists public.fme_reactions (
  post_id uuid not null references public.fme_posts(id) on delete cascade,
  kind text not null check (kind in ('entiendo','abrazo')),
  client_hash text not null,
  created_at timestamptz not null default now(),
  primary key (post_id, kind, client_hash)
);
create table if not exists public.fme_reports (
  post_id uuid not null references public.fme_posts(id) on delete cascade,
  client_hash text not null,
  created_at timestamptz not null default now(),
  primary key (post_id, client_hash)
);
create table if not exists public.fme_config (
  key text primary key, value text not null
);
insert into public.fme_config(key,value) values
 ('admin_key_hash', encode(digest('CAMBIA-ESTA-CLAVE-DE-MODERACION','sha256'),'hex'))
on conflict (key) do update set value = excluded.value;

alter table public.fme_posts enable row level security;
alter table public.fme_reactions enable row level security;
alter table public.fme_reports enable row level security;
alter table public.fme_config enable row level security;
revoke all on public.fme_posts, public.fme_reactions,
              public.fme_reports, public.fme_config
  from anon, authenticated;

-- ---------- publicar (filtro en servidor) ----------
create or replace function public.fme_publish(
  p_body text, p_destination text, p_ritual text,
  p_ex_nickname text, p_avatar text, p_age_confirmed boolean,
  p_client_hash text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare
  v_body text := trim(coalesce(p_body,''));
  v_status text := 'published';
  v_nick text; v_id uuid; v_today int; w text; i int := 0;
begin
  if not coalesce(p_age_confirmed,false) then
    return jsonb_build_object('status','blocked','reason','edad'); end if;
  if char_length(v_body) < 1 or char_length(v_body) > 500 then
    return jsonb_build_object('status','blocked','reason','largo'); end if;
  if p_destination not in ('paris','venecia','galapagos','nueva-york',
       'guayaquil','machu-picchu','en-casa')
     or p_ritual not in ('botella','mural','banca','candado')
     or p_ex_nickname not in ('El Innombrable','La Innombrable',
       'El Fantasma','La Fantasma','El Visto','La Vista',
       'Quien tú sabes')
     or p_avatar not in ('humano','angel','demonio','vampiro',
       'hada','robot','felino','fantasma')
     or coalesce(p_client_hash,'') = '' then
    return jsonb_build_object('status','blocked','reason','opciones'); end if;

  -- autolesión: no se guarda ni se publica
  if v_body ~* '(suicid|matarme|quitarme la vida|no quiero vivir|autolesi|hacerme daño|cortarme|acabar con mi vida)' then
    return jsonb_build_object('status','selfharm'); end if;
  -- datos personales / enlaces / amenazas: bloqueado
  if v_body ~* '([a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}|https?://|www\.|@[a-z0-9_.]{2,})'
     or v_body ~ '(\+?\d[\d\s().-]{6,}\d)'
     or v_body ~* '(te voy a matar|voy a matarte|te mato|te voy a golpear|te encontraré|se donde vives|sé dónde vives)' then
    return jsonb_build_object('status','blocked','reason','filtro'); end if;
  -- posible nombre propio (mayúscula a mitad de frase): a revisión
  foreach w in array regexp_split_to_array(v_body,'\s+') loop
    i := i + 1;
    if i > 1 and w ~ '^[A-ZÁÉÍÓÚÑ][a-záéíóúñ]{2,}$'
       and w not in ('París','Venecia','Galápagos','York','Guayaquil',
                     'Machu','Picchu','Dios','Ecuador') then
      v_status := 'pending';
    end if;
  end loop;

  select count(*) into v_today from public.fme_posts
   where author_hash = p_client_hash
     and created_at >= date_trunc('day', now())
     and status in ('published','pending');
  if v_today >= 3 then
    return jsonb_build_object('status','rate_limited'); end if;

  v_nick := (array['Luna','Río','Brisa','Fénix','Alba','Eco','Niebla',
    'Coral','Vela','Raíz','Marea','Ceniza','Jardín','Trueno','Papel'])
    [1 + floor(random()*15)::int]
    || '-' || (100 + floor(random()*900)::int)::text;

  insert into public.fme_posts(nickname,ex_nickname,avatar,
    destination,ritual,body,status,author_hash)
  values (v_nick,p_ex_nickname,p_avatar,p_destination,p_ritual,
    v_body,v_status,p_client_hash) returning id into v_id;
  return jsonb_build_object('status',v_status,'id',v_id,'nickname',v_nick);
end $$;

-- ---------- listar últimos 20 por lugar ----------
create or replace function public.fme_list(p_destination text)
returns jsonb language sql security definer
set search_path = public as $$
  select coalesce(jsonb_agg(x order by x.created_at desc),'[]'::jsonb)
  from (
    select p.id, p.created_at, p.nickname, p.ex_nickname, p.avatar,
           p.destination, p.ritual, p.body,
           (select count(*) from public.fme_reactions r
             where r.post_id=p.id and r.kind='entiendo') as entiendo,
           (select count(*) from public.fme_reactions r
             where r.post_id=p.id and r.kind='abrazo') as abrazo
    from public.fme_posts p
    where p.status='published' and p.destination=p_destination
    order by p.created_at desc limit 20
  ) x;
$$;

create or replace function public.fme_react(
  p_post uuid, p_kind text, p_client_hash text)
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
  if p_kind not in ('entiendo','abrazo')
     or coalesce(p_client_hash,'')='' then
    return jsonb_build_object('status','blocked'); end if;
  insert into public.fme_reactions(post_id,kind,client_hash)
  select p_post,p_kind,p_client_hash
   where exists (select 1 from public.fme_posts
                  where id=p_post and status='published')
  on conflict do nothing;
  return jsonb_build_object('status','ok');
end $$;

create or replace function public.fme_report(
  p_post uuid, p_client_hash text)
returns jsonb language plpgsql security definer
set search_path = public as $$
declare v_new int;
begin
  if coalesce(p_client_hash,'')='' then
    return jsonb_build_object('status','blocked'); end if;
  insert into public.fme_reports(post_id,client_hash)
  select p_post,p_client_hash
   where exists (select 1 from public.fme_posts
                  where id=p_post and status='published')
  on conflict do nothing;
  if found then
    update public.fme_posts
       set report_count = report_count + 1,
           status = case when report_count + 1 >= 3
                         then 'hidden' else status end
     where id = p_post returning report_count into v_new;
  end if;
  return jsonb_build_object('status','ok');
end $$;

create or replace function public.fme_delete_own(
  p_post uuid, p_client_hash text)
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
  update public.fme_posts set status='deleted'
   where id=p_post and author_hash=p_client_hash;
  return jsonb_build_object('status',
    case when found then 'ok' else 'blocked' end);
end $$;

-- ---------- moderación (solo con tu clave) ----------
create or replace function public.fme_admin_ok(p_key text)
returns boolean language sql security definer
set search_path = public as $$
  select exists (select 1 from public.fme_config
    where key='admin_key_hash'
      and value = encode(digest(coalesce(p_key,''),'sha256'),'hex'));
$$;

create or replace function public.fme_moderation_list(p_key text)
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
  if not public.fme_admin_ok(p_key) then
    return jsonb_build_object('status','blocked'); end if;
  return jsonb_build_object('status','ok','posts', coalesce((
    select jsonb_agg(x order by x.created_at desc) from (
      select id,created_at,nickname,ex_nickname,destination,ritual,
             body,status,report_count
      from public.fme_posts
      where status in ('pending','hidden')
      order by created_at desc limit 50) x),'[]'::jsonb));
end $$;

create or replace function public.fme_moderate(
  p_key text, p_post uuid, p_action text)
returns jsonb language plpgsql security definer
set search_path = public as $$
begin
  if not public.fme_admin_ok(p_key)
     or p_action not in ('approve','delete') then
    return jsonb_build_object('status','blocked'); end if;
  update public.fme_posts
     set status = case p_action when 'approve'
                    then 'published' else 'deleted' end,
         report_count = case p_action when 'approve'
                    then 0 else report_count end
   where id = p_post;
  return jsonb_build_object('status','ok');
end $$;

grant execute on function public.fme_publish(text,text,text,text,text,boolean,text),
  public.fme_list(text), public.fme_react(uuid,text,text),
  public.fme_report(uuid,text), public.fme_delete_own(uuid,text),
  public.fme_moderation_list(text), public.fme_moderate(text,uuid,text)
  to anon, authenticated;
revoke execute on function public.fme_admin_ok(text) from anon, authenticated;
