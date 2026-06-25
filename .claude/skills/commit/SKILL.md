---
name: commit
description: Creates atomic git commits by analyzing changes and grouping them logically. Use when staged or unstaged changes need to be committed, or when the user asks to commit, save changes, or create a commit.
disable-model-invocation: true
model: haiku
allowed-tools: Bash(git*), Read, Glob, Grep
argument-hint: [optional context]
---

# Git Commit

Create atomic commits following the conventions in this skill.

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

Group related changes. Each commit = one logical change.

## Step 3: For Each Atomic Commit

1. **Stage specific files** (NEVER `git add .` or `git add -A`):

   ```bash
   git add path/to/file1.ts path/to/file2.ts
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

- **Subject**: 50 chars max, imperative mood, capitalized, no period
- **Types**: feat, fix, refactor, perf, test, docs, style, build, ci, chore
- **Body**: 72 char wrap, explain what/why not how
- **NO attribution**: Never add Co-Authored-By or AI mentions
- **NO filler phrases**: Never add "for better consistency", "following best practices", "to improve maintainability", or similar generic justifications that add no specific value

## Examples

**Input**: Modified auth service to fix token bug
**Output**:

```
fix: Correct token expiration check in auth service

The previous implementation incorrectly compared timestamps,
causing premature session expiration.
```

**Input**: Added new validation function + tests
**Output** (2 commits):

```
feat: Add ownership percentage validation
```

```
test: Add tests for ownership percentage validation
```

## User Context

$ARGUMENTS
