# FORK.md

Fork of `melgarafael/DeskcommCRM`. Goal: a separate product, English-first, then more languages, with its own UI and brand.

## Branches

| Branch | Role |
|---|---|
| `upstream/main` | Upstream truth. Read-only. |
| `main` | Mirror of `upstream/main`. Never commit here. |
| `product` | Our work. Default branch for all changes. |

## Syncing

```bash
bash scripts/sync-upstream.sh
```

Merge only. Never rebase or force-push `product`. `git rerere` is on, so a resolved conflict is remembered.

After each sync:
1. `pnpm i18n:cobertura`. Upstream edits to a Portuguese string leave our English key stale with no merge conflict.
2. `pnpm i18n:faltando en --gravar`, then translate.
3. `pnpm checar:colisao-de-migration`. Renumber ours if upstream took the number.
4. `pnpm typecheck && pnpm test:unit`, and `pnpm test:db` if schema changed.

## Deliberate divergences

Re-check each one after every sync.

| Area | Where | Notes |
|---|---|---|
| English default and catalog | `lib/i18n/traducoes/en.json`, `lib/i18n/dicionario.ts` | Portuguese text is the key, so upstream string edits go stale here. |
| Locale-aware money | `lib/money.ts`, `lib/i18n/numeros.ts` | Upstream `formatValorDoNegocio` kept. |
| Lead notices in English | `lib/escalacao/aviso-ao-lead.ts` | `TEXTOS` table gained an `en` entry. |
| Installer prompts | `hostgator-setup-kit/install.sh`, `_i18n.sh` | English prompt goes through `t()`. |
| Fast-check selector | `vitest.cercas.ts` | Follows relative `.json` imports as pure data so the i18n guard stays in `pnpm cercas`. |
| Org-language seeds | migration 0433, `baseline.sql` appendix | Sits before the anon sweep block. |
| Default brand name | `.env.local` (`APP_NAME=NestComCRM`), `hostgator-setup-kit/install.sh` defaults | Product graphic logo is gated to `DEFAULT_APP_NAME` ("DeskcommCRM") in `lib/branding.ts`; setting `APP_NAME` elsewhere hides the graphic mark and renders plain "NestComCRM" text everywhere via each consumer's existing fallback. Core files untouched. |
| Local Supabase listens on loopback | `scripts/local-supabase.sh`, `scripts/local-stack.sh`, `ubuntu-local-installer.sh` | `start` publishes :54321/:54322 on 127.0.0.1. The VM stack and installer set `SUPABASE_BIND_ADDRESS=0.0.0.0` because their containers use the VM IP. `start` applies `baseline.sql` only when `auth.users` is empty (after a sync, back up and run `apply-baseline`), and the CLI is pinned to `supabase@2.117.0`. |
| Local app port is 3128 | `docker-compose.local.yml`, `scripts/local-env.sh`, `supabase/config.toml` | Port 3000 collides with other projects on this machine. `ubuntu-local-installer.sh` still starts at 3000 inside its VM. |
| `CLAUDE.md` is a pointer file | `CLAUDE.md`, `docs/doctrine/*.md`, `AGENTS.md`, `tests/unit/prova-em-par-esta-escrita.test.ts` | The doctrine text moved verbatim to `docs/doctrine/` (HQ-213). Upstream edits to `CLAUDE.md` will conflict on every sync: keep ours, then re-apply the upstream addition in the matching `docs/doctrine/` file (the table in `CLAUDE.md` maps topic to file; the Definition of Done is `definition-of-done.md`). |

## Rules to keep conflicts small

- Brand and look go through `platform_branding` and the tokens in `app/globals.css`, not component edits.
- Generic improvements (i18n tooling, locale-aware formatting) go upstream as PRs.
- Our own migrations should use a distinct number range so they never collide with upstream's.

## Not yet done

- Own image publishing: `update.sh` and compose still pull upstream's GHCR images.
- `pnpm test:db` for migration 0433 and the e2e suite have not been run.
- License and naming review for the rebrand.
