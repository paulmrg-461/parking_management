import { assertEquals } from 'jsr:@std/assert@^1'

// A function whose module is not in the repository does not boot after a clean
// checkout (`.gitignore` hides everything here that it does not name).
const ROOT = new URL('../', import.meta.url)
const IMPORT = /(?:from|import)\s*\(?\s*['"](\.{1,2}\/[^'"]+)['"]/g

function* sources(directory: URL): Generator<URL> {
  for (const entry of Deno.readDirSync(directory)) {
    const child = new URL(entry.name + (entry.isDirectory ? '/' : ''), directory)
    if (entry.isDirectory) yield* sources(child)
    else if (entry.name.endsWith('.ts')) yield child
  }
}

Deno.test('every relative import of a function exists', () => {
  const missing: string[] = []
  for (const file of sources(ROOT)) {
    for (const [, target] of Deno.readTextFileSync(file).matchAll(IMPORT)) {
      try {
        Deno.statSync(new URL(target, file))
      } catch (_) {
        missing.push(`${file.pathname.slice(ROOT.pathname.length)}: ${target}`)
      }
    }
  }
  assertEquals(missing, [])
})
