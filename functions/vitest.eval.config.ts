import { defineConfig } from 'vitest/config'

// The Evaluator eval (spends LLM credits); never part of `npm test`.
export default defineConfig({
  test: { include: ['eval/**/*.eval.ts'], testTimeout: 3_600_000 },
})
