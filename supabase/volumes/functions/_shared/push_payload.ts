// FCM and Web Push refuse a message over 4 KB. A grouped notice (0193) lists
// every exit in its body and in `data.exits`: the app reads them in full from
// the database, so the push only carries the start of the text.

const MAX_BODY = 500

type Payload = { title: string; body: string; data: Record<string, unknown> | null }

export function pushPayload<T extends Payload>(notification: T): T {
  const { exits: _exits, ...data } = notification.data ?? {}
  const characters = [...notification.body]
  const body = characters.length > MAX_BODY
    ? `${characters.slice(0, MAX_BODY - 1).join('')}…`
    : notification.body
  return { ...notification, body, data }
}
