import { defineConfig } from "vitest/config";

export default defineConfig({
  test: {
    environment: "node",
    testTimeout: 20000,
    hookTimeout: 20000,
    // Тесты на эмуляторе делят одну базу: по одному файлу за раз.
    fileParallelism: false,
  },
});
