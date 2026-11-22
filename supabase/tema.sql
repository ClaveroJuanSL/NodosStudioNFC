-- ─────────────────────────────────────────────────────────────────
-- tema.sql — Tema visual de cada menú (paso 5, primera parte).
--
-- Cómo aplicarlo: Supabase → SQL Editor → pegar → Run. Idempotente.
--
-- ¡IMPORTANTE! Correrlo ANTES de desplegar la versión del Worker que pide la
-- columna "tema": si la columna no existe, Supabase responde error y /m/*
-- muestra "servicio no disponible".
--
-- Temas disponibles:
--   editorial → cremas cálidos, títulos serif, grano de papel (por defecto)
--   oscuro    → negro profundo, tarjetas de vidrio
--   suave     → blancos y plateados, sombras muy difusas
-- El color de marca (columna "color") se aplica sobre cualquiera de los tres.
-- ─────────────────────────────────────────────────────────────────

alter table public.restaurantes
  add column if not exists tema text not null default 'editorial';

-- La CHECK se agrega aparte para poder recrearla sin error si ya existe.
alter table public.restaurantes drop constraint if exists restaurantes_tema_check;
alter table public.restaurantes
  add constraint restaurantes_tema_check check (tema in ('editorial', 'oscuro', 'suave'));

-- Cómo cambiar el tema de un local (EJEMPLO, no se ejecuta solo):
--
--   update public.restaurantes set tema = 'oscuro' where slug = 'demo';
