-- Clasificación en línea de Path Overflow (T246). Se ejecuta en el SQL Editor del
-- proyecto, después de esquema.sql. Se puede repetir sin perder datos.
--
--   perfiles       el nombre público de cada cuenta (el que se ve en la clasificación)
--   marcas         la mejor marca de cada cuenta en cada tabla y con cada clase
--   clasificacion  lo que lee el juego: las marcas con su nombre público
--   puesto()       en qué puesto queda una marca
--
-- Tablas («board»): 'waves' (banco de oleadas: más oleadas y, a igualdad, menos tiempo)
-- y 'boss:<tipo>' (tiempo contra un jefe: menos es mejor).

create table if not exists public.perfiles (
	user_id uuid primary key default auth.uid() references auth.users (id) on delete cascade,
	-- (Qué letras valen lo decide el juego, OnlineLadder.check_name: aquí solo el largo y
	-- que no traiga caracteres de control ni de marcado.)
	nombre text not null check (char_length(nombre) between 2 and 20 and nombre !~ '[[:cntrl:]<>&]'),
	updated_at timestamptz not null default now()
);

-- Dos cuentas no pueden llamarse igual (sin distinguir mayúsculas).
create unique index if not exists perfiles_nombre_unico on public.perfiles (lower(nombre));

alter table public.perfiles enable row level security;

-- Los nombres públicos los ve cualquiera con cuenta; cada uno solo escribe el suyo.
drop policy if exists "perfiles: se ven" on public.perfiles;
create policy "perfiles: se ven" on public.perfiles
	for select to authenticated using (true);
drop policy if exists "perfiles: escribo el mio" on public.perfiles;
create policy "perfiles: escribo el mio" on public.perfiles
	for insert to authenticated with check ((select auth.uid()) = user_id);
drop policy if exists "perfiles: cambio el mio" on public.perfiles;
create policy "perfiles: cambio el mio" on public.perfiles
	for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

create table if not exists public.marcas (
	user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
	board text not null check (board = 'waves' or board ~ '^boss:[a-z0-9_]{1,40}$'),
	class_id text not null check (char_length(class_id) between 1 and 40),
	personaje text not null check (char_length(personaje) between 1 and 24),
	nivel integer not null check (nivel between 1 and 100),
	waves integer not null default 0,
	seconds real not null,
	created_at timestamptz not null default now(),
	primary key (user_id, board, class_id),
	-- Lo imposible no entra: una oleada no dura menos de 2 s (la primera sale a los 3)
	-- y un jefe no cae en menos de 5.
	constraint marcas_posibles check (
		(board = 'waves' and waves between 1 and 500 and seconds >= waves * 2.0 and seconds <= 86400)
		or (board <> 'waves' and waves = 0 and seconds >= 5.0 and seconds <= 86400))
);

alter table public.marcas enable row level security;

-- Las marcas las ve cualquiera con cuenta; cada uno solo escribe las suyas.
drop policy if exists "marcas: se ven" on public.marcas;
create policy "marcas: se ven" on public.marcas
	for select to authenticated using (true);
drop policy if exists "marcas: escribo las mias" on public.marcas;
create policy "marcas: escribo las mias" on public.marcas
	for insert to authenticated with check ((select auth.uid()) = user_id);
drop policy if exists "marcas: cambio las mias" on public.marcas;
create policy "marcas: cambio las mias" on public.marcas
	for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

-- Una marca solo sustituye a la anterior si es mejor (el juego puede reenviarlas todas
-- las veces que quiera).
create or replace function public.marcas_solo_mejora() returns trigger
language plpgsql security invoker set search_path = '' as $$
begin
	if new.board = 'waves' then
		if new.waves < old.waves or (new.waves = old.waves and new.seconds >= old.seconds) then
			return null;
		end if;
	elsif new.seconds >= old.seconds then
		return null;
	end if;
	new.created_at := now();
	return new;
end;
$$;

drop trigger if exists marcas_solo_mejora on public.marcas;
create trigger marcas_solo_mejora before update on public.marcas
	for each row execute function public.marcas_solo_mejora();

-- Lo que lee el juego. Con los permisos de quien pregunta (security_invoker): valen las
-- reglas de arriba. `mio` marca las filas de quien pregunta.
create or replace view public.clasificacion with (security_invoker = true) as
	select m.board, m.class_id, coalesce(p.nombre, 'Anónimo') as nombre, m.personaje, m.nivel,
		m.waves, m.seconds, m.created_at, (m.user_id = (select auth.uid())) as mio
	from public.marcas m
	left join public.perfiles p on p.user_id = m.user_id;

grant select on public.clasificacion to authenticated;
revoke all on public.clasificacion from anon;

-- Puesto de una marca en su tabla (1 = la mejor). `p_class` vacío = todas las clases.
create or replace function public.puesto(p_board text, p_class text, p_waves integer, p_seconds real) returns integer
language sql stable security invoker set search_path = '' as $$
	select 1 + count(*)::integer from public.marcas m
	where m.board = p_board
		and (p_class = '' or m.class_id = p_class)
		and case when p_board = 'waves'
			then m.waves > p_waves or (m.waves = p_waves and m.seconds < p_seconds)
			else m.seconds < p_seconds end;
$$;

revoke all on function public.puesto(text, text, integer, real) from public, anon;
grant execute on function public.puesto(text, text, integer, real) to authenticated;
