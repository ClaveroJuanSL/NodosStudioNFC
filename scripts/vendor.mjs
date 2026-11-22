// Copia a public/ los archivos de terceros que el NAVEGADOR necesita.
//
// ¿Por qué copiarlos? La CSP del sitio solo permite recursos de este mismo
// dominio ('self'): no se pueden cargar desde un CDN. Y no hay "build", así
// que copiamos los archivos ya empaquetados que traen los paquetes de npm.
//
//   • supabase-js (build UMD)  → public/vendor/supabase.js
//   • Fraunces y Plus Jakarta Sans (WOFF2 variable, solo subconjunto "latin",
//     que cubre el español) → public/fonts/  + sus licencias (OFL)
//
// Se corre con `npm run vendor` después de actualizar esos paquetes.
// El resultado se commitea.

import { copyFileSync, mkdirSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const raiz = join(dirname(fileURLToPath(import.meta.url)), "..");
const modulos = join(raiz, "node_modules");

function copiar(origenRelativo, destinoRelativo) {
  const destino = join(raiz, destinoRelativo);
  mkdirSync(dirname(destino), { recursive: true });
  copyFileSync(join(modulos, origenRelativo), destino);
}

const version = (paquete) => JSON.parse(readFileSync(join(modulos, paquete, "package.json"), "utf8")).version;

// ─── supabase-js ─────────────────────────────────────────────────
copiar("@supabase/supabase-js/dist/umd/supabase.js", "public/vendor/supabase.js");
console.log(`supabase-js ${version("@supabase/supabase-js")} → public/vendor/supabase.js`);

// ─── Fuentes ─────────────────────────────────────────────────────
const FUENTES = [
  { paquete: "@fontsource-variable/fraunces", archivo: "fraunces-latin-wght-normal.woff2", licencia: "LICENSE-fraunces.txt" },
  { paquete: "@fontsource-variable/plus-jakarta-sans", archivo: "plus-jakarta-sans-latin-wght-normal.woff2", licencia: "LICENSE-plus-jakarta-sans.txt" },
];

for (const { paquete, archivo, licencia } of FUENTES) {
  copiar(`${paquete}/files/${archivo}`, `public/fonts/${archivo}`);
  copiar(`${paquete}/LICENSE`, `public/fonts/${licencia}`);
  console.log(`${paquete} ${version(paquete)} → public/fonts/${archivo}`);
}
