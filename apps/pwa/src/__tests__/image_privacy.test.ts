import { beforeEach, describe, expect, it, vi } from 'vitest';
import { stripExifToDataUrl } from '../exif';
import { hammingDistance, imagePHash, isNearDuplicate } from '../phash';

// Minimal canvas/Image/FileReader mocks: deterministic 9x8 grayscale bands per data URL.
let currentPattern = 'A';
const CANVAS: any = {
  width: 0,
  height: 0,
  getContext: () => ({
    fillStyle: '',
    fillRect: vi.fn(),
    drawImage: vi.fn(),
    getImageData: (_x: number, _y: number, w: number, h: number) => {
      const data = new Uint8ClampedArray(w * h * 4);
      for (let y = 0; y < h; y++) {
        for (let x = 0; x < w; x++) {
          const base = currentPattern.charCodeAt(0);
          const val = ((base + x * (currentPattern === 'A' ? 17 : 19) + y * 7) % 2) * 255;
          const i = (y * w + x) * 4;
          data[i] = val; data[i + 1] = val; data[i + 2] = val; data[i + 3] = 255;
        }
      }
      return { data };
    }
  }),
  toDataURL: (mime: string) => `data:${mime};base64,CLEAN_${currentPattern}`
};

class FakeImage {
  onload: (() => void) | null = null;
  onerror: (() => void) | null = null;
  private _src = '';
  width = 9;
  height = 8;
  get src() { return this._src; }
  set src(value: string) {
    this._src = value;
    if (value.includes('BROKEN')) {
      queueMicrotask(() => this.onerror?.());
    } else {
      currentPattern = value.includes('PATTERN_B') ? 'B' : 'A';
      queueMicrotask(() => this.onload?.());
    }
  }
}

class FakeFileReader {
  onload: (() => void) | null = null;
  onerror: (() => void) | null = null;
  result: any = null;
  readAsDataURL(file: any) {
    if (file.invalid) {
      (this as any).error = new Error('invalid-file');
      queueMicrotask(() => this.onerror?.());
      return;
    }
    this.result = `data:${file.type};base64,RAW`;
    queueMicrotask(() => this.onload?.());
  }
}

beforeEach(() => {
  (globalThis as any).Image = FakeImage;
  (globalThis as any).FileReader = FakeFileReader;
  (globalThis as any).document = { createElement: () => CANVAS };
  currentPattern = 'A';
});

describe('EXIF strip + local pHash dedup', () => {
  it('strips EXIF from a valid image and produces a stable 64-bit hash', async () => {
    const file = { type: 'image/jpeg', name: 'photo.jpg' } as File;
    const { dataUrl, stripped } = await stripExifToDataUrl(file);
    expect(stripped).toBe(true);
    expect(dataUrl).toContain('data:image/jpeg;base64,CLEAN_A');
    currentPattern = 'A';
    const h1 = await imagePHash(dataUrl);
    const h2 = await imagePHash(dataUrl);
    expect(h1).toMatch(/^[0-9a-f]{16}$/);
    expect(h1).toBe(h2);
    expect(isNearDuplicate(h1, [h2])).toBe(true);
  });

  it('detects duplicate/near-duplicate and distinguishes a different pattern', async () => {
    currentPattern = 'A';
    const hA = await imagePHash('data:image/jpeg;base64,PATTERN_A');
    const hANear = await imagePHash('data:image/jpeg;base64,PATTERN_A_TINY_VARIANT');
    currentPattern = 'B';
    const hB = await imagePHash('data:image/jpeg;base64,PATTERN_B');
    expect(hammingDistance(hA, hANear)).toBe(0);
    expect(isNearDuplicate(hA, [hANear], 6)).toBe(true);
    expect(hammingDistance(hA, hB)).toBeGreaterThan(6);
    expect(isNearDuplicate(hA, [hB], 6)).toBe(false);
  });

  it('rejects invalid files / broken images without saving', async () => {
    await expect(stripExifToDataUrl({ type: 'image/jpeg', invalid: true } as any)).rejects.toBeTruthy();
    await expect(imagePHash('data:image/jpeg;base64,BROKEN')).rejects.toThrow('image-load-failed');
  });
});
