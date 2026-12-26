/** Lightweight perceptual hash (dHash-like 64-bit) for duplicate image detection. No external libs. */
export async function imagePHash(dataUrl: string): Promise<string> {
  const img = await loadImage(dataUrl);
  const w = 9, h = 8; // 9x8 -> 8x8 horizontal differences = 64 bits
  const c = document.createElement('canvas');
  c.width = w; c.height = h;
  const ctx = c.getContext('2d');
  if (!ctx) throw new Error('no-canvas');
  ctx.drawImage(img, 0, 0, w, h);
  const { data } = ctx.getImageData(0, 0, w, h);
  const gray: number[] = [];
  for (let i = 0; i < data.length; i += 4) gray.push((data[i] * 299 + data[i + 1] * 587 + data[i + 2] * 114) / 1000);
  let bits = '';
  for (let y = 0; y < h; y++) for (let x = 0; x < w - 1; x++) bits += gray[y * w + x] > gray[y * w + x + 1] ? '1' : '0';
  let hex = '';
  for (let i = 0; i < 64; i += 4) hex += parseInt(bits.slice(i, i + 4), 2).toString(16);
  return hex;
}

export function hammingDistance(a: string, b: string): number {
  if (a.length !== b.length) return 64;
  let d = 0;
  for (let i = 0; i < a.length; i++) {
    const x = parseInt(a[i], 16) ^ parseInt(b[i], 16);
    d += (x & 1) + ((x >> 1) & 1) + ((x >> 2) & 1) + ((x >> 3) & 1);
  }
  return d;
}

export function isNearDuplicate(hash: string, existing: string[], threshold = 6): boolean {
  return existing.some((h) => h && hammingDistance(hash, h) <= threshold);
}

function loadImage(src: string): Promise<HTMLImageElement> {
  return new Promise((resolve, reject) => {
    const img = new Image();
    img.onload = () => resolve(img);
    img.onerror = () => reject(new Error('image-load-failed'));
    img.src = src;
  });
}
