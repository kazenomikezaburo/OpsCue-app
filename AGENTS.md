<!-- BEGIN:nextjs-agent-rules -->

# This is NOT the Next.js you know

This version has breaking changes — APIs, conventions, and file structure may all differ from your training data. Read the relevant guide in `node_modules/next/dist/docs/` (resolved from this file's directory; in monorepos the `next` package may not be visible from the repo root) before writing any code. Heed deprecation notices.

This block is written and re-added by `next dev` — verify at `node_modules/next/dist/server/lib/generate-agent-files.js`. Removing it from a diff only re-creates the uncommitted change; committing it with your work keeps the tree clean.

<!-- END:nextjs-agent-rules -->

# OpsCue Rules

- Stack: Next.js 16 App Router + TypeScript + Tailwind + Supabase/PostgreSQL/Auth.
- Default to Server Components; use `"use client"` only when interaction or browser APIs require it.
- Put reads/data access in `lib/*`, writes in Server Actions, and keep business logic out of UI components.
- Never bypass RLS, expose `service_role`/secrets, trust client-side roles, or weaken security tests.
- `public.profiles.account_type` is the source of truth for roles; enforce route guards server-side and security with RLS.
- Use new migrations for DB changes; never rewrite applied migrations or modify remote Supabase without explicit instruction.
- For UI work, consult only relevant sections of `docs/dispatch-os-ui-ux-v1.md` and `docs/dispatch-os-ui-patterns-v1.md`; do not change DB/domain/security rules.
- Prefer the smallest scoped change; avoid unrelated refactors, file moves, dependencies, or feature additions.
- Use Zod/server-side validation, avoid `any`, preserve existing behavior, and prevent N+1 queries.
- Run only checks permitted by the user and relevant to changed code; use git diff --check only within the permitted scope. Do not auto-run integration/RLS tests, DB/SQL, Docker, Auth, AWS, or migration application. These require separate explicit authorization; integration/RLS tests also require a dedicated isolated DB, safe fixtures, and a fail-closed shared executor. Report changes, actual verification, and blockers concisely.
## Scope and migrated specifications

- Prioritize the user's explicit authorization scope. Read-only tasks stay read-only; preserve unrelated uncommitted work. Do not infer GitHub sharing, migration application, account creation, or deployment approval from document edits or source migration.
- Keep existing dispatch-os filenames and historical identifiers unchanged; use OpsCue for display names.
- Consult relevant sections of the five STEP 211 specifications:
  - [UI/UX guidelines](docs/dispatch-os-ui-ux-v1.md)
  - [UI patterns](docs/dispatch-os-ui-patterns-v1.md)
  - [Design Foundation](docs/dispatch-os-design-foundation-v1.md)
  - [Worker Journey and Shift Timeline contract](docs/ocv1-01-worker-journey-timeline-contract.md)
  - [Recruitment Visibility and Discovery contract](docs/ocv1-02a-recruitment-visibility-contract.md)
- Check [migration-manifest](docs/migration-manifest.md) for migration status, missing references, and execution restrictions. Copied specifications are not proof of current implementation or runtime safety.
- Offline safety guards and specification/model test success do not authorize live DB operations. assertIntegrationTarget returns executionAuthorized:false; never use its match result as execution permission.
- Protect the old dispatch-os DB/543xx environment and supabase_db_dispatch-os. New expected project/ports are opscue-app-dev / API55321 / DB55322; names and ports alone do not prove identity or isolation. Fail closed when target verification is incomplete.
- Protect the existing Manager's Auth/profile/password/branch access and DEMO-001. Do not repair, overwrite, delete, or recreate them without separate explicit authorization.
- Do not read or expose secret values from .env.local or credentials unless explicitly authorized for a necessary operation; never publish secrets in code, logs, GitHub, or command arguments. Keep existing RLS, authorization, and minimal-change rules intact.

## 作業開始と操作許可

Issue、採用済み契約、基準SHA、担当、専用作業領域、許可記録を照合する。既存の未コミット・未追跡作業は保持する。発効済みのDEC-13または個別承認に含まれる操作は、実装から検証・報告まで自律的に進める。Levelだけを根拠に操作を開始しない。

DEC-13は改訂PRのマージ、3人の合意、各担当の専用作業領域と実行条件の確認後に発効する。対象・コマンド・通信先・生成先を確認できる形で記録する。範囲外、対象不一致、承認失効、意図しない書込み・通信、保全対象への接触で該当操作を止める。

実DB受入が必須のPRは証拠が揃うまでDraftを維持し、マージしない。実装完了、製品受入、リリースを分ける。旧環境、I-2、HOLD・BLOCKED、FR-16の実接続制限を維持する。

## BEのLevel 3静的実装提案（PM個別継続承認）

#27のPM承認により、DEC-13未発効でもBEはDB・認可の既存仕様/コード調査、新規migrationファイルの作成、承認済みのDB不要の静的検証、Issue別専用ブランチへのcommit・push、提案用Draft PR作成を継続できる。設計の正式合意前でもBE推奨案を差分として提示し、PMが採用・変更・却下を判断する。#32〜#35の未確定設計は提案であり、DEC-04・05等の正式決定に読み替えない。

専用作業領域、正式origin、基準SHA/ブランチ、許可コマンド、固定runtime、通信先/生成先、公開可否、停止条件を確認し、push/PR作成がDB自動操作や外部配備を起動しないことを確認してから進める。未確認・対象不一致・想定外通信/書込み・未知hook・保全対象への接触では該当操作を停止する。既存migrationの変更、Draft解除、マージ、DB接続/SQL実行/migration適用、Auth/secret/実環境操作、配備/課金は対象外で別承認。追加費用0円、Infra凍結、既存HOLD・BLOCKEDを維持する。詳細はCONTRIBUTINGの同節と#27を参照。
