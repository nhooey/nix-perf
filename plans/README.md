# Plans

Active multi-step engineering plans live under `plans/` as domain-first Markdown DAGs.
When the `plans` CLI is available on `PATH`, run `plans status` for rollups and `plans ready` for unblocked work waves.

## Active plans

| Plan                                                    | Kind                     | Essence                                                                                                                                                            |
| ------------------------------------------------------- | ------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| [Upstream cleanups](Upstream%20cleanups/_0-overview.md) | Refactor / consolidation | Retire the local `npins` `git-perf` package pin and temporary `xmlstarlet` JUnit XML workaround once upstream `NixOS/nixpkgs` and `kaihowl/git-perf` changes land. |

## Boundaries & cross-plan order

- **Upstream cleanups:** Scoped strictly to retiring temporary upstream stopgaps in `nhooey/nix-perf` (`npins` `git-perf` pin and `xmlstarlet` JUnit filter plus its 3-state canary) as upstream fixes land; feature additions to `bench` or `gitPerf` belong in separate plans.
