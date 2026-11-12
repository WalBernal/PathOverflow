-- Amigos de Path Overflow (T264). Se ejecuta en el SQL Editor del proyecto, después de
-- esquema.sql y clasificacion.sql. Se puede repetir sin perder datos.
--
--   codigos_amigo  el código de amigo de cada cuenta (el que se le da a quien quieras)
--   amistades      quién es amigo de quién (una fila por sentido) y a quién ha bloqueado cada uno
--   presencia      qué está haciendo cada cuenta ahora mismo (lo ven solo sus amigos)
--   invitaciones   «únete a mi partida», de un amigo a otro; caducan a los 3 minutos
--
-- Ninguna tabla se puede leer ni escribir directamente: todo pasa por las funciones de
-- abajo, que solo enseñan a cada cuenta lo de sus amigos. Dos cuentas son amigas cuando
-- cada una tiene su fila hacia la otra y ninguna está bloqueada. Para serlo, una manda
-- una solicitud (con el código de amigo de la otra, o con el nombre de su personaje) y la
-- otra la acepta: nadie se hace amigo tuyo sin que digas que sí.
--   solicitudes    las solicitudes de amistad sin contestar

create table if not exists public.codigos_amigo (
	user_id uuid primary key references auth.users (id) on delete cascade,
	-- 8 letras y cifras sin las que se confunden (I, O, 0, 1).
	codigo text not null unique check (codigo ~ '^[A-HJ-NP-Z2-9]{8}$'),
	created_at timestamptz not null default now()
);

create table if not exists public.amistades (
	user_id uuid not null references auth.users (id) on delete cascade,
	otro_id uuid not null references auth.users (id) on delete cascade,
	bloqueado boolean not null default false,
	created_at timestamptz not null default now(),
	primary key (user_id, otro_id),
	constraint amistades_no_yo check (user_id <> otro_id)
);

create index if not exists amistades_otro on public.amistades (otro_id);

create table if not exists public.presencia (
	user_id uuid primary key references auth.users (id) on delete cascade,
	nombre text not null default '' check (char_length(nombre) <= 24 and nombre !~ '[[:cntrl:]<>&]'),
	estado text not null default '' check (char_length(estado) <= 80 and estado !~ '[[:cntrl:]<>&]'),
	sala text not null default '' check (sala ~ '^[A-Z0-9-]{0,24}$'),
	version text not null default '' check (char_length(version) <= 16),
	updated_at timestamptz not null default now()
);

create table if not exists public.invitaciones (
	de uuid not null references auth.users (id) on delete cascade,
	para uuid not null references auth.users (id) on delete cascade,
	sala text not null check (sala ~ '^[A-Z0-9-]{1,24}$'),
	created_at timestamptz not null default now(),
	primary key (de, para)
);

create index if not exists invitaciones_para on public.invitaciones (para);

-- Solicitudes de amistad sin contestar: `de` quiere ser amigo de `para`.
create table if not exists public.solicitudes (
	de uuid not null references auth.users (id) on delete cascade,
	para uuid not null references auth.users (id) on delete cascade,
	created_at timestamptz not null default now(),
	primary key (de, para),
	constraint solicitudes_no_yo check (de <> para)
);

create index if not exists solicitudes_para on public.solicitudes (para);
create index if not exists presencia_nombre on public.presencia (lower(nombre));

-- Sin reglas de acceso y sin permisos: nadie las toca si no es por las funciones.
alter table public.codigos_amigo enable row level security;
alter table public.amistades enable row level security;
alter table public.presencia enable row level security;
alter table public.invitaciones enable row level security;
alter table public.solicitudes enable row level security;
revoke all on public.codigos_amigo, public.amistades, public.presencia, public.invitaciones, public.solicitudes from anon, authenticated;

-- Mi código de amigo (se crea la primera vez). Con p_nuevo, lo cambia por otro: el
-- anterior deja de valer (quien ya era amigo lo sigue siendo).
create or replace function public.amigo_codigo(p_nuevo boolean default false) returns text
language plpgsql security definer set search_path = '' as $$
declare
	yo uuid := auth.uid();
	v text;
	b bytea;
begin
	if yo is null then
		raise exception 'sin sesion' using errcode = '28000';
	end if;
	if not p_nuevo then
		select codigo into v from public.codigos_amigo where user_id = yo;
		if v is not null then
			return v;
		end if;
	end if;
	loop
		-- (Los 8 últimos bytes de un uuid al azar: 5 bits de cada uno.)
		b := uuid_send(gen_random_uuid());
		select string_agg(substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789', 1 + (get_byte(b, 7 + i) % 32), 1), '')
			into v from generate_series(1, 8) as i;
		begin
			insert into public.codigos_amigo (user_id, codigo) values (yo, v)
				on conflict (user_id) do update set codigo = excluded.codigo, created_at = now();
			return v;
		exception when unique_violation then
			null;   -- ese código ya lo tiene otra cuenta: otro
		end;
	end loop;
end;
$$;

-- (Interna.) Hace amigas a dos cuentas y borra las solicitudes entre ellas. 'ok' o
-- 'lleno' (alguna de las dos tiene 100 amigos).
create or replace function public.amigo_unir_interno(yo uuid, otro uuid) returns text
language plpgsql security definer set search_path = '' as $$
begin
	if (select count(*) from public.amistades where user_id = yo and not bloqueado) >= 100
			or (select count(*) from public.amistades where user_id = otro and not bloqueado) >= 100 then
		return 'lleno';
	end if;
	delete from public.solicitudes where (de = yo and para = otro) or (de = otro and para = yo);
	insert into public.amistades (user_id, otro_id, bloqueado) values (yo, otro, false)
		on conflict (user_id, otro_id) do update set bloqueado = false;
	insert into public.amistades (user_id, otro_id, bloqueado) values (otro, yo, false)
		on conflict (user_id, otro_id) do update set bloqueado = false;
	return 'ok';
end;
$$;

-- (Interna.) Manda una solicitud de amistad de `yo` a `otro`. Devuelve 'enviada', 'ok'
-- (él ya me lo había pedido: quedáis amigos), 'ya' (ya lo erais), 'tu', 'pendiente' (ya
-- se la mandé), 'muchas' (tengo 30 sin contestar) o 'lleno'. Si esa cuenta me tiene
-- bloqueado dice 'enviada' y no manda nada: no se nota la diferencia.
create or replace function public.amigo_pedir_interno(yo uuid, otro uuid) returns text
language plpgsql security definer set search_path = '' as $$
begin
	if otro = yo then
		return 'tu';
	end if;
	if exists (select 1 from public.amistades where user_id = yo and otro_id = otro and not bloqueado)
			and exists (select 1 from public.amistades where user_id = otro and otro_id = yo and not bloqueado) then
		return 'ya';
	end if;
	if exists (select 1 from public.amistades where user_id = otro and otro_id = yo and bloqueado) then
		return 'enviada';
	end if;
	if exists (select 1 from public.solicitudes where de = otro and para = yo) then
		return public.amigo_unir_interno(yo, otro);
	end if;
	if exists (select 1 from public.solicitudes where de = yo and para = otro) then
		return 'pendiente';
	end if;
	if (select count(*) from public.solicitudes where de = yo) >= 30 then
		return 'muchas';
	end if;
	-- (Si le tenía bloqueado, pedirle amistad le desbloquea.)
	delete from public.amistades where user_id = yo and otro_id = otro and bloqueado;
	insert into public.solicitudes (de, para) values (yo, otro);
	return 'enviada';
end;
$$;

-- Pide amistad a quien tiene ese código de amigo. Lo que devuelve amigo_pedir_interno,
-- o 'no_existe'.
create or replace function public.amigo_agregar(p_codigo text) returns text
language plpgsql security definer set search_path = '' as $$
declare
	yo uuid := auth.uid();
	otro uuid;
begin
	if yo is null then
		raise exception 'sin sesion' using errcode = '28000';
	end if;
	select user_id into otro from public.codigos_amigo
		where codigo = upper(regexp_replace(left(coalesce(p_codigo, ''), 40), '[^A-Za-z0-9]', '', 'g'));
	if otro is null then
		return 'no_existe';
	end if;
	return public.amigo_pedir_interno(yo, otro);
end;
$$;

-- Pide amistad por nombre: el del personaje con el que esa cuenta jugó por última vez
-- o su nombre público de la clasificación (sin distinguir mayúsculas). Lo que devuelve
-- amigo_pedir_interno, 'no_existe' o 'varios' (hay más de una cuenta con ese nombre:
-- hace falta el código).
create or replace function public.amigo_agregar_nombre(p_nombre text) returns text
language plpgsql security definer set search_path = '' as $$
declare
	yo uuid := auth.uid();
	buscado text := lower(btrim(left(coalesce(p_nombre, ''), 24)));
	otros uuid[];
begin
	if yo is null then
		raise exception 'sin sesion' using errcode = '28000';
	end if;
	if char_length(buscado) < 2 then
		return 'no_existe';
	end if;
	select array_agg(distinct u.user_id) into otros from (
		select user_id from public.presencia where lower(nombre) = buscado
		union
		select user_id from public.perfiles where lower(nombre) = buscado
	) u where u.user_id <> yo;
	if otros is null then
		return 'no_existe';
	end if;
	if array_length(otros, 1) > 1 then
		return 'varios';
	end if;
	return public.amigo_pedir_interno(yo, otros[1]);
end;
$$;

-- Contesta la solicitud de amistad de esa cuenta: 'ok' (aceptada), 'rechazada', 'lleno'
-- o 'no_existe' (no había ninguna). Quien la mandó no recibe aviso del rechazo.
create or replace function public.amigo_responder(p_id uuid, p_aceptar boolean) returns text
language plpgsql security definer set search_path = '' as $$
declare
	yo uuid := auth.uid();
begin
	if yo is null then
		raise exception 'sin sesion' using errcode = '28000';
	end if;
	if not exists (select 1 from public.solicitudes where de = p_id and para = yo) then
		return 'no_existe';
	end if;
	if not p_aceptar then
		delete from public.solicitudes where de = p_id and para = yo;
		return 'rechazada';
	end if;
	return public.amigo_unir_interno(yo, p_id);
end;
$$;

-- Deja de ser amigo de esa cuenta (en los dos sentidos).
create or replace function public.amigo_quitar(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
	yo uuid := auth.uid();
begin
	if yo is null then
		raise exception 'sin sesion' using errcode = '28000';
	end if;
	delete from public.amistades where not bloqueado
		and ((user_id = yo and otro_id = p_id) or (user_id = p_id and otro_id = yo));
	delete from public.invitaciones where (de = yo and para = p_id) or (de = p_id and para = yo);
	-- (También retira la solicitud que le hubiera mandado.)
	delete from public.solicitudes where de = yo and para = p_id;
end;
$$;

-- Bloquea a esa cuenta (deja de ser amiga y no puede volver a añadirme) o, con
-- p_bloquear en false, la desbloquea (no vuelve a ser amiga sola).
create or replace function public.amigo_bloquear(p_id uuid, p_bloquear boolean default true) returns void
language plpgsql security definer set search_path = '' as $$
declare
	yo uuid := auth.uid();
begin
	if yo is null then
		raise exception 'sin sesion' using errcode = '28000';
	end if;
	if p_id = yo or (not exists (select 1 from public.amistades
			where (user_id = yo and otro_id = p_id) or (user_id = p_id and otro_id = yo))
			and not exists (select 1 from public.solicitudes
			where (de = yo and para = p_id) or (de = p_id and para = yo))) then
		return;   -- solo se bloquea a quien es amigo, me lo ha pedido o me tiene bloqueado
	end if;
	if p_bloquear then
		delete from public.amistades where user_id = p_id and otro_id = yo and not bloqueado;
		insert into public.amistades (user_id, otro_id, bloqueado) values (yo, p_id, true)
			on conflict (user_id, otro_id) do update set bloqueado = true;
		delete from public.invitaciones where (de = yo and para = p_id) or (de = p_id and para = yo);
		delete from public.solicitudes where (de = yo and para = p_id) or (de = p_id and para = yo);
	else
		delete from public.amistades where user_id = yo and otro_id = p_id and bloqueado;
	end if;
end;
$$;

-- Invita a un amigo a mi partida (el código de sala). False si no es mi amigo.
create or replace function public.amigo_invitar(p_id uuid, p_sala text) returns boolean
language plpgsql security definer set search_path = '' as $$
declare
	yo uuid := auth.uid();
begin
	if yo is null then
		raise exception 'sin sesion' using errcode = '28000';
	end if;
	if not exists (select 1 from public.amistades where user_id = yo and otro_id = p_id and not bloqueado)
			or not exists (select 1 from public.amistades where user_id = p_id and otro_id = yo and not bloqueado) then
		return false;
	end if;
	delete from public.invitaciones where de = yo and created_at < now() - interval '3 minutes';
	insert into public.invitaciones (de, para, sala) values (yo, p_id, p_sala)
		on conflict (de, para) do update set sala = excluded.sala, created_at = now();
	return true;
end;
$$;

-- El latido: apunta qué estoy haciendo y devuelve lo de mis amigos. El juego lo llama
-- cada medio minuto; quien lleva 90 s sin llamarlo cuenta como desconectado. Con
-- p_conectado en false (al cerrar sesión) me apunta como desconectado.
--   {amigos: [{id, nombre, conectado, estado, sala, version}],
--    bloqueados: [{id, nombre}], invitaciones: [{id, nombre, sala}]}
create or replace function public.amigos_latido(p_nombre text, p_estado text, p_sala text, p_version text,
	p_conectado boolean default true) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
	yo uuid := auth.uid();
	cuando timestamptz := case when p_conectado then now() else now() - interval '1 hour' end;
begin
	if yo is null then
		raise exception 'sin sesion' using errcode = '28000';
	end if;
	insert into public.presencia (user_id, nombre, estado, sala, version, updated_at)
		values (yo, left(coalesce(p_nombre, ''), 24), left(coalesce(p_estado, ''), 80), coalesce(p_sala, ''), left(coalesce(p_version, ''), 16), cuando)
		on conflict (user_id) do update set nombre = excluded.nombre, estado = excluded.estado, sala = excluded.sala,
			version = excluded.version, updated_at = excluded.updated_at;
	return jsonb_build_object(
		'amigos', coalesce((
			select jsonb_agg(jsonb_build_object(
					'id', t.otro_id, 'nombre', t.nombre, 'conectado', t.conectado,
					'estado', case when t.conectado then t.estado else '' end,
					'sala', case when t.conectado then t.sala else '' end,
					'version', case when t.conectado then t.version else '' end)
				order by t.conectado desc, lower(t.nombre))
			from (
				select a.otro_id, coalesce(pf.nombre, nullif(pr.nombre, ''), 'Sin nombre') as nombre,
					coalesce(pr.updated_at > now() - interval '90 seconds', false) as conectado,
					coalesce(pr.estado, '') as estado, coalesce(pr.sala, '') as sala, coalesce(pr.version, '') as version
				from public.amistades a
				join public.amistades b on b.user_id = a.otro_id and b.otro_id = a.user_id and not b.bloqueado
				left join public.perfiles pf on pf.user_id = a.otro_id
				left join public.presencia pr on pr.user_id = a.otro_id
				where a.user_id = yo and not a.bloqueado
			) t), '[]'::jsonb),
		'bloqueados', coalesce((
			select jsonb_agg(jsonb_build_object('id', a.otro_id, 'nombre', coalesce(pf.nombre, nullif(pr.nombre, ''), 'Sin nombre'))
				order by a.created_at)
			from public.amistades a
			left join public.perfiles pf on pf.user_id = a.otro_id
			left join public.presencia pr on pr.user_id = a.otro_id
			where a.user_id = yo and a.bloqueado), '[]'::jsonb),
		'invitaciones', coalesce((
			select jsonb_agg(jsonb_build_object('id', i.de, 'nombre', coalesce(pf.nombre, nullif(pr.nombre, ''), 'Sin nombre'), 'sala', i.sala)
				order by i.created_at)
			from public.invitaciones i
			join public.amistades a on a.user_id = yo and a.otro_id = i.de and not a.bloqueado
			join public.amistades b on b.user_id = i.de and b.otro_id = yo and not b.bloqueado
			left join public.perfiles pf on pf.user_id = i.de
			left join public.presencia pr on pr.user_id = i.de
			where i.para = yo and i.created_at > now() - interval '3 minutes'), '[]'::jsonb),
		'solicitudes', coalesce((
			select jsonb_agg(jsonb_build_object('id', s.de, 'nombre', coalesce(pf.nombre, nullif(pr.nombre, ''), 'Sin nombre'))
				order by s.created_at)
			from public.solicitudes s
			left join public.perfiles pf on pf.user_id = s.de
			left join public.presencia pr on pr.user_id = s.de
			where s.para = yo), '[]'::jsonb),
		'enviadas', coalesce((
			select jsonb_agg(jsonb_build_object('id', s.para, 'nombre', coalesce(pf.nombre, nullif(pr.nombre, ''), 'Sin nombre'))
				order by s.created_at)
			from public.solicitudes s
			left join public.perfiles pf on pf.user_id = s.para
			left join public.presencia pr on pr.user_id = s.para
			where s.de = yo), '[]'::jsonb));
end;
$$;

-- Las internas no las llama nadie desde fuera: solo las funciones de arriba.
revoke all on function public.amigo_unir_interno(uuid, uuid) from public, anon, authenticated;
revoke all on function public.amigo_pedir_interno(uuid, uuid) from public, anon, authenticated;
revoke all on function public.amigo_agregar_nombre(text) from public, anon;
revoke all on function public.amigo_responder(uuid, boolean) from public, anon;
grant execute on function public.amigo_agregar_nombre(text) to authenticated;
grant execute on function public.amigo_responder(uuid, boolean) to authenticated;
revoke all on function public.amigo_codigo(boolean) from public, anon;
revoke all on function public.amigo_agregar(text) from public, anon;
revoke all on function public.amigo_quitar(uuid) from public, anon;
revoke all on function public.amigo_bloquear(uuid, boolean) from public, anon;
revoke all on function public.amigo_invitar(uuid, text) from public, anon;
revoke all on function public.amigos_latido(text, text, text, text, boolean) from public, anon;
grant execute on function public.amigo_codigo(boolean) to authenticated;
grant execute on function public.amigo_agregar(text) to authenticated;
grant execute on function public.amigo_quitar(uuid) to authenticated;
grant execute on function public.amigo_bloquear(uuid, boolean) to authenticated;
grant execute on function public.amigo_invitar(uuid, text) to authenticated;
grant execute on function public.amigos_latido(text, text, text, text, boolean) to authenticated;
