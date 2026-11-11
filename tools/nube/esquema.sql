-- Esquema de la nube de Path Overflow (T238). Se ejecuta en el SQL Editor del proyecto.
-- Se puede volver a ejecutar sin perder datos: crea lo que falte y repone las reglas.
--
-- Una fila por pieza guardada de cada cuenta: un personaje, el alijo o la clasificación.
-- `data` es el JSON de la pieza tal como está en el dispositivo; lo demás es lo que se
-- enseña sin abrirla (SavePackage.piece): versión del formato, sello de sincronización,
-- resumen y huella.

create table if not exists public.piezas (
	user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
	kind text not null check (kind in ('character', 'stash', 'ladder')),
	id text not null check (char_length(id) between 1 and 64),
	version integer not null default 1,
	revision integer not null default 0,
	updated_at bigint not null default 0,
	device_id text not null default '',
	device_name text not null default '',
	summary jsonb not null default '{}'::jsonb,
	hash text not null default '',
	data jsonb not null,
	saved_at timestamptz not null default now(),
	primary key (user_id, kind, id),
	-- Tope por pieza: un personaje pesa unos 40 KB; 2 MB sobran y cortan los abusos.
	constraint piezas_tamano check (pg_column_size(data) <= 2097152)
);

-- Sin esto la tabla quedaría abierta a cualquiera con la clave pública.
alter table public.piezas enable row level security;

-- Cada cuenta solo ve, escribe y borra sus propias piezas.
drop policy if exists "piezas: solo lo mio" on public.piezas;
create policy "piezas: solo lo mio" on public.piezas
	for all
	to authenticated
	using ((select auth.uid()) = user_id)
	with check ((select auth.uid()) = user_id);

-- Tope de piezas por cuenta (unos 60 personajes entre todos los dispositivos).
create or replace function public.piezas_tope() returns trigger
language plpgsql security invoker set search_path = '' as $$
begin
	-- (Sin contar la propia pieza: al sustituirla también pasa por aquí.)
	if (select count(*) from public.piezas
			where user_id = new.user_id and not (kind = new.kind and id = new.id)) >= 64 then
		raise exception 'demasiadas piezas' using errcode = 'P0001';
	end if;
	return new;
end;
$$;

drop trigger if exists piezas_tope on public.piezas;
create trigger piezas_tope before insert on public.piezas
	for each row execute function public.piezas_tope();

-- «Borrar mi cuenta y mis datos de la nube» (T241), desde el juego:
--   POST /rest/v1/rpc/borrar_mi_cuenta   (con la sesión de quien la pide)
-- Borra la cuenta de quien llama y, por el «on delete cascade», todas sus piezas.
-- Corre con permisos de dueño (hace falta para tocar auth.users), así que solo borra
-- la fila de auth.uid(): nadie puede borrar la cuenta de otro. Sin sesión no hace nada.
create or replace function public.borrar_mi_cuenta() returns void
language plpgsql security definer set search_path = '' as $$
begin
	if auth.uid() is null then
		raise exception 'sin sesion' using errcode = '28000';
	end if;
	delete from auth.users where id = auth.uid();
end;
$$;

revoke all on function public.borrar_mi_cuenta() from public, anon;
grant execute on function public.borrar_mi_cuenta() to authenticated;
