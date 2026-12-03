import { expect, test } from '@playwright/test';

const list = '/worker/recruitment';

test.beforeEach(async ({ context }, testInfo) => {
  await context.route('**/*', (route) => {
    const url = new URL(route.request().url());
    if (url.origin === 'http://127.0.0.1:5178') return route.continue();
    testInfo.annotations.push({ type: 'blocked-egress' });
    return route.abort();
  });
});

test.afterEach(async ({}, testInfo) => {
  expect(testInfo.annotations.filter(({ type }) => type === 'blocked-egress')).toHaveLength(0);
});

test('keyboard navigation, single synthetic form, and list return', async ({ page }) => {
  await page.goto(list + '?page=2');
  await expect(page.getByRole('heading', { name: '募集一覧' })).toBeVisible();
  await page.keyboard.press('Tab');
  await expect(page.getByRole('link', { name: '募集詳細を開く' })).toBeFocused();
  await page.keyboard.press('Enter');
  await expect(page.getByRole('heading', { name: '募集詳細' })).toBeVisible();
  for (const text of ['合成募集 A', '2027年1月12日 09:00〜17:00', '合成会場 A', '時給 1,500円']) {
    await expect(page.getByText(text, { exact: true })).toBeVisible();
  }
  await page.keyboard.press('Tab');
  const consent = page.getByRole('checkbox');
  await expect(consent).toBeFocused();
  await page.keyboard.press('Space');
  await expect(consent).toBeChecked();
  await page.keyboard.press('Tab');
  await expect(page.getByRole('button', { name: '合成応募を送信' })).toBeFocused();
  await page.keyboard.press('Enter');
  await expect(page.getByRole('status')).toHaveText('応募済み');
  await page.getByRole('link', { name: '募集一覧へ戻る' }).click();
  await expect(page).toHaveURL(/\?page=2#synthetic-1$/);
  await expect(page.getByRole('link', { name: '募集詳細を開く' })).toBeFocused();
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(page.viewportSize().width);
});

for (const [state, role, message] of [
  ['loading', 'status', '読み込んでいます'],
  ['empty', 'status', '募集中の勤務はありません'],
  ['error', 'alert', '募集を取得できませんでした'],
  ['unavailable', 'status', 'この募集は利用できません'],
]) {
  test('distinct state: ' + state, async ({ page }) => {
    await page.goto(list + '?state=' + state);
    await expect(page.getByRole(role)).toHaveText(message);
    await expect(page.getByRole('link', { name: '募集詳細を開く' })).toHaveCount(0);
    if (state === 'error') {
      await page.getByRole('button', { name: '再試行' }).click();
      await expect(page.getByRole('link', { name: '募集詳細を開く' })).toBeVisible();
    }
  });
}
