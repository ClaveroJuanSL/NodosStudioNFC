-- ─────────────────────────────────────────────────────────────────
-- local.sql — Que cada cliente edite los datos de SU local (paso 5).
--
-- Cómo aplicarlo: Supabase → SQL Editor → pegar → Run. Va DESPUÉS de
-- schema.sql, panel.sql, fotos.sql, tema.sql y aislamiento.sql. Idempotente.
--
-- Hasta ahora "restaurantes" era de solo lectura para los clientes. Ahora
-- pueden modificar SOLO estas columnas de SU local:
--     nombre, color, tema, resena_url, instagram, whatsapp, logo_url
--
-- Lo que NO pueden tocar (mínimo privilegio):
--   • slug   → está impreso en los QR/chips: cambiarlo rompería las placas.
--   • activo → pausar o reactivar un menú es decisión del estudio (cobranza).
--   • id / creado_en.
-- (Dos candados distintos, como en panel.sql: la POLÍTICA decide en qué FILAS
-- puede escribir —solo en su local—, y el GRANT por columnas decide QUÉ CAMPOS.)
-- ─────────────────────────────────────────────────────────────────

-- ─── Qué filas: solo el local del que soy miembro ────────────────
drop policy if exists "panel: editar mi restaurante" on public.restaurantes;
create policy "panel: editar mi restaurante" on public.restaurantes
  for update to authenticated
  using (public.es_miembro(id))
  with check (public.es_miembro(id));

-- ─── Qué columnas ────────────────────────────────────────────────
grant update (nombre, color, tema, resena_url, instagram, whatsapp, logo_url)
  on public.restaurantes to authenticated;

-- ─── Reglas de los datos (las hace cumplir la base, no solo el panel) ──
-- El logo tiene que estar en la carpeta del PROPIO local (igual que las
-- fotos de los platos, ver aislamiento.sql).
alter table public.restaurantes drop constraint if exists restaurantes_logo_propio_check;
alter table public.restaurantes
  add constraint restaurantes_logo_propio_check
  check (
    logo_url is null
    or logo_url like 'https://%/storage/v1/object/public/menu/' || id::text || '/%'
  );

-- El link de reseña tiene que ser https (nada de javascript: ni http:).
-- Los dominios permitidos los controla además el Worker al dibujar el menú.
alter table public.restaurantes drop constraint if exists restaurantes_resena_https_check;
alter table public.restaurantes
  add constraint restaurantes_resena_https_check
  check (resena_url is null or resena_url ~* '^https://[^[:space:]]+$');
