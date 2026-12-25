import { assertEquals } from 'jsr:@std/assert@1'
import { publicEvidencePhase } from './phase.ts'

Deno.test('phase keeps exit and defaults missing or unknown to entry', () => {
  assertEquals(publicEvidencePhase('exit'), 'exit')
  assertEquals(publicEvidencePhase('entry'), 'entry')
  assertEquals(publicEvidencePhase(null), 'entry')
  assertEquals(publicEvidencePhase('other'), 'entry')
})
