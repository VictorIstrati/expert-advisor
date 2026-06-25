---
name: commit
description: Creates atomic git commits by analyzing changes and grouping them logically. Use when staged or unstaged changes need to be committed, or when the user asks to commit, save changes, or create a commit.
disable-model-invocation: true
model: haiku
allowed-tools: Bash(git*), Read, Glob, Grep
argument-hint: [optional context]
---

# Git Commit

Create atomic commits following the conventions in this skill. Each commit is one
logical change, with a message that explains what and why.

## Progress Checklist

Copy and track progress:

```
Commit Progress:
- [ ] Step 1: Analyze all changes
- [ ] Step 2: Group into atomic commits
- [ ] Step 3: Create commits (repeat per group)
```

## Step 1: Analyze Changes

```bash
git status && git diff && git diff --cached && git log --oneline -5
```

## Step 2: Group into Atomic Commits

Group related changes. Each commit = one logical change. If you can't summarize a
group in a 50-character subject, it's probably two commits.

✅ Separate commits: add a filter → fix a bug in it → update its tests.
❌ One commit mixing: add filter + unrelated formatting + docs.

## Step 3: For Each Atomic Commit

1. **Stage specific files** (NEVER `git add .` or `git add -A`):

   ```bash
   git add Include/BreakoutEA/RangeCalculator.mqh
   ```

2. **Verify staged changes**:

   ```bash
   git diff --cached --stat
   ```

3. **Commit** (use HEREDOC for proper formatting):

   ```bash
   git commit -m "$(cat <<'EOF'
   <type>: <Subject in imperative mood>

   <Optional body: what and why, wrapped at 72 chars>
   EOF
   )"
   ```

## Commit Rules

- **Subject**: 50 chars max (72 hard limit), imperative mood, capitalized, no period.
  Test: "If applied, this commit will **<subject>**."
- **Blank line** between subject and body.
- **Body**: wrap at 72 chars; explain *what* and *why*, not *how* (the code shows how).
  Optional for trivial changes.
- **Types**: `feat`, `fix`, `refactor`, `perf`, `test`, `docs`, `style`, `build`, `ci`, `chore`.
- **Footer** (optional): `Resolves: #123`, `Fixes: #456`, `Related to: #789`.
- **NO attribution**: never add `Co-Authored-By` or any AI/automation mention.
- **NO emoji** in commit messages.
- **NO filler phrases**: avoid "for better consistency", "following best practices",
  "to improve maintainability", or other generic justifications that add no specific value.

## Before Committing

- [ ] Entry point compiles in MetaEditor (F7) with 0 errors, 0 warnings
- [ ] Unit tests pass (`RunUnitTests.mq5` reports `ALL TESTS PASSED`)
- [ ] No leftover debug `Print()` statements or commented-out code
- [ ] No build artifacts staged (`.ex5` are git-ignored, rebuilt on compile)
- [ ] Code follows the project's MQL5 conventions (see CLAUDE.md)

## Examples

**Simple (no body):**

```
fix: Correct pip-to-point conversion on 5-digit quotes
```

**Feature with explanation:**

```
feat: Add OCO straddle order placement

Place a buy-stop above and a sell-stop below the computed range on
each new closed bar, with an ATR-based stop and a 2:1 take profit.
Levels are normalized to the symbol digits and validated against
SYMBOL_TRADE_STOPS_LEVEL so the broker does not reject them; the
opposite leg is cancelled once one side fills.

Resolves: #12
```

**Logic + tests (two commits):**

```
refactor: Extract range logic into RangeCalculator
```

```
test: Add RangeCalculator unit tests
```

## User Context

$ARGUMENTS
