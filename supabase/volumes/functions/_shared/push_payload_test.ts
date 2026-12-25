import { pushPayload } from './push_payload.ts'

function equal(actual: unknown, expected: unknown) {
  const [a, b] = [JSON.stringify(actual), JSON.stringify(expected)]
  if (a !== b) throw new Error(`expected ${b}, got ${a}`)
}

Deno.test('Success: a short notice is sent as it is', () => {
  const notice = { id: 1, title: 'Entrada', body: 'ABC123', data: { plate: 'ABC123' } }
  equal(pushPayload(notice), notice)
})

Deno.test('Success: a long group fits the 4 KB of a push', () => {
  const exits = Array.from({ length: 300 }, (_, i) => ({ session_id: i, plate: 'ABC123' }))
  const notice = {
    id: 1,
    title: 'Salidas con hora anterior: 300',
    body: 'ABC123 ($5.000), '.repeat(300),
    data: { count: 300, exits },
  }
  const sent = pushPayload(notice)
  equal(sent.data, { count: 300 })
  equal(sent.body.endsWith('…'), true)
  equal(new TextEncoder().encode(JSON.stringify(sent)).length < 4096, true)
  equal(notice.data.exits.length, 300)
})

Deno.test('Failure: a notice without data does not break the push', () => {
  equal(pushPayload({ title: 't', body: 'b', data: null }).data, {})
})
