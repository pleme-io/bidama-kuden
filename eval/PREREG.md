# kuden A/B: does the factory model carry the factory skills? (pre-registered 2026-12-10)

Written before the first subject call. `eval/ab.b` runs it; the receipt is
`eval/RESULT-2026-12-10.md`.

| Item | Value |
|---|---|
| Subject model | `global.amazon.ergo-1.0` (Bedrock, us-east-2), both arms, same settings |
| Arm A | the headless-worker system line + the task |
| Arm B | the same, plus the skills kuden discloses for the task's envelope (set `factory`, budget 12,000 tokens, k 3) |
| Tasks | `eval/tasks.json`: 6 tasks from the tagged skills' evals x 2 paraphrases = 12 subjects per arm |
| Judge | `global.anthropic.claude-opus-5-5`, differs from the subject (MSS-19); sees task, rubric and answer only, never the arm; each answer judged in its own call |
| Score | rubric items held / items (0-1) per subject |
| Task success | score >= 0.7 |
| Touches | human steps the answer requires outside the closed ask set (judge-counted) |
| Cost | input and output tokens per arm (as Bedrock reports) |
| Validity gate | invalid at this difficulty if arm A's mean >= 0.9 (ceiling) or both means <= 0.1 (floor) |
| Win | B mean - A mean >= 0.15 and B success >= A success |
| Null | anything else is reported as measured, never re-run hunting for a win |
| Misreads | every rubric item the judge marks missed or contradicted in arm B is traced to the skill line that carries it; a fix goes in the skill, never the loader |
