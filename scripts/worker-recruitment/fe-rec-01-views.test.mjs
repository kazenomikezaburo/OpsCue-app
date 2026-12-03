import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import test from "node:test";
import vm from "node:vm";
import { Children, createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import ts from "typescript";

const require = createRequire(import.meta.url);
const received = [];
function Link({ href, id, className, children, ref }) {
  return createElement("a", { href, id, className, ref }, children);
}
function Controls(props) {
  received.push(props);
  return null;
}
function load(path) {
  const source = readFileSync(new URL("../../" + path, import.meta.url), "utf8");
  const { outputText, diagnostics } = ts.transpileModule(source, {
    fileName: path, reportDiagnostics: true,
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
  });
  assert.equal(diagnostics.length, 0);
  function resolve(name) {
    switch (name) {
      case "react": return require("react");
      case "react/jsx-runtime": return require("react/jsx-runtime");
      case "next/link": return { default: Link };
      case "./shift-detail-link": return load("components/worker/recruitment/shift-detail-link.tsx");
      case "@/components/worker/recruitment/worker-recruitment-application-controls":
        return { WorkerRecruitmentApplicationControls: Controls };
      default: throw new Error("Unexpected FE-REC-01 dependency: " + name);
    }
  }
  const exports = {};
  new vm.Script(outputText, { filename: path }).runInNewContext({ exports, require: resolve }, { timeout: 1000 });
  return exports;
}
const { WorkerRecruitmentList: List, WorkerRecruitmentDetail: Detail } = load("components/worker/recruitment/worker-recruitment.tsx");
const { RecruitmentState } = load("components/worker/recruitment/recruitment-state.tsx");
const item = {
  shiftId: "10000000-0000-4000-8000-000000000001", projectName: "合成案件", jobName: "受付",
  startsAt: "2026-12-04T00:00:00Z", endsAt: "2026-12-04T09:00:00Z",
  meetingAt: "2026-12-03T23:45:00Z", applicationDeadline: "2026-12-03T09:00:00Z",
  workplaceName: "合成会場", workplaceAddress: "架空市テスト町1丁目",
  hourlyWage: 1500, transportationFeeCap: 500, remainingCapacity: 2,
  requirements: [{ kind: "qualification", name: "合成資格" }],
  eligibility: { safeReasons: [] }, state: "available",
};
const render = (component, props) => renderToStaticMarkup(createElement(component, props));
const list = (shift = item, page = 0) => render(List, { items: [shift], page, hasMore: false });

test("list labels the server-provided schedule, place, pay, requirements and application state", () => {
  const html = list();
  for (const fact of ["勤務日時", "09:00", "18:00", "日本時間", "勤務地", item.workplaceName,
    item.workplaceAddress, "集合時刻", "08:45", "時給", "1,500円", "交通費", "上限500円",
    "必要な資格・スキル", "合成資格", "応募できます", "応募期限", "残り枠"]) assert.ok(html.includes(fact), fact);
});

test("an overnight shift across the year boundary retains both full dates in Japan time", () => {
  const overnight = { ...item, startsAt: "2026-12-31T14:30:00Z", endsAt: "2026-12-31T15:30:00Z" };
  for (const html of [list(overnight), render(Detail, { item: overnight })]) {
    for (const fact of ["2026/12/31", "2027/01/01", "23:30", "00:30", "日本時間"]) assert.ok(html.includes(fact), fact);
  }
});

test("detail includes years for the shift, meeting time and application deadline", () => {
  const html = render(Detail, { item });
  assert.equal(html.match(/2026\/12\/04/g)?.length, 2);
  assert.ok(html.includes("2026/12/03"));
});

test("null monetary values remain distinct from known zero values", () => {
  for (const component of [List, Detail]) {
    const show = (shift) => render(component, component === List ? { items: [shift], page: 0, hasMore: false } : { item: shift });
    const unknown = show({ ...item, hourlyWage: null, transportationFeeCap: null });
    assert.match(unknown, /未設定/);
    assert.doesNotMatch(unknown, /0円/);
    const zero = show({ ...item, hourlyWage: 0, transportationFeeCap: 0 });
    assert.match(zero, /0円/);
    assert.doesNotMatch(zero, /未設定/);
  }
});

test("empty later pages offer the previous page without claiming the complete recruitment set is empty", () => {
  const html = render(List, { items: [], page: 2, hasMore: false });
  assert.match(html, /role="status"/);
  assert.match(html, /このページに表示できる勤務はありません/);
  assert.doesNotMatch(html, /現在募集中の勤務はありません/);
  assert.match(html, /href="\/worker\/recruitment\?page=1"/);
});

test("details retain the page and shift anchor and pass the unchanged server state to controls", () => {
  for (const state of ["available", "available_with_warning", "applied", "not_eligible", "capacity_full", "deadline_passed", "accepted_waiting_assignment"]) {
    received.length = 0;
    const html = render(Detail, { item: { ...item, state }, page: 3 });
    assert.match(html, new RegExp('/worker/recruitment\\?page=3#shift-' + item.shiftId));
    assert.equal(received.length, 1);
    assert.equal(received[0].shiftId, item.shiftId);
    assert.equal(received[0].state, state);
  }
});

test("long public values are escaped and opaque backend reasons are not rendered", () => {
  const name = "長い名称".repeat(70) + "<script>private()</script>";
  const html = list({ ...item, projectName: name, workplaceAddress: name,
    eligibility: { safeReasons: ["required_conditions_not_met", "PRIVATE_SQL_DIAGNOSTIC"] } });
  assert.ok(html.includes("&lt;script&gt;private()&lt;/script&gt;"));
  assert.doesNotMatch(html, /<script>|PRIVATE_SQL_DIAGNOSTIC/);
  assert.match(html, /必要な資格・スキルを満たしていません/);
});

test("read states announce complete messages and render no automatic retry", () => {
  let attempts = 0;
  const onRetry = () => { attempts++; };
  for (const state of ["loading", "empty", "error"]) {
    const html = render(RecruitmentState, { state, onRetry });
    assert.match(html, /aria-atomic="true"/);
    assert.ok(html.includes(`role="${state === "error" ? "alert" : "status"}"`));
    if (state !== "error") assert.doesNotMatch(html, /<button/);
  }
  assert.equal(attempts, 0);
  const panel = RecruitmentState({ state: "error", onRetry });
  const button = Children.toArray(panel.props.children).find(child => child?.type === "button");
  button.props.onClick();
  assert.equal(attempts, 1);
});
