import { useEffect, useMemo, useState } from 'react';

type TabKey = 'talents' | 'campaigns' | 'ideas';

interface TalentItem {
  id: string;
  name: string;
  skill: string;
  sector: string;
}

interface IdeaItem {
  id: string;
  title: string;
  category: string;
  sector: string;
  votes: number;
}

interface CampaignTopic {
  id: string;
  title: string;
  summary: string;
}

const SECTORS = [
  '\u0627\u0644\u0645\u0644\u0627\u0621\u0629 \u0634\u0645\u0627\u0644',
  '\u0627\u0644\u0645\u0644\u0627\u0621\u0629 \u062c\u0646\u0648\u0628',
  '\u062c\u0632\u064a\u0631\u0629 \u062f\u0627\u0631 \u0627\u0644\u0633\u0644\u0627\u0645',
  '\u062d\u062f\u0627\u0626\u0642 \u0627\u0644\u0645\u0639\u0627\u062f\u064a (\u062f\u0627\u0631 \u0627\u0644\u0633\u0644\u0627\u0645)',
];

const CAMPAIGNS: CampaignTopic[] = [
  {
    id: 'greening',
    title: '\u0627\u0644\u062a\u0634\u062c\u064a\u0631',
    summary: '\u0632\u0631\u0627\u0639\u0629 \u0623\u0634\u062c\u0627\u0631 \u0638\u0644 \u0645\u0646\u0627\u0633\u0628\u0629 \u0644\u0644\u0634\u0648\u0627\u0631\u0639 \u0648\u0627\u0644\u0645\u062f\u0627\u0631\u0633 \u0641\u064a \u062f\u0627\u0631 \u0627\u0644\u0633\u0644\u0627\u0645.',
  },
  {
    id: 'traffic',
    title: '\u0627\u0644\u0645\u0631\u0648\u0631',
    summary: '\u0627\u0644\u0627\u0644\u062a\u0632\u0627\u0645 \u0628\u062d\u0638\u0631 \u0627\u0644\u062a\u0648\u0643 \u062a\u0648\u0643 \u0639\u0644\u0649 \u0627\u0644\u0645\u062d\u0627\u0648\u0631 \u0627\u0644\u062e\u0645\u0633\u0629 \u0627\u0644\u0631\u0633\u0645\u064a\u0629.',
  },
  {
    id: 'cleanliness',
    title: '\u0627\u0644\u0646\u0638\u0627\u0641\u0629',
    summary: '\u0641\u0631\u0632 \u0627\u0644\u0645\u062e\u0644\u0641\u0627\u062a \u0648\u0627\u0644\u062d\u0641\u0627\u0638 \u0639\u0644\u0649 \u0646\u0638\u0627\u0641\u0629 \u0627\u0644\u0634\u0648\u0627\u0631\u0639.',
  },
  {
    id: 'electricity',
    title: '\u0627\u0644\u0643\u0647\u0631\u0628\u0627\u0621',
    summary: '\u062a\u0631\u0634\u064a\u062f \u0627\u0644\u0627\u0633\u062a\u0647\u0644\u0627\u0643 \u0648\u0627\u0644\u0625\u0628\u0644\u0627\u063a \u0639\u0646 \u0623\u0639\u0637\u0627\u0644 \u0627\u0644\u0625\u0646\u0627\u0631\u0629 (121).',
  },
  {
    id: 'water',
    title: '\u0627\u0644\u0645\u064a\u0627\u0647',
    summary: '\u062a\u0631\u0634\u064a\u062f \u0627\u0644\u0645\u064a\u0627\u0647 \u0648\u0627\u0644\u0625\u0628\u0644\u0627\u063a \u0639\u0646 \u0627\u0644\u062a\u0633\u0631\u064a\u0628\u0627\u062a (125).',
  },
];

const LS_TALENTS = 'ain_talents_v1';
const LS_IDEAS = 'ain_ideas_v1';
const LS_PREFS = 'ain_campaign_prefs_v1';

function loadJson<T>(key: string, fallback: T): T {
  try {
    const raw = localStorage.getItem(key);
    return raw ? (JSON.parse(raw) as T) : fallback;
  } catch {
    return fallback;
  }
}

export function CommunityHub() {
  const [tab, setTab] = useState<TabKey>('talents');
  const [query, setQuery] = useState('');
  const [sectorFilter, setSectorFilter] = useState('');

  const [talents, setTalents] = useState<TalentItem[]>(() => loadJson(LS_TALENTS, []));
  const [tName, setTName] = useState('');
  const [tSkill, setTSkill] = useState('');
  const [tSector, setTSector] = useState(SECTORS[0]);

  const [ideas, setIdeas] = useState<IdeaItem[]>(() => loadJson(LS_IDEAS, []));
  const [iTitle, setITitle] = useState('');
  const [iCat, setICat] = useState(CAMPAIGNS[0].title);
  const [iSector, setISector] = useState(SECTORS[0]);

  const [prefs, setPrefs] = useState<Record<string, boolean>>(() =>
    loadJson(LS_PREFS, { greening: true, traffic: true, cleanliness: true, electricity: true, water: true }),
  );

  useEffect(() => { localStorage.setItem(LS_TALENTS, JSON.stringify(talents)); }, [talents]);
  useEffect(() => { localStorage.setItem(LS_IDEAS, JSON.stringify(ideas)); }, [ideas]);
  useEffect(() => { localStorage.setItem(LS_PREFS, JSON.stringify(prefs)); }, [prefs]);

  const filteredTalents = useMemo(() => {
    const q = query.trim().toLowerCase();
    return talents.filter((t) => {
      if (sectorFilter && t.sector !== sectorFilter) return false;
      if (!q) return true;
      return `${t.name} ${t.skill} ${t.sector}`.toLowerCase().includes(q);
    });
  }, [talents, query, sectorFilter]);

  const filteredIdeas = useMemo(() => {
    const q = query.trim().toLowerCase();
    return ideas
      .filter((i) => (!sectorFilter || i.sector === sectorFilter))
      .filter((i) => (!q || `${i.title} ${i.category} ${i.sector}`.toLowerCase().includes(q)))
      .sort((a, b) => b.votes - a.votes);
  }, [ideas, query, sectorFilter]);

  const activeCampaigns = CAMPAIGNS.filter((c) => prefs[c.id]);

  function addTalent() {
    if (!tName.trim() || !tSkill.trim()) return;
    setTalents((prev) => [
      { id: crypto.randomUUID(), name: tName.trim(), skill: tSkill.trim(), sector: tSector },
      ...prev,
    ]);
    setTName('');
    setTSkill('');
  }

  function addIdea() {
    if (!iTitle.trim()) return;
    setIdeas((prev) => [
      { id: crypto.randomUUID(), title: iTitle.trim(), category: iCat, sector: iSector, votes: 1 },
      ...prev,
    ]);
    setITitle('');
  }

  function voteIdea(id: string) {
    setIdeas((prev) => prev.map((i) => (i.id === id ? { ...i, votes: i.votes + 1 } : i)));
  }

  const btnStyle = { minHeight: 48, minWidth: 48, padding: '8px 14px', borderRadius: 12, cursor: 'pointer' } as const;

  return (
    <section dir="rtl" aria-label="\u0645\u0631\u0643\u0632 \u0627\u0644\u0645\u062c\u062a\u0645\u0639" style={{ marginTop: 16, padding: 16, borderRadius: 16, border: '1px solid #cbd5e1' }}>
      <div role="tablist" style={{ display: 'flex', gap: 8, flexWrap: 'wrap', marginBottom: 12 }}>
        <button type="button" role="tab" aria-selected={tab === 'talents'} style={btnStyle} onClick={() => setTab('talents')}>
          {'\u0645\u0648\u0627\u0647\u0628 \u0627\u0644\u062d\u064a'}
        </button>
        <button type="button" role="tab" aria-selected={tab === 'campaigns'} style={btnStyle} onClick={() => setTab('campaigns')}>
          {'\u062d\u0645\u0644\u0627\u062a \u0627\u0644\u062a\u0648\u0639\u064a\u0629'}
        </button>
        <button type="button" role="tab" aria-selected={tab === 'ideas'} style={btnStyle} onClick={() => setTab('ideas')}>
          {'\u0628\u0646\u0643 \u0627\u0644\u0623\u0641\u0643\u0627\u0631'}
        </button>
      </div>

      {tab !== 'campaigns' && (
        <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap', marginBottom: 12 }}>
          <input
            type="search"
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            placeholder={'\u0628\u062d\u062b...'}
            aria-label={'\u0628\u062d\u062b'}
            style={{ minHeight: 48, flex: '1 1 180px', padding: '0 12px', borderRadius: 10, border: '1px solid #94a3b8' }}
          />
          <select
            value={sectorFilter}
            onChange={(e) => setSectorFilter(e.target.value)}
            aria-label={'\u0627\u0644\u0642\u0637\u0627\u0639'}
            style={{ minHeight: 48, padding: '0 12px', borderRadius: 10, border: '1px solid #94a3b8' }}
          >
            <option value="">{'\u0643\u0644 \u0627\u0644\u0642\u0637\u0627\u0639\u0627\u062a'}</option>
            {SECTORS.map((s) => <option key={s} value={s}>{s}</option>)}
          </select>
        </div>
      )}

      {tab === 'talents' && (
        <div>
          <p style={{ fontSize: 13, marginBottom: 10 }}>
            {'\u062a\u064f\u062d\u0641\u0638 \u0627\u0644\u0625\u0636\u0627\u0641\u0627\u062a \u0645\u062d\u0644\u064a\u0627\u064b \u0639\u0644\u0649 \u062c\u0647\u0627\u0632\u0643 \u062d\u062a\u0649 \u0627\u0644\u0645\u0631\u0627\u062c\u0639\u0629 \u0648\u0627\u0644\u062a\u062d\u0642\u0642.'}
          </p>
          <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap', marginBottom: 12 }}>
            <input value={tName} onChange={(e) => setTName(e.target.value)} placeholder={'\u0627\u0644\u0627\u0633\u0645'} style={{ minHeight: 48, flex: '1 1 130px', padding: '0 10px', borderRadius: 10, border: '1px solid #94a3b8' }} />
            <input value={tSkill} onChange={(e) => setTSkill(e.target.value)} placeholder={'\u0627\u0644\u0645\u0647\u0627\u0631\u0629 / \u0627\u0644\u062d\u0631\u0641\u0629'} style={{ minHeight: 48, flex: '1 1 150px', padding: '0 10px', borderRadius: 10, border: '1px solid #94a3b8' }} />
            <select aria-label={'\u0627\u0644\u0642\u0637\u0627\u0639'} value={tSector} onChange={(e) => setTSector(e.target.value)} style={{ minHeight: 48, padding: '0 10px', borderRadius: 10, border: '1px solid #94a3b8' }}>
              {SECTORS.map((s) => <option key={s} value={s}>{s}</option>)}
            </select>
            <button type="button" style={btnStyle} onClick={addTalent}>{'\u0625\u0636\u0627\u0641\u0629'}</button>
          </div>
          {filteredTalents.map((t) => (
            <div key={t.id} style={{ padding: 12, marginBottom: 8, borderRadius: 12, border: '1px solid #e2e8f0' }}>
              <strong>{t.name}</strong> ??? {t.skill} ({t.sector})
            </div>
          ))}
        </div>
      )}

      {tab === 'campaigns' && (
        <div>
          <h3 style={{ marginBottom: 8 }}>{'\u0627\u0644\u062a\u0641\u0636\u064a\u0644\u0627\u062a'}</h3>
          <div style={{ display: 'flex', gap: 10, flexWrap: 'wrap', marginBottom: 14 }}>
            {CAMPAIGNS.map((c) => (
              <label key={c.id} style={{ display: 'flex', alignItems: 'center', gap: 6, minHeight: 48, cursor: 'pointer' }}>
                <input
                  type="checkbox"
                  checked={Boolean(prefs[c.id])}
                  onChange={(e) => setPrefs((p) => ({ ...p, [c.id]: e.target.checked }))}
                />
                {c.title}
              </label>
            ))}
          </div>
          {activeCampaigns.map((c) => (
            <div key={c.id} style={{ padding: 12, marginBottom: 8, borderRadius: 12, border: '1px solid #e2e8f0' }}>
              <strong>{c.title}</strong>: {c.summary}
            </div>
          ))}
        </div>
      )}

      {tab === 'ideas' && (
        <div>
          <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap', marginBottom: 12 }}>
            <input value={iTitle} onChange={(e) => setITitle(e.target.value)} placeholder={'\u0627\u0643\u062a\u0628 \u0641\u0643\u0631\u062a\u0643 \u0644\u062a\u0637\u0648\u064a\u0631 \u0627\u0644\u062d\u064a'} style={{ minHeight: 48, flex: '1 1 200px', padding: '0 10px', borderRadius: 10, border: '1px solid #94a3b8' }} />
            <select aria-label={'\u0627\u0644\u062d\u0645\u0644\u0629 \u0623\u0648 \u0627\u0644\u0641\u0626\u0629'} value={iCat} onChange={(e) => setICat(e.target.value)} style={{ minHeight: 48, padding: '0 10px', borderRadius: 10, border: '1px solid #94a3b8' }}>
              {CAMPAIGNS.map((c) => <option key={c.id} value={c.title}>{c.title}</option>)}
            </select>
            <select aria-label={'\u0627\u0644\u0642\u0637\u0627\u0639'} value={iSector} onChange={(e) => setISector(e.target.value)} style={{ minHeight: 48, padding: '0 10px', borderRadius: 10, border: '1px solid #94a3b8' }}>
              {SECTORS.map((s) => <option key={s} value={s}>{s}</option>)}
            </select>
            <button type="button" style={btnStyle} onClick={addIdea}>{'\u0625\u0636\u0627\u0641\u0629'}</button>
          </div>
          {filteredIdeas.map((i) => (
            <div key={i.id} style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 8, padding: 12, marginBottom: 8, borderRadius: 12, border: '1px solid #e2e8f0' }}>
              <span><strong>{i.title}</strong> ??? {i.category} ({i.sector})</span>
              <button type="button" style={btnStyle} onClick={() => voteIdea(i.id)}>
                {'\u062a\u0623\u064a\u064a\u062f'} ({i.votes})
              </button>
            </div>
          ))}
        </div>
      )}
    </section>
  );
}
