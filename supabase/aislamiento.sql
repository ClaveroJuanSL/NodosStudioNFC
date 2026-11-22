-- ─────────────────────────────────────────────────────────────────
-- aislamiento.sql — Cierra el último hueco entre locales (paso 4).
--
-- Cómo aplicarlo: Supabase → SQL Editor → pegar → Run. Va DESPUÉS de
-- schema.sql, panel.sql y fotos.sql. Idempotente.
--
-- El hueco: las políticas ya impiden tocar los datos de OTRO local, pero
-- "foto_url" es un texto libre. Un miembro del local A podía guardar en su
-- plato la URL de una foto del local B. No podía borrarla (eso sí está
-- protegido), pero mostraba una imagen ajena en su menú, y si B la borraba
-- el plato de A quedaba roto. Mezclar datos entre clientes es justo lo que
-- este paso quiere impedir.
--
-- La regla nueva: la foto de un plato tiene que estar en la carpeta DE SU
-- PROPIO LOCAL del bucket público "menu":
--     https://<proyecto>.supabase.co/storage/v1/object/public/menu/<restaurante_id>/<archivo>
-- Como es una CHECK de la tabla, la base la hace cumplir aunque alguien
-- saltee el panel y hable directo con la API.
-- ─────────────────────────────────────────────────────────────────

alter table public.productos drop constraint if exists productos_foto_propia_check;

alter table public.productos
  add constraint productos_foto_propia_check
  check (
    foto_url is null
    or foto_url like 'https://%/storage/v1/object/public/menu/' || restaurante_id::text || '/%'
  );
