import { SYMBOLPFADE } from './symbolpfade';
import { lagekern } from './kern';

/**
 * Bilder, die der gemeinsame Stil anfordert (`grund-#RRGGBB`, `schild-#RRGGBB`, `sym-…`, `zeichen-a`, `ich-…`), im
 * Browser gezeichnet. Gleiche Formen und Maße wie auf Android (Material-Symbole aus denselben Vorlagen).
 */
export interface Kartenbild {
  width: number;
  height: number;
  data: Uint8ClampedArray;
  pixelRatio: number;
  stretchX?: [number, number][];
  stretchY?: [number, number][];
  content?: [number, number, number, number];
}

const R = Math.max(1, Math.round(window.devicePixelRatio || 1));
const px = (dp: number) => dp * R;

function leinwand(w: number, h: number): CanvasRenderingContext2D {
  const c = document.createElement('canvas');
  c.width = Math.ceil(w);
  c.height = Math.ceil(h);
  return c.getContext('2d')!;
}

function bild(ctx: CanvasRenderingContext2D, extra: Partial<Kartenbild> = {}): Kartenbild {
  const { width, height } = ctx.canvas;
  return { width, height, data: ctx.getImageData(0, 0, width, height).data, pixelRatio: R, ...extra };
}

function rundRechteck(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, r: number) {
  ctx.beginPath();
  ctx.roundRect(x, y, w, h, r);
}

/** Abgerundetes Quadrat in der Farbe mit weißem Rand und leichtem Schatten. */
function grund(farbe: string): Kartenbild {
  const g = px(44);
  const ctx = leinwand(g, g);
  ctx.shadowColor = 'rgba(0,0,0,0.35)';
  ctx.shadowBlur = px(2.5);
  ctx.shadowOffsetY = px(1);
  rundRechteck(ctx, px(3), px(2), g - px(6), g - px(6), px(11));
  ctx.fillStyle = '#FFFFFF';
  ctx.fill();
  ctx.shadowColor = 'transparent';
  rundRechteck(ctx, px(5), px(4), g - px(10), g - px(10), px(9));
  ctx.fillStyle = farbe;
  ctx.fill();
  return bild(ctx);
}

/** Linienschild: abgerundetes Rechteck in Linienfarbe mit weißem Rand, dehnbar für die Liniennummer. */
function schild(farbe: string): Kartenbild {
  const w = px(30);
  const h = px(22);
  const ctx = leinwand(w, h);
  rundRechteck(ctx, px(1), px(1), w - px(2), h - px(2), px(5));
  ctx.fillStyle = '#FFFFFF';
  ctx.fill();
  rundRechteck(ctx, px(2.5), px(2.5), w - px(5), h - px(5), px(4));
  ctx.fillStyle = farbe;
  ctx.fill();
  const rand = px(7);
  return bild(ctx, { stretchX: [[rand, w - rand]], stretchY: [[rand, h - rand]], content: [rand, rand, w - rand, h - rand] });
}

/** Kapsel hinter Namen auf der Karte (wie in den Apps): leicht durchscheinend, feiner Rand, in der Mitte dehnbar. */
function etikett(farbe: string): Kartenbild {
  const w = px(24);
  const h = px(18);
  const ctx = leinwand(w, h);
  rundRechteck(ctx, px(0.5), px(0.5), w - px(1), h - px(1), px(8.5));
  ctx.globalAlpha = 0.88;
  ctx.fillStyle = farbe;
  ctx.fill();
  ctx.globalAlpha = 1;
  ctx.lineWidth = px(0.5);
  ctx.strokeStyle = 'rgba(0,0,0,0.12)';
  ctx.stroke();
  return bild(ctx, { stretchX: [[px(9), w - px(9)]], stretchY: [[px(8), h - px(8)]], content: [px(6), px(1), w - px(6), h - px(1)] });
}

/** Material-Symbol in Weiß (24er-Raster skaliert). */
function zeichen(material: string, dp = 22, farbe = '#FFFFFF'): Kartenbild | null {
  const pfad = SYMBOLPFADE[material];
  if (!pfad) return null;
  const g = px(dp);
  const ctx = leinwand(g, g);
  ctx.scale(g / 24, g / 24);
  ctx.fillStyle = farbe;
  ctx.fill(new Path2D(pfad));
  return bild(ctx);
}

/**
 * ÖPNV-Fahrzeug wie in der iOS-App: Lagekarte als Kapsel (24) mit Fahrzeugsymbol und Nummer in Weiß, weißer Rand
 * (gestrichelt, wenn nur im Takt geschätzt), Schatten; ÖPNV-Karte als Liniennummer (S-Bahn rund, sonst eckig).
 */
function fahrzeug(stil: string, material: string, farbe: string, nummer: string, hell: boolean, rund: boolean): Kartenbild | null {
  const rand = px(5);
  const messen = leinwand(1, 1);
  if (stil === 's') {
    messen.font = `900 ${px(9 * 1.25)}px -apple-system, system-ui, sans-serif`;
    const tw = messen.measureText(nummer).width;
    const w = Math.max(tw + 2 * px(5), px(22.5));
    const h = px(17.5);
    const ctx = leinwand(w + 2 * rand, h + 2 * rand);
    ctx.shadowColor = 'rgba(0,0,0,0.35)';
    ctx.shadowBlur = px(1.5);
    rundRechteck(ctx, rand, rand, w, h, px(rund ? 8.75 : 1.9));
    ctx.fillStyle = farbe;
    ctx.fill();
    ctx.shadowColor = 'transparent';
    ctx.font = messen.font;
    ctx.fillStyle = hell ? '#000000' : '#FFFFFF';
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText(nummer, rand + w / 2, rand + h / 2 + px(0.5));
    return bild(ctx);
  }
  const pfad = SYMBOLPFADE[material] ?? SYMBOLPFADE['directions_bus'];
  messen.font = `900 ${px(13)}px -apple-system, system-ui, sans-serif`;
  const tw = nummer ? messen.measureText(nummer).width : 0;
  const z = px(14);
  const h = px(24);
  const w = px(7) + z + (tw > 0 ? px(3) + tw : 0) + px(7);
  const ctx = leinwand(w + 2 * rand, h + 2 * rand);
  ctx.shadowColor = 'rgba(0,0,0,0.35)';
  ctx.shadowBlur = px(3);
  ctx.shadowOffsetY = px(1);
  rundRechteck(ctx, rand, rand, w, h, h / 2);
  ctx.fillStyle = farbe;
  ctx.fill();
  ctx.shadowColor = 'transparent';
  if (pfad) {
    ctx.save();
    ctx.translate(rand + px(7), rand + (h - z) / 2);
    ctx.scale(z / 24, z / 24);
    ctx.fillStyle = '#FFFFFF';
    ctx.fill(new Path2D(pfad));
    ctx.restore();
  }
  if (tw > 0) {
    ctx.font = messen.font;
    ctx.fillStyle = '#FFFFFF';
    ctx.textBaseline = 'middle';
    ctx.fillText(nummer, rand + px(7) + z + px(3), rand + h / 2 + px(0.5));
  }
  ctx.lineWidth = px(2);
  ctx.strokeStyle = '#FFFFFF';
  if (stil === 't') ctx.setLineDash([px(3), px(2)]);
  rundRechteck(ctx, rand + px(1), rand + px(1), w - px(2), h - px(2), h / 2 - px(1));
  ctx.stroke();
  return bild(ctx);
}

/** Ort der Grundkarte: farbiger Kreis (22) mit weißem Rand und weißem Zeichen. */
function ort(material: string, farbe: string): Kartenbild | null {
  const pfad = SYMBOLPFADE[material];
  if (!pfad) return null;
  const g = px(22);
  const ctx = leinwand(g, g);
  ctx.beginPath();
  ctx.arc(g / 2, g / 2, g / 2 - px(1), 0, Math.PI * 2);
  ctx.fillStyle = farbe;
  ctx.fill();
  ctx.lineWidth = px(1);
  ctx.strokeStyle = '#FFFFFF';
  ctx.stroke();
  const z = px(13);
  ctx.translate((g - z) / 2, (g - z) / 2);
  ctx.scale(z / 24, z / 24);
  ctx.fillStyle = '#FFFFFF';
  ctx.fill(new Path2D(pfad));
  ctx.setTransform(1, 0, 0, 1, 0, 0);
  return bild(ctx);
}

/** Großes „A“ auf dem roten Quadrat der A-Position. */
function grossesA(): Kartenbild {
  const g = px(22);
  const ctx = leinwand(g, g);
  ctx.fillStyle = '#FFFFFF';
  ctx.font = `900 ${px(19)}px ui-rounded, system-ui, sans-serif`;
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillText('A', g / 2, g / 2 + px(1));
  return bild(ctx);
}

function buchstabeA(): Kartenbild {
  const g = px(18);
  const ctx = leinwand(g, g);
  ctx.beginPath();
  ctx.arc(g / 2, g / 2, g / 2 - px(1), 0, Math.PI * 2);
  ctx.fillStyle = '#FF3B30';
  ctx.fill();
  ctx.lineWidth = px(1.5);
  ctx.strokeStyle = '#FFFFFF';
  ctx.stroke();
  ctx.fillStyle = '#FFFFFF';
  ctx.font = `bold ${px(11)}px system-ui, sans-serif`;
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillText('A', g / 2, g / 2 + px(0.5));
  return bild(ctx);
}

function ichPunkt(): Kartenbild {
  const g = px(26);
  const ctx = leinwand(g, g);
  ctx.shadowColor = 'rgba(0,0,0,0.3)';
  ctx.shadowBlur = px(2);
  ctx.beginPath();
  ctx.arc(g / 2, g / 2, px(11), 0, Math.PI * 2);
  ctx.fillStyle = '#FFFFFF';
  ctx.fill();
  ctx.shadowColor = 'transparent';
  ctx.beginPath();
  ctx.arc(g / 2, g / 2, px(8), 0, Math.PI * 2);
  ctx.fillStyle = '#0A84FF';
  ctx.fill();
  return bild(ctx);
}

function ichPfeil(): Kartenbild {
  const g = px(48);
  const ctx = leinwand(g, g);
  ctx.beginPath();
  ctx.moveTo(g / 2, px(4));
  ctx.lineTo(g - px(8), g - px(6));
  ctx.lineTo(g / 2, g - px(16));
  ctx.lineTo(px(8), g - px(6));
  ctx.closePath();
  ctx.fillStyle = '#0A84FF';
  ctx.fill();
  ctx.lineWidth = px(2.5);
  ctx.lineJoin = 'round';
  ctx.strokeStyle = '#FFFFFF';
  ctx.stroke();
  return bild(ctx);
}

export function kartenbild(name: string): Kartenbild | null {
  if (name.startsWith('grund-')) return grund(name.slice(6));
  if (name.startsWith('schild-')) return schild(name.slice(7));
  if (name.startsWith('etikett-')) return etikett(name.slice(8));
  if (name.startsWith('ort-')) {
    // Orte der Grundkarte: „ort-<symbol>-#RRGGBB“, farbiger Kreis mit weißem Zeichen.
    const [schluessel, hex] = name.slice(4).split('-#');
    const material = lagekern.symbolFuerBild(`sym-${schluessel}`);
    return material ? ort(material, `#${hex ?? '8E8E93'}`) : null;
  }
  if (name.startsWith('fz|')) {
    const t = lagekern.fahrzeugBild(name);
    return t ? fahrzeug(t[0]!, t[1]!, t[2]!, t[3]!, t[4] === '1', t[5] === '1') : null;
  }
  if (name === 'sym-a') return grossesA();
  if (name.startsWith('sym-')) {
    const material = lagekern.symbolFuerBild(name);
    return material ? zeichen(material) : null;
  }
  if (name === 'zeichen-a') return buchstabeA();
  if (name === 'ich-punkt' || name === 'ich-fahrzeug') return ichPunkt();
  if (name === 'ich-pfeil') return ichPfeil();
  return null;
}
