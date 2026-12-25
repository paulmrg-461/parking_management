// Deletes the LPR snapshots whose events aged out. Both RPCs return only the
// paths that no `evidence_photos` row references; everything else is kept
// because it is (or was) evidence of a session. The files go first: a row
// deleted before its file leaves a photo that nobody can find again.

export type JanitorDeps = {
  rpc: (
    name: string,
    body: Record<string, unknown>,
  ) => Promise<{ ok: boolean; body: unknown }>
  storageDelete: (path: string) => Promise<boolean>
}

const PARALLEL = 10

export type JanitorResult = {
  dry_run: boolean
  paths: number
  deleted: number
  failed: number
}

export async function purgeLprSnapshots(
  deps: JanitorDeps,
  days: number,
  dryRun: boolean,
): Promise<JanitorResult> {
  const result = { dry_run: dryRun, paths: 0, deleted: 0, failed: 0 }
  const expired = await pathsOf(deps, 'expired_lpr_snapshots', days)
  if (expired === null) return { ...result, failed: 1 }
  if (dryRun) return { ...result, paths: expired.length }

  await remove(deps, expired, result)
  // The rows know where the files are: keep them until every file is gone.
  if (result.failed > 0) return result
  const purged = await pathsOf(deps, 'purge_lpr_events', days)
  if (purged === null) return { ...result, failed: 1 }
  const known = new Set(expired)
  await remove(deps, purged.filter((path) => !known.has(path)), result)
  return result
}

async function pathsOf(
  deps: JanitorDeps,
  rpc: string,
  days: number,
): Promise<string[] | null> {
  const result = await deps.rpc(rpc, { p_days: days })
  if (!result.ok || !Array.isArray(result.body)) return null
  return [...new Set(result.body.filter((path): path is string =>
    typeof path === 'string' && path !== ''))]
}

async function remove(
  deps: JanitorDeps,
  paths: string[],
  result: JanitorResult,
): Promise<void> {
  result.paths += paths.length
  for (let start = 0; start < paths.length; start += PARALLEL) {
    const done = await Promise.all(
      paths.slice(start, start + PARALLEL).map((path) => deps.storageDelete(path)),
    )
    const deleted = done.filter(Boolean).length
    result.deleted += deleted
    result.failed += done.length - deleted
  }
}
