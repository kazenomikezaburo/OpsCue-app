import { expect, test } from '@playwright/test';

const list = '/worker/recruitment';
async function layout(page, control) {
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(page.viewportSize().width);
  await control.scrollIntoViewIfNeeded();
  await expect(control).toBeInViewport();
  await expect(control).toBeVisible();
  const box = await control.boundingBox();
  expect(box.x).toBeGreaterThanOrEqual(0);
  expect(box.x + box.width).toBeLessThanOrEqual(page.viewportSize().width);
}
async function visibleFocus(control) {
  await expect(control).toBeFocused();
  expect(await control.evaluate(el => {
    const css = getComputedStyle(el);
    return el.matches(':focus-visible') && css.outlineStyle !== 'none' && parseFloat(css.outlineWidth) >= 2;
  })).toBe(true);
}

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
  await visibleFocus(page.getByRole('link', { name: '募集詳細を開く' }));
  await layout(page, page.getByRole('link', { name: '募集詳細を開く' }));
  await page.keyboard.press('Enter');
  await expect(page.getByRole('heading', { name: '募集詳細' })).toBeVisible();
  for (const text of ['合成募集 A', '2027年1月12日 09:00〜17:00', '合成会場 A', '時給 1,500円']) {
    await expect(page.getByText(text, { exact: true })).toBeVisible();
  }
  await layout(page, page.getByRole('button', { name: '合成応募を送信' }));
  await page.keyboard.press('Tab');
  const consent = page.getByRole('checkbox', { name: '勤務条件を確認しました' });
  await visibleFocus(consent);
  await page.keyboard.press('Space');
  await expect(consent).toBeChecked();
  await page.keyboard.press('Tab');
  await expect(page.getByRole('button', { name: '合成応募を送信' })).toBeFocused();
  await page.keyboard.press('Enter');
  await expect(page.getByRole('status')).toHaveText('応募済み');
  await page.keyboard.press('Tab');
  const back = page.getByRole('link', { name: '募集一覧へ戻る' });
  await visibleFocus(back);
  await page.keyboard.press('Shift+Tab');
  await visibleFocus(consent);
  await page.keyboard.press('Tab');
  await visibleFocus(back);
  await layout(page, back);
  await page.keyboard.press('Enter');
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
    await page.goto(list + (state === 'unavailable' ? '/synthetic-1' : '') + '?state=' + state);
    await expect(page.getByRole(role)).toHaveText(message);
    await expect(page.getByRole('link', { name: '募集詳細を開く' })).toHaveCount(0);
    if (state === 'unavailable') {
      await expect(page.getByRole('heading', { name: '募集詳細' })).toBeVisible();
      await expect(page.locator('form')).toHaveCount(0);
      await expect(page.getByRole('button', { name: '合成応募を送信' })).toHaveCount(0);
    }
    if (state === 'error') {
      await page.getByRole('button', { name: '再試行' }).click();
      await expect(page.getByRole('link', { name: '募集詳細を開く' })).toBeVisible();
    }
  });
}
