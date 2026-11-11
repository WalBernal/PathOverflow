-- Tabla de la prueba pequeña de T236 (tools/prueba_nube.gd): una fila por cuenta.
-- Se ejecuta una vez en el SQL Editor del proyecto. Se puede borrar después con:
--   drop table if exists public.prueba;

create table if not exists public.prueba (
	user_id uuid primary key references auth.users (id) on delete cascade,
	nota text not null default '',
	updated_at timestamptz not null default now()
);

-- Sin esto la tabla quedaría abierta a cualquiera con la clave pública.
alter table public.prueba enable row level security;

-- Cada cuenta solo ve y escribe su propia fila.
drop policy if exists "prueba: solo lo mio" on public.prueba;
create policy "prueba: solo lo mio" on public.prueba
	for all
	to authenticated
	using ((select auth.uid()) = user_id)
	with check ((select auth.uid()) = user_id);
