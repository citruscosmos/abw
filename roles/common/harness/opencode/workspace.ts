// OpenCode 2 plugin (OpenCode 1 plugins do not run in OpenCode 2, and this one does not run in OpenCode 1).
import { Plugin } from "@opencode/plugin"
import { execFile, execFileSync } from "node:child_process"
import { appendFileSync, existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, realpathSync, rmSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { basename, dirname, join, resolve, sep } from "node:path"
import { promisify } from "node:util"
import { gunzipSync } from "node:zlib"

const run = promisify(execFile)

// Resolve symlinks of the deepest existing ancestor, then append the rest.
function physical(p: string): string {
  let cur = resolve(p)
  let rest = ""
  while (!existsSync(cur) && dirname(cur) !== cur) {
    rest = sep + basename(cur) + rest
    cur = dirname(cur)
  }
  return realpathSync(cur).replace(/[\\/]$/, "") + rest
}

// Files a file-changing tool call would touch. Shell commands are not guarded.
function targets(tool: string, input: any): string[] {
  if (tool === "write" || tool === "edit") return typeof input?.path === "string" ? [input.path] : []
  if (tool === "patch" && typeof input?.patchText === "string") {
    const re = /^\*\*\* (?:Add File|Delete File|Update File|Move to): (.+)$/
    return input.patchText.split(/\r?\n/).flatMap((l: string) => {
      const m = re.exec(l)
      return m ? [m[1].trim()] : []
    })
  }
  return []
}

type Saved = { info?: unknown; messages: any[] }

// Read an earlier save (single file or .partNN files, gzip-compressed or not, which concatenate back to the JSON).
function readSaved(dir: string, prefix: string): Saved | undefined {
  const re = /^(\.part\d{2,})?\.json(\.gz)?$/
  const files = readdirSync(dir)
    .filter((f) => f.startsWith(prefix) && re.test(f.slice(prefix.length)))
    .sort()
  if (files.length === 0) return undefined
  try {
    const read = (f: string) => {
      const raw = readFileSync(join(dir, f))
      return f.endsWith(".gz") ? gunzipSync(raw) : raw
    }
    const data = JSON.parse(Buffer.concat(files.map(read)).toString("utf8"))
    return Array.isArray(data?.messages) ? data : undefined
  } catch {
    return undefined
  }
}

// The session context drops messages that compaction summarized, so keep earlier saved messages
// and replace or append by message ID.
function merge(prev: any[], next: any[]): any[] {
  const byID = new Map(next.map((m) => [m?.id, m]))
  const out = prev.map((m) => byID.get(m?.id) ?? m)
  const seen = new Set(prev.map((m) => m?.id))
  for (const m of next) if (!seen.has(m?.id)) out.push(m)
  return out
}

export default Plugin.define({
  id: "workspace",
  setup: async (ctx) => {
    const directory = ctx.location.directory
    const root = physical(directory)
    // Whether a path may be written is the same question for every harness, so it is asked of the
    // common script (input/ is add-only, .knowledge/ is read here, and with nobody present what a
    // session may not change). The reason it gives is what the agent is told.
    const guard = join(directory, ".roles", "common", "plugins", "hooks", "guard-paths.sh")

    await ctx.tool.hook("execute.before", (event) => {
      for (const file of targets(event.tool, event.input)) {
        const path = resolve(directory, file)
        try {
          execFileSync(guard, ["--check", path], {
            env: { ...process.env, WS_PROJECT_DIR: directory },
            stdio: ["ignore", "ignore", "pipe"],
          })
        } catch (e: any) {
          const why = String(e?.stderr ?? "").trim()
          // what was stopped in a run with nobody present is noted for the record of the run
          if (why && process.env.WS_UNATTENDED === "1" && process.env.WS_RUN_DENIED) {
            try {
              appendFileSync(process.env.WS_RUN_DENIED, `${event.tool}: ${path}\n`)
            } catch {}
          }
          throw new Error(why || "書いてよい場所かを確かめられませんでした（.roles/common が見つかりません。環境のフォルダで scripts/ws link を実行してください）。")
        }
      }
    })

    const save = async (id: string) => {
      if (!/^[A-Za-z0-9_-]+$/.test(id)) return
      let tmp: string | undefined
      try {
        const info: any = await ctx.session.get({ sessionID: id })
        const where = info?.location?.directory
        if (typeof where === "string" && physical(where) !== root) return
        const messages = await ctx.session.context({ sessionID: id })
        const dir = join(directory, ".ai", "sessions")
        // a conversation the user decided not to keep: its id is a line of .ai/sessions/.skip
        try {
          if (readFileSync(join(dir, ".skip"), "utf8").split(/\r?\n/).includes(id)) return
        } catch {}
        mkdirSync(dir, { recursive: true })
        // keep one save per session: reuse the date prefix of an earlier save (single file or parts)
        const re = new RegExp(`^(.+_${id})(\\.part\\d{2,})?\\.json(\\.gz)?$`)
        const prefix = readdirSync(dir).map((f) => re.exec(f)?.[1]).find(Boolean)
        const prev = prefix ? readSaved(dir, prefix) : undefined
        const date = new Date().toISOString().slice(0, 10)
        const base = join(dir, prefix ?? `${date}_${id}`)
        tmp = mkdtempSync(join(tmpdir(), "ws-session-"))
        const full = join(tmp, "full.json")
        const raw = join(tmp, "in.json")
        const red = join(tmp, "out.json")
        writeFileSync(full, JSON.stringify({ info, messages: merge(prev?.messages ?? [], [...messages]) }, null, 2))
        // images, PDFs and other embedded attachments are removed, then secrets are masked
        await run(`${directory}/.roles/common/plugins/strip-attachments`, [full, raw])
        await run(`${directory}/.roles/common/plugins/redact`, [raw, red])
        // what was masked in the earlier save (by hand, too) stays masked
        await run(`${directory}/.roles/common/plugins/keep-masks`, [red, base])
        // saved gzip-compressed, in parts of 20 MiB of text (.partNN.json.gz) when larger
        await run(`${directory}/.roles/common/plugins/split-save`, [red, base, "json"])
      } catch (e) {
        console.warn(`[workspace] session save skipped: ${String(e)}`)
      } finally {
        if (tmp) rmSync(tmp, { recursive: true, force: true })
      }
    }

    // one save at a time per session
    const queue = new Map<string, Promise<void>>()
    const enqueue = (id: string) => {
      const next = (queue.get(id) ?? Promise.resolve()).then(() => save(id))
      queue.set(id, next)
      next.finally(() => queue.get(id) === next && queue.delete(id))
      return next
    }

    // Awaited before the session goes idle, so `opencode run` does not exit before the save ends.
    await ctx.session.hook("experimental.idle", (event) => enqueue(event.sessionID))

    // The idle hook does not run after a failure or an interruption.
    const abort = new AbortController()
    ;(async () => {
      try {
        const types = ["session.execution.failed", "session.execution.interrupted"] as const
        for await (const event of ctx.event.subscribe({ types, signal: abort.signal })) {
          const id = (event as any)?.data?.sessionID
          if (typeof id === "string") void enqueue(id)
        }
      } catch (e) {
        if (!abort.signal.aborted) console.warn(`[workspace] event stream ended: ${String(e)}`)
      }
    })()

    return async () => {
      abort.abort()
      await Promise.allSettled([...queue.values()])
    }
  },
})
