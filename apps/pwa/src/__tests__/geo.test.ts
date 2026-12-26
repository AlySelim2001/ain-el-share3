import { describe, expect, it } from 'vitest';
import {
  DAR_EL_SALAM_BOUNDARY,
  SECTOR_GEOMETRIES,
  classifyBoundary,
  clampToDarElSalam,
  pointInDarElSalam,
  pointInRing
} from '../geo';

// 25m ≈ 0.000225° latitude; ≈ 0.000194° longitude at Cairo latitude.
const MET25_LAT = 0.000225;
const MET25_LNG = 0.000194;

describe('Dar El Salam sector geometry', () => {
  it('accepts label points of all 4 sectors as in-scope', () => {
    for (const sector of SECTOR_GEOMETRIES) {
      const [lng, lat] = sector.labelAt;
      expect(pointInRing(lng, lat, sector.coordinates), sector.id).toBe(true);
      expect(pointInDarElSalam(lng, lat), sector.id).toBe(true);
      const c = classifyBoundary(lng, lat);
      expect(c.inScope, sector.id).toBe(true);
      expect(c.sectorId, sector.id).toBe(sector.id);
      expect(c.warning, sector.id).toBeNull();
    }
  });

  it('rejects neighboring districts: Maadi, Basatin, Athar el Nabi / Misr el Qadima', () => {
    const maadi = classifyBoundary(31.260, 29.966); // south of 164 / metro wall
    const basatin = classifyBoundary(31.280, 29.985); // east of metro Helwan line
    const atharNabi = classifyBoundary(31.232, 29.972); // SW outside the 4 sectors
    expect(maadi.inScope).toBe(false);
    expect(maadi.warning).toContain('المعادي');
    expect(basatin.inScope).toBe(false);
    expect(basatin.warning).toContain('البساتين');
    expect(atharNabi.inScope).toBe(false);
    expect(atharNabi.warning).toContain('أثر النبي');
    expect(pointInDarElSalam(31.260, 29.966)).toBe(false);
    expect(pointInDarElSalam(31.280, 29.985)).toBe(false);
    expect(pointInDarElSalam(31.232, 29.972)).toBe(false);
  });
});

describe('±25m contact band around DAR_EL_SALAM_BOUNDARY', () => {
  it('classifies points 25m inside/outside north, west and east edges', () => {
    // north edge (lat 30.0085, x=31.240)
    expect(pointInDarElSalam(31.240, 30.0085 - MET25_LAT)).toBe(true);
    expect(pointInDarElSalam(31.240, 30.0085 + MET25_LAT)).toBe(false);
    // west edge (lng 31.2245, y=30.000)
    expect(pointInDarElSalam(31.2245 + MET25_LNG, 30.000)).toBe(true);
    expect(pointInDarElSalam(31.2245 - MET25_LNG, 30.000)).toBe(false);
    // east edge of sector 4 (lng 31.2742, y=29.980)
    expect(pointInDarElSalam(31.2742 - MET25_LNG, 29.980)).toBe(true);
    expect(pointInDarElSalam(31.2742 + MET25_LNG, 29.980)).toBe(false);
    // south edge of sector 4 (lat 29.9690, x=31.265)
    expect(pointInDarElSalam(31.265, 29.9690 + MET25_LAT)).toBe(true);
    expect(pointInDarElSalam(31.265, 29.9690 - MET25_LAT)).toBe(false);
  });

  it('clamps every ±25m outside point back inside the polygon', () => {
    const outside: [number, number][] = [
      [31.240, 30.0085 + MET25_LAT],
      [31.2245 - MET25_LNG, 30.000],
      [31.2742 + MET25_LNG, 29.980],
      [31.265, 29.9690 - MET25_LAT]
    ];
    expect(DAR_EL_SALAM_BOUNDARY.length).toBeGreaterThan(3);
    for (const [lng, lat] of outside) {
      const [clng, clat] = clampToDarElSalam(lng, lat);
      expect(pointInDarElSalam(clng, clat), `${lng},${lat} -> ${clng},${clat}`).toBe(true);
    }
  });
});
