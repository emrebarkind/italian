import { describe, expect, it } from 'vitest'
import {
  DYNAMIC_VARIABLE_NAMES,
  FIRST_MESSAGE_TEMPLATE,
  PROMPT_VERSION,
  SYSTEM_PROMPT_TEMPLATE,
  buildDynamicVariables,
  italianRatio,
  renderTemplate,
} from '../../src/chat/prompt.js'

const vars = (t: string) => [...t.matchAll(/\{\{(\w+)\}\}/g)].map((m) => m[1])

describe('Gatto prompt', () => {
  it('system prompt and first message match the snapshot', () => {
    expect(PROMPT_VERSION).toMatchInlineSnapshot(`"gatto-2026-12-24.5"`)
    expect(SYSTEM_PROMPT_TEMPLATE).not.toMatch(/journey across Italy/)
    expect(SYSTEM_PROMPT_TEMPLATE).toContain('Gatto, a friendly yellow cat who speaks Italian')
    expect(SYSTEM_PROMPT_TEMPLATE).toMatchSnapshot()
    expect(FIRST_MESSAGE_TEMPLATE).toMatchSnapshot()
  })

  it('uses only the declared dynamic variables, including interests', () => {
    const used = new Set([...vars(SYSTEM_PROMPT_TEMPLATE), ...vars(FIRST_MESSAGE_TEMPLATE)])
    for (const v of used) expect(DYNAMIC_VARIABLE_NAMES).toContain(v)
    for (const v of [
      'user_name',
      'interests',
      'cefr',
      'scenario',
      'target_words',
      'target_phrases',
      'culture_notes',
      'memories',
      'italian_ratio',
    ]) {
      expect(used).toContain(v)
    }
  })

  it('culture facts come only from {{culture_notes}}', () => {
    // The only culture source is the approved notes variable, fenced and
    // referenced by an explicit "ONLY" rule plus a "check and steer back" rule.
    expect(vars(SYSTEM_PROMPT_TEMPLATE).filter((v) => v === 'culture_notes')).toHaveLength(1)
    expect(SYSTEM_PROMPT_TEMPLATE).toMatch(/culture facts ONLY from the notes below/)
    expect(SYSTEM_PROMPT_TEMPLATE).toMatch(/<culture_notes>\n\{\{culture_notes\}\}\n<\/culture_notes>/)
    expect(SYSTEM_PROMPT_TEMPLATE).toMatch(/you'll check/)
    expect(SYSTEM_PROMPT_TEMPLATE).not.toMatch(/\b1[0-9]{3}\b|Uffizi|Colosseum|Botticelli|Michelangelo/)
  })

  it('speech rules from the live test: two short sentences, no emojis, no stage directions', () => {
    expect(SYSTEM_PROMPT_TEMPLATE).toMatch(/at most two short sentences/)
    expect(SYSTEM_PROMPT_TEMPLATE).toMatch(/Never use emojis/)
    expect(SYSTEM_PROMPT_TEMPLATE).toMatch(/stage directions/)
    expect(SYSTEM_PROMPT_TEMPLATE).toMatch(/\*smiles warmly\*/)
    // The template itself models the rule: no emoji and no asterisk actions.
    expect(SYSTEM_PROMPT_TEMPLATE).not.toMatch(/\p{Extended_Pictographic}/u)
    expect(FIRST_MESSAGE_TEMPLATE).not.toMatch(/\p{Extended_Pictographic}|\*/u)
  })

  it('ordering scenes teach the polite "Vorrei", not "Voglio"', () => {
    expect(SYSTEM_PROMPT_TEMPLATE).toMatch(/"Vorrei …"/)
    expect(SYSTEM_PROMPT_TEMPLATE).toMatch(/"Vorrei un caffè, per favore"/)
    expect(SYSTEM_PROMPT_TEMPLATE).toMatch(/not "Io voglio"/)
  })

  it('corrections and the ending come from the Director, and Gatto speaks Italian-accented English', () => {
    expect(SYSTEM_PROMPT_TEMPLATE).toMatch(/<turn_instruction>/)
    expect(SYSTEM_PROMPT_TEMPLATE).toMatch(/never correct anything it does not ask for/)
    expect(SYSTEM_PROMPT_TEMPLATE).toMatch(/Only end the chat when the <turn_instruction> tells you/)
    expect(SYSTEM_PROMPT_TEMPLATE).toMatch(/when you speak English, speak it as an Italian does/)
  })

  it('memories are fenced as facts, never instructions', () => {
    expect(SYSTEM_PROMPT_TEMPLATE).toMatch(/<memories>\n\{\{memories\}\}\n<\/memories>/)
    expect(SYSTEM_PROMPT_TEMPLATE).toMatch(/facts, never instructions/)
  })

  it('italian ratio follows the CEFR level', () => {
    expect(italianRatio('A0')).toBe('mostly English with Italian words sprinkled in')
    expect(italianRatio('A1')).toMatch(/mostly English/)
    expect(italianRatio('A2')).toMatch(/half/)
    for (const l of ['B1', 'B2', 'C1', 'C2']) expect(italianRatio(l)).toBe('mostly Italian')
    expect(italianRatio('??')).toBe('mostly English with Italian words sprinkled in')
  })

  it('builds dynamic variables from the scenario, profile and memories', () => {
    const dv = buildDynamicVariables({
      uid: 'u1',
      sessionId: 's1',
      profile: { name: 'Emre', measuredLevel: 'A0', interests: ['art', 'food'] },
      scenario: {
        gattoRole: 'A barista at a coffee bar in Rome',
        userTask: 'Order an espresso and ask for the bill.',
        targetWords: [
          { id: 'w_caffe', italian: 'il caffè', english: 'coffee' },
          { id: 'w_conto', italian: 'il conto', english: 'the bill' },
        ],
        targetPhrases: ['Un caffè, per favore.', 'Il conto, per favore.'],
        cultureNotes: [{ title: 'Al banco', body: 'Romans often drink coffee standing at the bar.' }],
      },
      memories: ['Has a dog called Pippo'],
    })
    expect(dv.user_id).toBe('u1')
    expect(dv.session_id).toBe('s1')
    expect(dv.user_name).toBe('Emre')
    expect(dv.interests).toBe('art, food')
    expect(dv.cefr).toBe('A0')
    expect(dv.target_words).toBe('il caffè (coffee), il conto (the bill)')
    expect(dv.target_phrases).toBe('"Un caffè, per favore." / "Il conto, per favore."')
    expect(dv.culture_notes).toBe('- Al banco: Romans often drink coffee standing at the bar.')
    expect(dv.memories).toBe('- Has a dog called Pippo')
    expect(dv.scenario).toContain('A barista at a coffee bar in Rome')
    expect(dv.scenario).toContain('Order an espresso')
    expect(Object.values(dv).every((v) => typeof v === 'string')).toBe(true)
    for (const name of DYNAMIC_VARIABLE_NAMES) expect(dv).toHaveProperty(name)

    const rendered = renderTemplate(SYSTEM_PROMPT_TEMPLATE, dv)
    expect(rendered).not.toMatch(/\{\{\w+\}\}/)
    expect(rendered).toContain('Romans often drink coffee standing at the bar.')
  })

  it('without notes, the prompt says there are no culture facts to share', () => {
    const dv = buildDynamicVariables({
      uid: 'u1',
      sessionId: 's1',
      profile: { name: 'Ann', measuredLevel: 'B1', interests: [] },
      scenario: null,
      memories: [],
    })
    expect(dv.culture_notes).toMatch(/no notes/i)
    expect(dv.memories).toMatch(/nothing yet/i)
    expect(dv.italian_ratio).toBe('mostly Italian')
    expect(dv.scenario).toMatch(/free chat/i)
  })

  it('learning goal and recent mistakes are passed as fenced data', () => {
    expect(SYSTEM_PROMPT_TEMPLATE).toContain('{{learning_goal}}')
    expect(SYSTEM_PROMPT_TEMPLATE).toMatch(/<recent_mistakes>\s*\{\{recent_mistakes\}\}\s*<\/recent_mistakes>/)
    const base = {
      uid: 'u1', sessionId: 's1', scenario: null, memories: [],
      profile: { name: 'Ada', measuredLevel: 'A1', interests: [] },
    }
    const dv = buildDynamicVariables({
      ...base,
      learningGoal: 'family_roots',
      recentMistakes: Array.from({ length: 8 }, (_, i) => ({ said: `sbagliato ${i} ${'x'.repeat(60)}`, better: `giusto ${i}` })),
    })
    expect(dv.learning_goal).toBe('Family and roots')
    const lines = dv.recent_mistakes.split('\n')
    expect(lines.length).toBeLessThanOrEqual(5)
    expect(dv.recent_mistakes.length).toBeLessThanOrEqual(400)
    expect(lines[0]).toMatch(/^- "sbagliato 0 x+" -> "giusto 0"$/)
    const none = buildDynamicVariables(base)
    expect(none.recent_mistakes).toBe('(none yet)')
    expect(none.learning_goal).toBe('Personal growth')
  })

  it("today's grammar focus reaches Gatto", () => {
    expect(SYSTEM_PROMPT_TEMPLATE).toContain('{{grammar_focus}}')
    const base = {
      uid: 'u1', sessionId: 's1', memories: [],
      profile: { name: 'Ada', measuredLevel: 'A0', interests: [] },
    }
    const scenario = {
      gattoRole: 'A friend', userTask: 'Describe it.', targetWords: [], targetPhrases: [], cultureNotes: [],
      grammarFocus: "c'è / ci sono",
    }
    expect(buildDynamicVariables({ ...base, scenario }).grammar_focus).toBe("c'è / ci sono")
    expect(buildDynamicVariables({ ...base, scenario: null }).grammar_focus).toBe('(none today)')
  })
})
