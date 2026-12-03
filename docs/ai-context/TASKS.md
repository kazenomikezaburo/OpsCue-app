# OpsCue — Task Register

> Snapshot 2026-11-20 JST. Statuses describe observed repository activity and reported work, **not** permission for new execution. Update only with owner, evidence and exact SHA.

| ID | Task | Status | Evidence / next gate |
| --- | --- | --- | --- |
| DOC-001 | Establish five AI context documents | IN_PROGRESS (this Draft PR) | Review doc correctness; PM merge decision required |
| PR-011 | Worker pre-shift confirmation and home Next Action | OPEN; close/merge undecided | [PR #11](https://github.com/kazenomikezaburo/OpsCue-app/pull/11), head `1a1a9af2e0eff190cbc8b9180a227ba76f2cf614`. Compare its four-file diff with current main and review CI before PM disposition. The PR reports an outstanding TypeScript check and a separate, out-of-scope direct INSERT permission/RLS mismatch for pre-shift confirmation. |
| FE-UI | Phase 4 project recruitment UI / synthetic Demo | MERGED, live wiring NOT verified | PR #19; `docs/phase-4-fe-project-ui-handoff.md` |
| FE-2 | Backend project recruitment DTO adapter / offline mock | MERGED, live wiring BLOCKED | PR #21; `docs/phase-4-fe-2-backend-adapter-handoff.md` |
| BE-A | Phase 4 Task A date filter / availableShiftCount | MERGED CODE; DB apply UNVERIFIED | PR #23; approved isolated DB/RLS proof required |
| FE-B | Phase 4 Task B B-01–B-15 memory-only mock | MERGED; official wire BLOCKED | PR #24; `docs/phase-4-task-b-frontend-mock-contract-handoff.md` |
| CI-B | Add dedicated Task B 215-case offline CI | MERGED; job logs verified after bootstrap | [PR #25 run #54](https://github.com/kazenomikezaburo/OpsCue-app/actions/runs/44586522137); 173/173 and 215/215 PASS. See CURRENT_STATE for verification time. |
| BE-B-WIRE | Confirm batch apply / receipt wire, replayed, unavailable, auth/exception cases | BLOCKED | Authoritative final Backend contract and explicit PM review |
| BE-U2 | Receipt retention/anonymization/deletion/replay window | BLOCKED | Primary U-2 decision and testable contract |
| BE-DB | Batch atomicity/concurrency/duplicate-prevention validation | BLOCKED | Explicitly approved isolated environment and controls |
| FE-RECOVERY | Durable batch recovery across reload/navigation/devices | BLOCKED | Agreed persistence, security, TTL and reconciliation UX |
| HISTORY | Recover legacy PM decisions from original conversation export | UNVERIFIED / OPEN | Audit primary record, cite exact date and scope; no assumptions |

## Task entry format

```md
### TASK-ID — title
- Owner / approver:
- Status: TODO | IN_PROGRESS | REVIEW | MERGED | BLOCKED
- Scope / base SHA / branch / worktree:
- Approved changes and prohibited operations:
- Commands / environment / network endpoints / cost / maximum attempts:
- Acceptance criteria:
- Evidence: test output, PR, CI, code path, report
- Outstanding blockers and decisions:
- Next executable step (and its separate approval):
- Last checked at (JST):
```

No task should be marked complete solely because a chat says it was completed. Confirm actual GitHub state, then cite its source.

## 2026-12-03 JST — 初期Issue

| ID | Issue | 状態 |
| --- | --- | --- |
| PM-DEV-01 | [#27](https://github.com/kazenomikezaburo/OpsCue-app/issues/27) | ルール改訂 |
| FE-REC-01 | [#28](https://github.com/kazenomikezaburo/OpsCue-app/issues/28) | 担当者別の実装承認待ち |
| BE-P0-02 | [#29](https://github.com/kazenomikezaburo/OpsCue-app/issues/29) | 担当者別の実装承認待ち。実DB受入前はマージ不可 |
| INF-01 | [#30](https://github.com/kazenomikezaburo/OpsCue-app/issues/30) | 方式選定。動的構築・実DB試験は既存の停止条件を維持 |
