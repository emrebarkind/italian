// Shared CLI plumbing: args, .env, real clients.
import { existsSync } from 'node:fs'
import { resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { createClient } from '@sanity/client'
import type { StreamingClient } from './llm'
import { createLlmClient } from './llmClient'
import { SANITY_API_VERSION, SanitySdkStore } from './sanity'

export interface Out {
  log(s: string): void
  warn(s: string): void
}

const ROOT = fileURLToPath(new URL('.', import.meta.url))
export const RUNS_DIR = fileURLToPath(new URL('./runs/', import.meta.url))

const envFile = `${ROOT}.env`
if (existsSync(envFile)) process.loadEnvFile(envFile)

export function env(name: string): string {
  const v = process.env[name]
  if (!v) throw new Error(`Missing ${name}. Copy tools/content/.env.example to tools/content/.env and fill it in.`)
  return v
}

export function flag(name: string, argv = process.argv.slice(2)): boolean {
  return argv.includes(`--${name}`)
}

export function arg(name: string, argv = process.argv.slice(2)): string {
  const i = argv.indexOf(`--${name}`)
  const v = i >= 0 ? argv[i + 1] : undefined
  if (!v || v.startsWith('--')) throw new Error(`Missing --${name} <value>.`)
  return v
}

export function optArg(name: string, argv = process.argv.slice(2)): string | undefined {
  return argv.includes(`--${name}`) ? arg(name, argv) : undefined
}

export function intArg(name: string, argv = process.argv.slice(2)): number {
  const n = Number(arg(name, argv))
  if (!Number.isInteger(n) || n < 1) throw new Error(`--${name} must be a positive integer.`)
  return n
}

/** Claude client for LLM_PROVIDER (bedrock by default; see llmClient.ts). */
export function createAnthropic(): StreamingClient {
  return createLlmClient((name) => process.env[name])
}

export function createStore(): SanitySdkStore {
  return new SanitySdkStore(
    createClient({
      projectId: env('SANITY_PROJECT_ID'),
      dataset: env('SANITY_DATASET'),
      token: env('SANITY_WRITE_TOKEN'),
      apiVersion: SANITY_API_VERSION,
      useCdn: false,
      // Drafts must be visible to the approval checks.
      perspective: 'raw',
    }),
  )
}

export function isMain(file: string): boolean {
  return process.argv[1] !== undefined && resolve(process.argv[1]) === file
}
