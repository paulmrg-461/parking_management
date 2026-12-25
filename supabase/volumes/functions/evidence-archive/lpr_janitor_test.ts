import { assertEquals } from 'jsr:@std/assert@^1'
import { purgeLprSnapshots, type JanitorDeps } from './lpr_janitor.ts'

const deps = (options: {
  rpcOk?: boolean
  body?: unknown
  missing?: string
} = {}): JanitorDeps & { removed: string[] } => {
  const removed: string[] = []
  return {
    removed,
    rpc: () => Promise.resolve({
      ok: options.rpcOk ?? true,
      body: options.body ?? ['lpr/1/7/1.jpg', 'lpr/1/7/2.jpg'],
    }),
    storageDelete: (path) => {
      removed.push(path)
      return Promise.resolve(path !== options.missing)
    },
  }
}

Deno.test('deletes each returned path exactly once', async () => {
  const mock = deps()
  const result = await purgeLprSnapshots(mock, 30, false)
  assertEquals(result, { dry_run: false, paths: 2, deleted: 2, failed: 0 })
  assertEquals(mock.removed, ['lpr/1/7/1.jpg', 'lpr/1/7/2.jpg'])
})

Deno.test('deduplicates repeated paths', async () => {
  const mock = deps({ body: ['lpr/1/7/1.jpg', 'lpr/1/7/1.jpg'] })
  const result = await purgeLprSnapshots(mock, 30, false)
  assertEquals(result.paths, 1)
  assertEquals(mock.removed, ['lpr/1/7/1.jpg'])
})

Deno.test('counts a storage refusal as failed', async () => {
  const result = await purgeLprSnapshots(
    deps({ missing: 'lpr/1/7/2.jpg' }),
    30,
    false,
  )
  assertEquals(result.deleted, 1)
  assertEquals(result.failed, 1)
})

Deno.test('a dry run deletes nothing', async () => {
  const mock = deps()
  const result = await purgeLprSnapshots(mock, 30, true)
  assertEquals(result, { dry_run: true, paths: 2, deleted: 0, failed: 0 })
  assertEquals(mock.removed, [])
})

Deno.test('a failed RPC is reported without deleting', async () => {
  const mock = deps({ rpcOk: false })
  const result = await purgeLprSnapshots(mock, 30, false)
  assertEquals(result.failed, 1)
  assertEquals(mock.removed, [])
})

// A database with one aged event: the listing keeps it, the purge removes it.
const recorder = (missing?: string) => {
  const calls: string[] = []
  const mock: JanitorDeps = {
    rpc: (name) => {
      calls.push(name)
      return Promise.resolve({
        ok: true,
        body: name === 'purge_lpr_events'
          ? ['lpr/1/7/1.jpg', 'lpr/1/7/9.jpg']
          : ['lpr/1/7/1.jpg'],
      })
    },
    storageDelete: (path) => {
      calls.push(path)
      return Promise.resolve(path !== missing)
    },
  }
  return { mock, calls }
}

Deno.test('a dry run does not call the purge', async () => {
  const { mock, calls } = recorder()
  await purgeLprSnapshots(mock, 30, true)
  assertEquals(calls, ['expired_lpr_snapshots'])
})

Deno.test('the rows go after their files, with the files that aged meanwhile', async () => {
  const { mock, calls } = recorder()
  const result = await purgeLprSnapshots(mock, 30, false)
  assertEquals(calls, [
    'expired_lpr_snapshots',
    'lpr/1/7/1.jpg',
    'purge_lpr_events',
    'lpr/1/7/9.jpg',
  ])
  assertEquals(result, { dry_run: false, paths: 2, deleted: 2, failed: 0 })
})

Deno.test('a file that cannot be deleted keeps the rows for the next run', async () => {
  const { mock, calls } = recorder('lpr/1/7/1.jpg')
  const result = await purgeLprSnapshots(mock, 30, false)
  assertEquals(calls.includes('purge_lpr_events'), false)
  assertEquals(result.failed, 1)
})
