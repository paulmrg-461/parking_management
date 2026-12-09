// Parses the public-evidence request: the receipt QR carries an unguessable
// token (`t`); receipts printed before tokens existed carry session + plate.

export type EvidenceRequest =
  | { kind: 'token'; token: string }
  | { kind: 'legacy'; id: number; plate: string }

const TOKEN = /^[0-9a-f]{32}$/

export function parseEvidenceRequest(
  query: URLSearchParams,
  body: { t?: unknown; session?: unknown; plate?: unknown } | null,
): EvidenceRequest | null {
  const rawToken = query.get('t') ?? (typeof body?.t === 'string' ? body.t : null)
  if (rawToken !== null) {
    const token = rawToken.trim().toLowerCase()
    return TOKEN.test(token) ? { kind: 'token', token } : null
  }
  const id = Number(query.get('session') ?? String(body?.session ?? ''))
  const plateRaw = query.get('plate') ?? (typeof body?.plate === 'string' ? body.plate : '')
  const plate = plateRaw.replace(/\s+/g, '').toUpperCase()
  if (!Number.isInteger(id) || id <= 0 || plate.length < 3) return null
  return { kind: 'legacy', id, plate }
}
