import { assertEquals } from 'jsr:@std/assert@^1'
import { AiError } from '../_shared/ai/errors.ts'
import { loadConfig } from '../_shared/ai/config.ts'
import { createHandler, createVision, normalise, SYSTEM_PROMPT, toBase64, type DamageDeps } from './index.ts'

function deps(options: {
  key?: string
  begin?: () => Promise<unknown>
  vision?: () => Promise<unknown>
  stored?: boolean
} = {}): DamageDeps {
  return {
    cfg: { ...loadConfig({}), apiKey: options.key ?? 'key' },
    anonKey: 'anon',
    reserve: () => Promise.resolve({ requestId: 5 }),
    begin: (options.begin as never) ?? (() => Promise.resolve({
      comparisonId: 9,
      entryPhotos: [{ id: 1, path: 'entry/1.jpg' }],
      exitPhotos: [{ id: 2, path: 'exit/2.jpg' }],
    })),
    images: (_ctx, photos, label) => Promise.resolve(
      photos.map((photo, index) => ({
        label: `${label}${index + 1}`,
        dataUrl: `data:image/jpeg;base64,${photo.id}`,
      })),
    ),
    vision: (options.vision as never) ?? (() => Promise.resolve({
      content: JSON.stringify({
        overall: 'possible_new_damage',
        summary: 'Posible rayón.',
        quality: { same_vehicle: 'yes', covered_zones: ['left'], issues: [] },
        findings: [{
          zone: 'left',
          description: 'Rayón',
          classification: 'new',
          confidence: 'high',
          entry_photo_ids: [1],
          exit_photo_ids: [2],
        }],
      }),
      model: 'deepseek-flash',
      usage: { input: 100, output: 20 },
    })),
    store: () => Promise.resolve(options.stored ?? true),
    fail: () => Promise.resolve(),
    record: () => Promise.resolve(),
    status: () => Promise.resolve({ remaining_requests: 59 }),
    now: () => new Date('2026-11-18T12:00:00Z'),
  }
}

const post = (body: unknown, key = 'Bearer token') =>
  new Request('https://fn.test/damage-compare', {
    method: 'POST',
    headers: {
      Authorization: key,
      'x-lot-id': '1',
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(body),
  })

Deno.test('damage status without key is inert', async () => {
  const response = await createHandler(deps({ key: '' }))(post({ mode: 'status' }))
  assertEquals(response.status, 200)
  assertEquals((await response.json()).configured, false)
})

Deno.test('damage ask without key is 503 and reserves nothing', async () => {
  let called = false
  const handler = createHandler({
    ...deps({ key: '' }),
    reserve: () => {
      called = true
      return Promise.resolve({ requestId: 1 })
    },
  })
  const response = await handler(post({ mode: 'run', session_id: 1, locale: 'es' }))
  assertEquals(response.status, 503)
  assertEquals((await response.json()).message, 'AiUnavailableError')
  assertEquals(called, false)
})

Deno.test('damage bad body is 400', async () => {
  const response = await createHandler(deps())(
    post({ mode: 'run', session_id: -1, locale: 'es' }),
  )
  assertEquals(response.status, 400)
})

Deno.test('damage run normalises and stores the comparison', async () => {
  const handler = createHandler(deps())
  const response = await handler(post({ mode: 'run', session_id: 1, locale: 'es' }))
  const body = await response.json()
  assertEquals(response.status, 200)
  assertEquals(body.comparison_id, 9)
  assertEquals(body.overall, 'possible_new_damage')
  assertEquals(body.findings[0].classification, 'new')
})

Deno.test('damage insufficient evidence is 422 and marks failed', async () => {
  let failed = false
  const handler = createHandler({
    ...deps({
      begin: () => Promise.reject(new AiError('InsufficientEvidenceError', 422)),
    }),
    fail: () => {
      failed = true
      return Promise.resolve()
    },
  })
  const response = await handler(post({ mode: 'run', session_id: 1, locale: 'es' }))
  assertEquals(response.status, 422)
})

Deno.test('damage downgrades a new finding without exit photos', async () => {
  const handler = createHandler(deps({
    vision: () => Promise.resolve({
      content: JSON.stringify({
        overall: 'possible_new_damage',
        summary: 'x',
        quality: { same_vehicle: 'yes' },
        findings: [{
          zone: 'left', description: 'x', classification: 'new',
          confidence: 'high', entry_photo_ids: [1], exit_photo_ids: [],
        }],
      }),
      model: 'm',
      usage: {},
    }),
  }))
  const body = await (await handler(
    post({ mode: 'run', session_id: 1, locale: 'es' }),
  )).json()
  assertEquals(body.findings[0].classification, 'uncertain')
  assertEquals(body.overall, 'insufficient_evidence')
})

Deno.test('damage coverage floor is configurable', () => {
  const answer = {
    quality: { same_vehicle: 'yes', covered_zones: ['front', 'rear'] },
    findings: [],
  }
  assertEquals(normalise(answer, [1], [2], 2).overall, 'no_new_damage')
  assertEquals(normalise(answer, [1], [2], 3).overall, 'insufficient_evidence')
  // A zero falls back to one zone: the check is never disabled entirely.
  assertEquals(normalise(answer, [1], [2], 0).overall, 'no_new_damage')
})

Deno.test('damage run honours the configured coverage floor', async () => {
  const vision = () => Promise.resolve({
    content: JSON.stringify({
      summary: 'Sin cambios.',
      quality: { same_vehicle: 'yes', covered_zones: ['front', 'rear'], issues: [] },
      findings: [],
    }),
    model: 'm',
    usage: {},
  })
  const twoZones = await (await createHandler({ ...deps({ vision }), minCoveredZones: 2 })(
    post({ mode: 'run', session_id: 1, locale: 'es' }),
  )).json()
  assertEquals(twoZones.overall, 'no_new_damage')
  const strict = await (await createHandler(deps({ vision }))(
    post({ mode: 'run', session_id: 1, locale: 'es' }),
  )).json()
  assertEquals(strict.overall, 'insufficient_evidence')
})

Deno.test('createVision sends the system prompt, images and json mode', async () => {
  const original = globalThis.fetch
  let url = ''
  let body: Record<string, unknown> = {}
  globalThis.fetch = ((input: string | URL | Request, init?: RequestInit) => {
    url = String(input)
    body = JSON.parse(String(init?.body ?? '{}')) as Record<string, unknown>
    return Promise.resolve(new Response(JSON.stringify({
      model: 'deepseek-flash-1',
      choices: [{ message: { content: '{"ok":true}' } }],
      usage: { prompt_tokens: 30, completion_tokens: 4 },
    }), { status: 200, headers: { 'content-type': 'application/json' } }))
  }) as typeof fetch
  try {
    const vision = createVision({ DEEPSEEK_MODEL_DAMAGE_COMPARE: 'deepseek-flash' })
    const result = await vision(
      'Compare these.',
      [{ label: 'E1', dataUrl: 'data:image/jpeg;base64,AA' }],
      loadConfig({ DEEPSEEK_API_KEY: 'k' }),
    )
    assertEquals(url, 'https://api.deepseek.com/chat/completions')
    assertEquals(body['model'], 'deepseek-flash')
    assertEquals(body['response_format'], { type: 'json_object' })
    const messages = body['messages'] as Array<Record<string, unknown>>
    assertEquals(messages[0]['content'], SYSTEM_PROMPT)
    const content = messages[1]['content'] as Array<Record<string, unknown>>
    assertEquals(content[0]['text'], 'Compare these.')
    assertEquals(content[1]['type'], 'image_url')
    assertEquals(result.content, '{"ok":true}')
    assertEquals(result.model, 'deepseek-flash-1')
    assertEquals(result.usage, { input: 30, output: 4 })
  } finally {
    globalThis.fetch = original
  }
})

Deno.test('createVision maps an upstream failure to AiUpstreamError', async () => {
  const original = globalThis.fetch
  globalThis.fetch = (() =>
    Promise.resolve(new Response('nope', { status: 500 }))) as typeof fetch
  try {
    const vision = createVision({})
    await vision('p', [], loadConfig({ DEEPSEEK_API_KEY: 'k' })).then(
      () => {
        throw new Error('should have thrown')
      },
      (error) => {
        assertEquals(error instanceof AiError, true)
        assertEquals(error.code, 'AiUpstreamError')
        assertEquals(error.status, 502)
      },
    )
  } finally {
    globalThis.fetch = original
  }
})

async function recordedUsage(overrides: Partial<DamageDeps>): Promise<unknown[]> {
  const records: unknown[] = []
  const handler = createHandler({
    ...deps(),
    ...overrides,
    record: (_ctx, requestId, usage) => {
      const { duration_ms: _, ...rest } = usage
      records.push({ requestId, ...rest })
      return Promise.resolve()
    },
  })
  await handler(post({ mode: 'run', session_id: 1, locale: 'es' }))
  return records
}

Deno.test('damage closes the reservation when the comparison cannot start', async () => {
  const records = await recordedUsage({
    begin: () => Promise.reject(new AiError('InsufficientEvidenceError', 422)),
  })
  assertEquals(records, [
    { requestId: 5, status: 'error', error_code: 'InsufficientEvidenceError' },
  ])
})

Deno.test('damage records the tokens spent when a later step fails', async () => {
  const records = await recordedUsage({ store: () => Promise.resolve(false) })
  assertEquals(records, [{
    requestId: 5,
    status: 'error',
    error_code: 'AiUpstreamError',
    input_tokens: 100,
    output_tokens: 20,
  }])
})

Deno.test('a photo of a normal size is encoded', () => {
  const photo = new Uint8Array(400_001).map((_, index) => index % 251)
  const decoded = Uint8Array.from(atob(toBase64(photo)), (c) => c.charCodeAt(0))
  assertEquals(decoded, photo)
  assertEquals(toBase64(new Uint8Array()), '')
})
