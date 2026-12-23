// Loads tools/content/.env into process.env once, before any module reads it
// (models.ts resolves the Claude models at import time).
import { existsSync } from 'node:fs'
import { fileURLToPath } from 'node:url'

const envFile = fileURLToPath(new URL('./.env', import.meta.url))
if (existsSync(envFile)) process.loadEnvFile(envFile)
