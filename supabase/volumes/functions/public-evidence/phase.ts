/// Public media phase is additive and tolerant: unknown or missing values
/// stay `entry` so old producers and clients never break.
export type PublicEvidencePhase = 'entry' | 'exit'

export function publicEvidencePhase(raw: unknown): PublicEvidencePhase {
  return raw === 'exit' ? 'exit' : 'entry'
}
