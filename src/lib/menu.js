// ─────────────────────────────────────────────────────────────────
// menu.js — Convierte los datos de un restaurante en la página HTML del menú.
//
// Son funciones PURAS (sin red ni caché), así se pueden probar con tests.
//
// Regla de oro: los datos vienen de una base que, más adelante, van a editar
// los clientes. Entonces los tratamos como NO confiables:
//   • todo texto se escapa antes de entrar al HTML (anti-XSS),
//   • las URLs se validan (nada de javascript:, nada de hosts ajenos),
//   • el color tiene que ser #rrggbb y el tema uno de una lista fija: es lo
//     único que decide el aspecto, y nunca entra texto libre en el CSS.
//
// El aspecto (tipografía, doble marco de las tarjetas, vidrio, movimiento)
// vive en public/css/menu.css. Acá solo se arma la estructura.
// ─────────────────────────────────────────────────────────────────

import { validarDestino } from "./validacion.js";

const COLOR_POR_DEFECTO = "#14213d";
const REGEX_COLOR = /^#[0-9a-f]{6}$/i;
const REGEX_INSTAGRAM = /^[A-Za-z0-9._]{1,30}$/;
const REGEX_WHATSAPP = /^\d{8,15}$/;
const PREFIJO_STORAGE = "/storage/v1/object/public/";

/**
 * Temas permitidos. El valor es el color de fondo (para la barra del
 * navegador en el celular, <meta name="theme-color">). Tiene que coincidir
 * con --fondo de cada tema en public/css/menu.css.
 */
export const TEMAS = Object.freeze({
  editorial: "#fdfbf7",
  oscuro: "#050505",
  suave: "#f4f5f7",
});
export const TEMA_POR_DEFECTO = "editorial";

/** Fuentes que se precargan (public/fonts/, ver scripts/vendor.mjs). */
export const FUENTES_PRECARGADAS = Object.freeze([
  "/fonts/fraunces-latin-wght-normal.woff2",
  "/fonts/plus-jakarta-sans-latin-wght-normal.woff2",
]);

// Íconos de línea fina, dibujados en el HTML (sin archivos ni librerías).
// Son decorativos: el texto accesible lo da aria-label en el enlace.
const SVG = 'viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" focusable="false"';
const ICONO_FLECHA = `<svg ${SVG} width="16" height="16"><path d="M7 17 17 7M8 7h9v9"/></svg>`;
const ICONO_INSTAGRAM = `<svg ${SVG} width="22" height="22"><rect x="3.5" y="3.5" width="17" height="17" rx="5"/><circle cx="12" cy="12" r="4"/><circle cx="17.3" cy="6.7" r=".6" fill="currentColor"/></svg>`;
const ICONO_WHATSAPP = `<svg ${SVG} width="22" height="22"><path d="M4.2 19.8l1.1-4A8.3 8.3 0 1 1 8.4 18.8l-4.2 1z"/><path d="M9.3 9c.2-.5.6-.5.9-.1l.6 1c.1.3 0 .5-.2.7l-.4.4c.5 1 1.3 1.7 2.3 2.2l.4-.4c.2-.2.5-.3.7-.1l1 .6c.4.3.4.7 0 1.1-.6.7-1.6.9-2.5.5-1.8-.8-3-2-3.8-3.8-.2-.8 0-1.5.4-2.1z"/></svg>`;

/** Escapa los 5 caracteres que permiten "salirse" de un texto o de un atributo HTML. */
export function escapar(valor) {
  return String(valor ?? "").replace(/[&<>"']/g, (c) => ({
    "&": "&amp;",
    "<": "&lt;",
    ">": "&gt;",
    '"': "&quot;",
    "'": "&#39;",
  })[c]);
}

/** Recorta un texto a `max` caracteres. Si no es texto, devuelve "". */
function texto(valor, max) {
  return typeof valor === "string" ? valor.trim().slice(0, max) : "";
}

/** 14500.5 → "$ 14.500,50"; 6500 → "$ 6.500". */
export function formatearPrecio(valor) {
  const numero = Number(valor);
  if (!Number.isFinite(numero) || numero < 0) return "";
  const formato = new Intl.NumberFormat("es-AR", {
    minimumFractionDigits: Number.isInteger(numero) ? 0 : 2,
    maximumFractionDigits: 2,
  });
  return `$ ${formato.format(numero)}`;
}

/**
 * Solo aceptamos imágenes alojadas en el Storage PÚBLICO de NUESTRO proyecto de
 * Supabase. Así la CSP puede permitir un único host y nadie puede usar el menú
 * para cargar imágenes de otro lado (rastreo, contenido ajeno).
 */
export function urlDeImagen(valor, origenSupabase) {
  if (typeof valor !== "string" || valor.length > 500) return null;
  try {
    const url = new URL(valor);
    if (url.origin !== origenSupabase) return null;
    if (!url.pathname.startsWith(PREFIJO_STORAGE)) return null;
    return url.href;
  } catch {
    return null;
  }
}

export function colorSeguro(valor) {
  return typeof valor === "string" && REGEX_COLOR.test(valor) ? valor.toLowerCase() : COLOR_POR_DEFECTO;
}

/** Solo un tema de la lista; cualquier otra cosa → el tema por defecto. */
export function temaSeguro(valor) {
  return typeof valor === "string" && Object.hasOwn(TEMAS, valor) ? valor : TEMA_POR_DEFECTO;
}

/** Elige texto oscuro o blanco, el que dé más contraste sobre el color de marca. */
export function colorSobre(hex) {
  const canales = [1, 3, 5].map((i) => {
    const c = parseInt(hex.slice(i, i + 2), 16) / 255;
    return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
  });
  const luminancia = 0.2126 * canales[0] + 0.7152 * canales[1] + 0.0722 * canales[2];
  return luminancia > 0.179 ? "#111827" : "#ffffff";
}

/** Hash SHA-256 en base64: así se identifica un <style> inline en la CSP. */
export async function hashParaCsp(contenido) {
  const bytes = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(contenido));
  return `'sha256-${btoa(String.fromCharCode(...new Uint8Array(bytes)))}'`;
}

function porOrden(a, b) {
  return (Number(a.orden) || 0) - (Number(b.orden) || 0) || String(a.nombre).localeCompare(String(b.nombre), "es");
}

/**
 * Un plato con foto es una tarjeta de "doble marco": una carcasa exterior y,
 * adentro, el núcleo con la imagen (radios concéntricos, ver menu.css).
 * Un plato sin foto es una línea de carta clásica: nombre ···· precio.
 */
function renderizarProducto(p, origen) {
  const foto = urlDeImagen(p.foto_url, origen);
  const nombre = escapar(texto(p.nombre, 120));
  const precio = escapar(formatearPrecio(p.precio));
  const descripcion = texto(p.descripcion, 300);
  const agotado = p.disponible === false;
  const etiqueta = agotado ? ' <span class="etiqueta">No disponible</span>' : "";
  const textoDescripcion = descripcion ? `\n      <p class="descripcion">${escapar(descripcion)}</p>` : "";

  if (foto) {
    return `<li class="plato con-foto${agotado ? " agotado" : ""}">
  <div class="carcasa">
    <div class="nucleo">
      <img src="${escapar(foto)}" alt="" width="800" height="600" loading="lazy" decoding="async">
      <div class="cuerpo">
        <div class="linea"><h3>${nombre}</h3><span class="precio">${precio}</span></div>${textoDescripcion}${etiqueta ? `\n      <p class="estado">${etiqueta.trim()}</p>` : ""}
      </div>
    </div>
  </div>
</li>`;
  }

  return `<li class="plato sin-foto${agotado ? " agotado" : ""}">
  <div class="linea"><h3>${nombre}</h3><span class="puntos" aria-hidden="true"></span><span class="precio">${precio}</span></div>${textoDescripcion}${etiqueta ? `\n  <p class="estado">${etiqueta.trim()}</p>` : ""}
</li>`;
}

/**
 * Arma la página.
 * @param {object} restaurante  Fila de `restaurantes` con `categorias(productos)` anidados.
 * @param {{origen: string, dominios: Set<string>|string[]}} opciones
 * @returns {{ html: string, estilo: string }}  `estilo` es el texto EXACTO del <style>
 *   inline; el Worker calcula su hash para la CSP.
 */
export function renderizarMenu(restaurante, { origen, dominios }) {
  const nombre = texto(restaurante.nombre, 80) || "Menú";
  const color = colorSeguro(restaurante.color);
  const tema = temaSeguro(restaurante.tema);
  const estilo = `:root{--color:${color};--sobre-color:${colorSobre(color)}}`;

  const categorias = (Array.isArray(restaurante.categorias) ? restaurante.categorias : [])
    .map((c) => ({
      ...c,
      productos: (Array.isArray(c.productos) ? c.productos : []).filter((p) => texto(p.nombre, 120)).sort(porOrden),
    }))
    .filter((c) => texto(c.nombre, 60) && c.productos.length > 0)
    .sort(porOrden);

  const logo = urlDeImagen(restaurante.logo_url, origen);

  // Isla de acciones (barra flotante inferior): reseña como botón principal,
  // Instagram y WhatsApp como botones redondos con ícono.
  const acciones = [];
  const resena = typeof restaurante.resena_url === "string" ? validarDestino(restaurante.resena_url, dominios) : { ok: false };
  if (resena.ok) {
    acciones.push(
      `<a class="cta" href="${escapar(resena.url)}" target="_blank" rel="noopener noreferrer">Dejanos tu reseña <span class="flecha">${ICONO_FLECHA}</span></a>`,
    );
  }
  if (REGEX_INSTAGRAM.test(restaurante.instagram ?? "")) {
    acciones.push(
      `<a class="redondo" href="https://www.instagram.com/${escapar(restaurante.instagram)}/" target="_blank" rel="noopener noreferrer" aria-label="Instagram" title="Instagram">${ICONO_INSTAGRAM}</a>`,
    );
  }
  if (REGEX_WHATSAPP.test(restaurante.whatsapp ?? "")) {
    acciones.push(
      `<a class="redondo" href="https://wa.me/${escapar(restaurante.whatsapp)}" target="_blank" rel="noopener noreferrer" aria-label="WhatsApp" title="WhatsApp">${ICONO_WHATSAPP}</a>`,
    );
  }

  const numero = (i) => String(i + 1).padStart(2, "0");
  const cuerpo = categorias.length
    ? categorias
        .map(
          (c, i) => `<section class="categoria" id="c${i + 1}" aria-labelledby="c${i + 1}-t">
  <h2 id="c${i + 1}-t"><span class="numero" aria-hidden="true">${numero(i)}</span>${escapar(texto(c.nombre, 60))}</h2>
  <ul class="platos">
${c.productos.map((p) => renderizarProducto(p, origen)).join("\n")}
  </ul>
</section>`,
        )
        .join("\n")
    : '<p class="vacio">Estamos preparando el menú. ¡Volvé pronto!</p>';

  const precargas = FUENTES_PRECARGADAS.map(
    (ruta) => `<link rel="preload" href="${ruta}" as="font" type="font/woff2" crossorigin>`,
  ).join("\n");

  const html = `<!doctype html>
<html lang="es">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>${escapar(nombre)} · Menú</title>
<meta name="description" content="Menú de ${escapar(nombre)}">
<meta name="theme-color" content="${TEMAS[tema]}">
${precargas}
<link rel="stylesheet" href="/css/menu.css">
<style>${estilo}</style>
</head>
<body class="tema-${tema}">
<header class="portada">${logo ? `\n  <img class="logo" src="${escapar(logo)}" alt="" width="72" height="72" decoding="async">` : ""}
  <p class="eyebrow">Carta digital</p>
  <h1>${escapar(nombre)}</h1>
</header>${categorias.length > 1 ? `
<nav class="isla-categorias" aria-label="Categorías">
  <div class="pildora">
${categorias.map((c, i) => `    <a href="#c${i + 1}">${escapar(texto(c.nombre, 60))}</a>`).join("\n")}
  </div>
</nav>` : ""}
<main>
${cuerpo}
</main>
<p class="creditos">Menú digital por <a href="https://nodosnfc.com.ar/">Nodos Studio</a></p>${acciones.length ? `
<footer class="isla-acciones">
  ${acciones.join("\n  ")}
</footer>` : ""}
</body>
</html>
`;

  return { html, estilo };
}
