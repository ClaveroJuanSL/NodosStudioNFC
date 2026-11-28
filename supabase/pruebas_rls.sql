-- ─────────────────────────────────────────────────────────────────
-- pruebas_rls.sql — Prueba automática de aislamiento entre locales (paso 4).
--
-- Cómo correrlo: Supabase → SQL Editor → pegar TODO → Run. Muestra una tabla
-- con cada prueba y "OK" o "FALLA". Correrlo después de schema.sql, panel.sql,
-- fotos.sql, tema.sql, aislamiento.sql y local.sql.
-- (En el aviso del editor elegí "Run without RLS": la tabla de resultados es
-- solo de la prueba y se borra con el ROLLBACK.)
--
-- ES SEGURO: todo ocurre dentro de una transacción que termina en ROLLBACK.
-- Los usuarios, locales y platos de prueba NO quedan guardados, y no toca tus
-- datos reales (usa ids propios).
--
-- Cómo funciona: crea dos usuarios (A y B) con un local cada uno, y se
-- "disfraza" de cada uno (set role authenticated + el JWT con su id, igual
-- que hace Supabase cuando alguien llama a la API). Después intenta cosas
-- permitidas (el control: tienen que funcionar) y prohibidas (tienen que fallar).
-- ─────────────────────────────────────────────────────────────────

begin;

-- Resultado de cada prueba (tabla común, no temporal: los roles de prueba tienen que
-- poder verla; desaparece con el ROLLBACK final). Los roles necesitan poder escribirla.
create table public.zz_resultados (prueba text, ok boolean, cuando timestamptz default clock_timestamp());
grant all on public.zz_resultados to anon, authenticated;

-- Intenta ejecutar una sentencia COMO el rol actual. Devuelve cuántas filas
-- afectó/devolvió, o -1 si Postgres la rechazó (permiso, RLS, CHECK, FK...).
create function public.zz_intentar(consulta text) returns integer
language plpgsql as $$
declare filas integer;
begin
  execute consulta;
  get diagnostics filas = row_count;
  return filas;
exception when others then
  return -1;
end $$;

-- ─── Datos de prueba (como dueño de la base) ─────────────────────
-- Usuarios: A = ...aaa1, B = ...aaa2.  Locales: A = ...bbb1, B = ...bbb2,
-- C = ...bbb3 (pausado, de nadie).
insert into auth.users (id, email) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1', 'a@prueba.test'),
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa2', 'b@prueba.test');

insert into public.restaurantes (id, slug, nombre, activo) values
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1', 'prueba-a', 'Local A', true),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2', 'prueba-b', 'Local B', true),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb3', 'prueba-c', 'Local C (pausado)', false);

insert into public.categorias (id, restaurante_id, nombre) values
  ('cccccccc-cccc-4ccc-8ccc-ccccccccccc1', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1', 'Cat A'),
  ('cccccccc-cccc-4ccc-8ccc-ccccccccccc2', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2', 'Cat B'),
  ('cccccccc-cccc-4ccc-8ccc-ccccccccccc3', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb3', 'Cat C');

insert into public.productos (id, restaurante_id, categoria_id, nombre, precio) values
  ('dddddddd-dddd-4ddd-8ddd-ddddddddddd1', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1', 'cccccccc-cccc-4ccc-8ccc-ccccccccccc1', 'Plato A', 100),
  ('dddddddd-dddd-4ddd-8ddd-ddddddddddd2', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2', 'cccccccc-cccc-4ccc-8ccc-ccccccccccc2', 'Plato B', 200),
  ('dddddddd-dddd-4ddd-8ddd-ddddddddddd3', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb3', 'cccccccc-cccc-4ccc-8ccc-ccccccccccc3', 'Plato C', 300);

insert into public.miembros (usuario_id, restaurante_id) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'),
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa2', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2');

-- ═════════════════════════════════════════════════════════════════
-- 1) VISITANTE ANÓNIMO (el que mira el menú sin loguearse)
-- ═════════════════════════════════════════════════════════════════
set local role anon;

insert into public.zz_resultados (prueba, ok)
select 'anon ve los locales activos (A y B)', count(*) = 2
from public.restaurantes where slug in ('prueba-a', 'prueba-b');

insert into public.zz_resultados (prueba, ok)
select 'anon NO ve el local pausado', count(*) = 0
from public.restaurantes where slug = 'prueba-c';

insert into public.zz_resultados (prueba, ok)
select 'anon NO ve platos de un local pausado', count(*) = 0
from public.productos where id = 'dddddddd-dddd-4ddd-8ddd-ddddddddddd3';

insert into public.zz_resultados values ('anon NO puede leer miembros',
  public.zz_intentar('select 1 from public.miembros') = -1);
insert into public.zz_resultados values ('anon NO puede crear categorías',
  public.zz_intentar($q$insert into public.categorias (restaurante_id, nombre)
    values ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1', 'hack')$q$) = -1);
insert into public.zz_resultados values ('anon NO puede editar platos',
  public.zz_intentar($q$update public.productos set precio = 1$q$) <= 0);
insert into public.zz_resultados values ('anon NO puede borrar platos',
  public.zz_intentar($q$delete from public.productos$q$) <= 0);

reset role;

-- ═════════════════════════════════════════════════════════════════
-- 2) USUARIO A (dueño del local A)
-- ═════════════════════════════════════════════════════════════════
set local role authenticated;
select set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1', true);
select set_config('request.jwt.claims',
  '{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1","role":"authenticated"}', true);

-- Controles positivos: lo permitido tiene que funcionar.
insert into public.zz_resultados values ('A puede editar el precio de SU plato',
  public.zz_intentar($q$update public.productos set precio = 111
    where id = 'dddddddd-dddd-4ddd-8ddd-ddddddddddd1'$q$) = 1);
insert into public.zz_resultados values ('A puede crear una categoría en SU local',
  public.zz_intentar($q$insert into public.categorias (restaurante_id, nombre)
    values ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1', 'Nueva A')$q$) = 1);
insert into public.zz_resultados values ('A puede crear un plato en SU categoría',
  public.zz_intentar($q$insert into public.productos (restaurante_id, categoria_id, nombre, precio)
    values ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1', 'cccccccc-cccc-4ccc-8ccc-ccccccccccc1', 'Nuevo A', 5)$q$) = 1);
insert into public.zz_resultados values ('A puede poner una foto de SU carpeta',
  public.zz_intentar($q$update public.productos
    set foto_url = 'https://x.supabase.co/storage/v1/object/public/menu/bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1/f.webp'
    where id = 'dddddddd-dddd-4ddd-8ddd-ddddddddddd1'$q$) = 1);
insert into public.zz_resultados values ('A puede subir una foto a SU carpeta (Storage)',
  public.zz_intentar($q$insert into storage.objects (bucket_id, name)
    values ('menu', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1/prueba.webp')$q$) = 1);

-- Lo que veo.
insert into public.zz_resultados
select 'A ve en miembros SOLO su propio vínculo', count(*) = 1, clock_timestamp()
from public.miembros;

insert into public.zz_resultados
select 'A NO ve el local pausado de otro', count(*) = 0, clock_timestamp()
from public.restaurantes where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb3';

-- Lo prohibido: tocar el local B.
insert into public.zz_resultados values ('A NO puede editar platos de B (0 filas)',
  public.zz_intentar($q$update public.productos set precio = 1
    where restaurante_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2'$q$) = 0);
insert into public.zz_resultados values ('A NO puede borrar platos de B (0 filas)',
  public.zz_intentar($q$delete from public.productos
    where restaurante_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2'$q$) = 0);
insert into public.zz_resultados values ('A NO puede editar categorías de B (0 filas)',
  public.zz_intentar($q$update public.categorias set nombre = 'hack'
    where restaurante_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2'$q$) = 0);
insert into public.zz_resultados values ('A NO puede borrar categorías de B (0 filas)',
  public.zz_intentar($q$delete from public.categorias
    where restaurante_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2'$q$) = 0);
insert into public.zz_resultados values ('A NO puede crear categorías en B',
  public.zz_intentar($q$insert into public.categorias (restaurante_id, nombre)
    values ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2', 'hack')$q$) = -1);
insert into public.zz_resultados values ('A NO puede crear platos en B',
  public.zz_intentar($q$insert into public.productos (restaurante_id, categoria_id, nombre, precio)
    values ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2', 'cccccccc-cccc-4ccc-8ccc-ccccccccccc2', 'hack', 1)$q$) = -1);

-- Trucos más finos.
insert into public.zz_resultados values ('A NO puede colgar un plato suyo de una categoría de B',
  public.zz_intentar($q$insert into public.productos (restaurante_id, categoria_id, nombre, precio)
    values ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1', 'cccccccc-cccc-4ccc-8ccc-ccccccccccc2', 'hack', 1)$q$) = -1);
insert into public.zz_resultados values ('A NO puede mover su plato a una categoría de B',
  public.zz_intentar($q$update public.productos
    set categoria_id = 'cccccccc-cccc-4ccc-8ccc-ccccccccccc2'
    where id = 'dddddddd-dddd-4ddd-8ddd-ddddddddddd1'$q$) = -1);
insert into public.zz_resultados values ('A NO puede "regalar" su plato a B (cambiar restaurante_id)',
  public.zz_intentar($q$update public.productos
    set restaurante_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2'
    where id = 'dddddddd-dddd-4ddd-8ddd-ddddddddddd1'$q$) = -1);
insert into public.zz_resultados values ('A NO puede usar una foto de la carpeta de B (aislamiento.sql)',
  public.zz_intentar($q$update public.productos
    set foto_url = 'https://x.supabase.co/storage/v1/object/public/menu/bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2/f.webp'
    where id = 'dddddddd-dddd-4ddd-8ddd-ddddddddddd1'$q$) = -1);
insert into public.zz_resultados values ('A NO puede subir fotos a la carpeta de B (Storage)',
  public.zz_intentar($q$insert into storage.objects (bucket_id, name)
    values ('menu', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2/hack.webp')$q$) = -1);

-- Cosas que nadie puede hacer desde la API.
insert into public.zz_resultados values ('A NO puede vincularse a otro local (insert en miembros)',
  public.zz_intentar($q$insert into public.miembros (usuario_id, restaurante_id)
    values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2')$q$) = -1);
insert into public.zz_resultados values ('A NO puede crear locales',
  public.zz_intentar($q$insert into public.restaurantes (slug, nombre) values ('hack', 'hack')$q$) = -1);

-- Datos del local (local.sql): lo permitido y lo prohibido.
insert into public.zz_resultados values ('A puede cambiar nombre, color, tema e Instagram de SU local (local.sql)',
  public.zz_intentar($q$update public.restaurantes
    set nombre = 'Local A nuevo', color = '#112233', tema = 'oscuro', instagram = 'prueba.a'
    where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'$q$) = 1);
insert into public.zz_resultados values ('A puede guardar un link de reseña https',
  public.zz_intentar($q$update public.restaurantes set resena_url = 'https://g.page/r/PRUEBA/review'
    where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'$q$) = 1);
insert into public.zz_resultados values ('A puede usar un logo de SU carpeta',
  public.zz_intentar($q$update public.restaurantes
    set logo_url = 'https://x.supabase.co/storage/v1/object/public/menu/bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1/logo-1.webp'
    where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'$q$) = 1);
insert into public.zz_resultados values ('A NO puede editar el local de B (0 filas)',
  public.zz_intentar($q$update public.restaurantes set nombre = 'hack'
    where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2'$q$) = 0);
insert into public.zz_resultados values ('A NO puede cambiar el slug de su local (está impreso en los QR)',
  public.zz_intentar($q$update public.restaurantes set slug = 'otro'
    where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'$q$) = -1);
insert into public.zz_resultados values ('A NO puede pausar ni reactivar su local (activo)',
  public.zz_intentar($q$update public.restaurantes set activo = false
    where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'$q$) = -1);
insert into public.zz_resultados values ('A NO puede usar un logo de la carpeta de B',
  public.zz_intentar($q$update public.restaurantes
    set logo_url = 'https://x.supabase.co/storage/v1/object/public/menu/bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2/logo.webp'
    where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'$q$) = -1);
insert into public.zz_resultados values ('A NO puede guardar un link de reseña javascript:',
  public.zz_intentar($q$update public.restaurantes set resena_url = 'javascript:alert(1)'
    where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'$q$) = -1);
insert into public.zz_resultados values ('A NO puede inventar un tema',
  public.zz_intentar($q$update public.restaurantes set tema = 'hack'
    where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'$q$) = -1);
insert into public.zz_resultados values ('A NO puede poner un color que no sea #rrggbb',
  public.zz_intentar($q$update public.restaurantes set color = 'red;}</style>'
    where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'$q$) = -1);

reset role;

-- ═════════════════════════════════════════════════════════════════
-- 3) USUARIO B (espejo: tampoco puede tocar el local A)
-- ═════════════════════════════════════════════════════════════════
set local role authenticated;
select set_config('request.jwt.claim.sub', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa2', true);
select set_config('request.jwt.claims',
  '{"sub":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa2","role":"authenticated"}', true);

insert into public.zz_resultados values ('B puede editar SU plato',
  public.zz_intentar($q$update public.productos set precio = 222
    where id = 'dddddddd-dddd-4ddd-8ddd-ddddddddddd2'$q$) = 1);
insert into public.zz_resultados values ('B NO puede editar platos de A (0 filas)',
  public.zz_intentar($q$update public.productos set precio = 1
    where restaurante_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'$q$) = 0);
insert into public.zz_resultados values ('B NO puede editar el local de A (0 filas)',
  public.zz_intentar($q$update public.restaurantes set nombre = 'hack'
    where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'$q$) = 0);
insert into public.zz_resultados values ('B NO puede borrar platos de A (0 filas)',
  public.zz_intentar($q$delete from public.productos
    where restaurante_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1'$q$) = 0);

reset role;

-- ═════════════════════════════════════════════════════════════════
-- Resultado
-- ═════════════════════════════════════════════════════════════════
select
  case when ok then 'OK' else 'FALLA' end as resultado,
  prueba
from public.zz_resultados
order by ok, cuando;   -- las FALLAS primero (si hay)

-- Nada de lo anterior queda guardado.
rollback;
