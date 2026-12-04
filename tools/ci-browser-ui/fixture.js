const list = '/worker/recruitment';
const title = '合成募集 A';
const longText = '合成の長い会場名・勤務条件とアクセス案内を確認してください。'.repeat(12);
const facts = '<p>2027年1月12日 09:00〜17:00</p><p>合成会場 A</p><p>時給 1,500円</p>';
const screen = document.querySelector('#screen');
const state = new URLSearchParams(location.search).get('state');
const detail = location.pathname !== list;

function renderList() {
  screen.innerHTML = `<h1>募集一覧</h1><article><h2>${title}</h2>${facts}<p>${longText}</p>
    <p>応募できます</p><a id="synthetic-1" href="${list}/synthetic-1?page=2">募集詳細を開く</a></article>`;
  if (location.hash === '#synthetic-1') {
    requestAnimationFrame(() => document.querySelector('#synthetic-1')?.focus());
  }
}

function renderDetail() {
  screen.innerHTML = `<h1>募集詳細</h1><article><h2>${title}</h2>${facts}<p>${longText}</p>
    <p id="status" role="status">応募できます</p>
    <form><label><input type="checkbox" required> 勤務条件を確認しました</label>
    <button type="submit">合成応募を送信</button></form></article>
    <a href="${list}?page=2#synthetic-1">募集一覧へ戻る</a>`;
  screen.querySelector('form').addEventListener('submit', (event) => {
    event.preventDefault();
    screen.querySelector('#status').textContent = '応募済み';
    screen.querySelector('button').disabled = true;
  });
}

if (state === 'loading') {
  screen.innerHTML = '<h1>募集一覧</h1><p role="status">読み込んでいます</p>';
} else if (state === 'empty') {
  screen.innerHTML = '<h1>募集一覧</h1><p role="status">募集中の勤務はありません</p>';
} else if (state === 'error') {
  screen.innerHTML = '<h1>募集一覧</h1><p role="alert">募集を取得できませんでした</p><button>再試行</button>';
  screen.querySelector('button').addEventListener('click', renderList);
} else if (state === 'unavailable') {
  screen.innerHTML = '<h1>募集詳細</h1><p role="status">この募集は利用できません</p>';
} else if (detail) {
  renderDetail();
} else {
  renderList();
}
