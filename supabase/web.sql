-- Web de Rofy Studios: inscripciones, ideas y votos.
-- Esquema privado "web": la página solo puede llamar a las funciones public.web_*.
-- Se puede volver a ejecutar sin perder datos.
create schema if not exists web;
revoke all on schema web from public, anon, authenticated;

create table if not exists web.inscripciones (
  id uuid primary key default gen_random_uuid(),
  correo text not null unique check (length(correo) between 6 and 200),
  juegos text[] not null,
  pruebas text[] not null,
  android boolean not null default false,
  origen text,
  creado timestamptz not null default now(),
  actualizado timestamptz not null default now()
);
create table if not exists web.ideas (
  id uuid primary key default gen_random_uuid(),
  juego text not null check (juego in ('rummiando','maxima-categoria','robots')),
  tipo text not null check (tipo in ('mejora','molestia','pagaria')),
  texto text not null check (length(texto) between 10 and 400),
  estado text not null default 'nueva'
    check (estado in ('nueva','publicada','aprobada','en-demo','lista','descartada')),
  creado timestamptz not null default now()
);
create table if not exists web.votos (
  idea uuid not null references web.ideas(id) on delete cascade,
  votante uuid not null,
  creado timestamptz not null default now(),
  primary key (idea, votante)
);
-- Freno contra abuso: guarda una huella de la conexión, nunca la dirección IP.
create table if not exists web.sal (id boolean primary key default true check (id), valor uuid not null default gen_random_uuid());
insert into web.sal default values on conflict do nothing;
create table if not exists web.uso (huella text not null, accion text not null, momento timestamptz not null default now());
create index if not exists uso_idx on web.uso (huella, accion, momento);
create index if not exists ideas_idx on web.ideas (juego, estado);

alter table web.inscripciones enable row level security;
alter table web.ideas enable row level security;
alter table web.votos enable row level security;
alter table web.sal enable row level security;
alter table web.uso enable row level security;

create or replace function web.frenar(p_accion text, p_max int) returns void
language plpgsql security definer set search_path = '' as $$
declare h text;
begin
  h := md5(coalesce(split_part(nullif(current_setting('request.headers', true), '')::json->>'x-forwarded-for', ',', 1), 'sin-dato')
       || (select valor::text from web.sal));
  delete from web.uso where momento < now() - interval '1 day';
  if (select count(*) from web.uso where huella = h and accion = p_accion and momento > now() - interval '1 hour') >= p_max then
    raise exception 'demasiados_intentos';
  end if;
  insert into web.uso (huella, accion) values (h, p_accion);
end $$;

create or replace function public.web_inscribir(p_correo text, p_juegos text[], p_pruebas text[], p_android boolean, p_origen text default null)
returns text language plpgsql security definer set search_path = '' as $$
declare c text := lower(trim(p_correo));
begin
  if c is null or c !~ '^[^@\s]+@[^@\s]+\.[^@\s]{2,}$' or length(c) > 200 then raise exception 'correo_invalido'; end if;
  if coalesce(cardinality(p_juegos), 0) = 0 or not p_juegos <@ array['rummiando','maxima-categoria','robots'] then raise exception 'juegos_invalidos'; end if;
  if coalesce(cardinality(p_pruebas), 0) = 0 or not p_pruebas <@ array['demo','cerrada','abierta'] then raise exception 'pruebas_invalidas'; end if;
  perform web.frenar('inscribir', 10);
  -- Si el correo ya estaba, solo se suman opciones: nadie puede quitarle nada a otra persona.
  insert into web.inscripciones as i (correo, juegos, pruebas, android, origen)
  values (c, array(select distinct unnest(p_juegos)), array(select distinct unnest(p_pruebas)), coalesce(p_android, false), left(p_origen, 60))
  on conflict (correo) do update set
    juegos = array(select distinct unnest(i.juegos || excluded.juegos)),
    pruebas = array(select distinct unnest(i.pruebas || excluded.pruebas)),
    android = i.android or excluded.android,
    actualizado = now();
  return 'ok';
end $$;

create or replace function public.web_proponer(p_juego text, p_tipo text, p_texto text)
returns text language plpgsql security definer set search_path = '' as $$
begin
  if p_juego is null or p_juego not in ('rummiando','maxima-categoria','robots') then raise exception 'juego_invalido'; end if;
  if p_tipo is null or p_tipo not in ('mejora','molestia','pagaria') then raise exception 'tipo_invalido'; end if;
  if p_texto is null or length(trim(p_texto)) not between 10 and 400 then raise exception 'texto_invalido'; end if;
  perform web.frenar('proponer', 6);
  insert into web.ideas (juego, tipo, texto) values (p_juego, p_tipo, trim(p_texto));
  return 'ok';
end $$;

-- Solo se ven las ideas que Rofy Studios ya revisó.
create or replace function public.web_ideas(p_juego text, p_votante uuid default null)
returns table (id uuid, tipo text, texto text, estado text, votos bigint, votada boolean)
language sql stable security definer set search_path = '' as $$
  select i.id, i.tipo, i.texto, i.estado, count(v.votante), coalesce(bool_or(v.votante = p_votante), false)
  from web.ideas i left join web.votos v on v.idea = i.id
  where i.juego = p_juego and i.estado in ('publicada','aprobada','en-demo','lista')
  group by i.id order by count(v.votante) desc, i.creado desc limit 50
$$;

create or replace function public.web_votar(p_idea uuid, p_votante uuid)
returns bigint language plpgsql security definer set search_path = '' as $$
begin
  if p_votante is null or not exists (select 1 from web.ideas where id = p_idea and estado = 'publicada') then raise exception 'idea_invalida'; end if;
  perform web.frenar('votar', 60);
  insert into web.votos (idea, votante) values (p_idea, p_votante) on conflict do nothing;
  return (select count(*) from web.votos where idea = p_idea);
end $$;

revoke all on function web.frenar(text, int) from public, anon, authenticated;
revoke all on function public.web_inscribir(text, text[], text[], boolean, text) from public;
revoke all on function public.web_proponer(text, text, text) from public;
revoke all on function public.web_ideas(text, uuid) from public;
revoke all on function public.web_votar(uuid, uuid) from public;
grant execute on function public.web_inscribir(text, text[], text[], boolean, text) to anon, authenticated;
grant execute on function public.web_proponer(text, text, text) to anon, authenticated;
grant execute on function public.web_ideas(text, uuid) to anon, authenticated;
grant execute on function public.web_votar(uuid, uuid) to anon, authenticated;
