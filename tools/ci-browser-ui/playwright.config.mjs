import { defineConfig } from '@playwright/test';

export default defineConfig({
  testDir: '.',
  testMatch: 'recruitment.spec.mjs',
  outputDir: process.env.CI_BROWSER_EVIDENCE,
  reporter: 'line',
  workers: 1,
  retries: 0,
  timeout: 15000,
  use: {
    baseURL: 'http://127.0.0.1:5178',
    browserName: 'chromium',
    screenshot: 'only-on-failure',
    serviceWorkers: 'block',
  },
  projects: [
    { name: 'desktop', use: { viewport: { width: 1366, height: 900 } } },
    { name: 'mobile-width', use: { viewport: { width: 390, height: 844 } } },
  ],
});
