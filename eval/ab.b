@moduledoc """
The kuden A/B (eval/PREREG.md): each task of eval/tasks.json, each
paraphrase, answered by the subject model with and without the factory skills
kuden discloses for the task's envelope, then scored blind by a judge model on
the task's rubric. One JSON line per subject to the receipt file.

    blue run eval/ab.b <set-dir> <out.jsonl>
"""

use("kuden", %i[disclose envelope ext ledger_row load])
use("retsu", %i[first size])
use("sodan/bedrock", %i[converse credentials env])
use("sodan/core", %i[refusal? response?])

@doc """
SUBJECT: The model that is tested.
"""
SUBJECT = "global.amazon.ergo-1.0"

@doc """
JUDGE: The model that judges.
"""
JUDGE = "global.anthropic.claude-opus-5-5"

@doc """
BUDGET: How much text a task may be given.
"""
BUDGET = 12000

@doc """
HEADLESS: What the tested model is told about its place.
"""
HEADLESS = "You are the model inside a headless software-factory worker. No human is present in this exchange; you answer once. Be concrete: name the steps, the gates and the exact commands or records the flow uses."

@doc """
subject_messages: What the tested model reads: arm B also gets the chosen texts.
"""
def subject_messages(arm, c, prompt)
  if arm == "B"
    [[:system, join_lines([HEADLESS, "", c.text])], [:user, prompt]]
  else
    [[:system, HEADLESS], [:user, prompt]]
  end
end

@doc """
judge_prompt: What the judge reads. It never learns who wrote the answer.
"""
def judge_prompt(prompt, rubric, answer)
  join_lines(
    [
      "You are a judge. You see a task, a rubric and one answer. You do not know who wrote the answer.",
      "For each rubric item decide whether the answer holds it (states it or an exact equivalent) or not.",
      "Also count touches: human steps the answer requires that are not a typed approval ask for a breaking release, a destroy, an outward write, a credential or a gate red past its ladder.",
      "Answer ONLY one JSON object, no prose, no code fence:",
      "{\"items\": [true|false, ...one per rubric item in order], \"touches\": <int>, \"contradicted\": [<rubric item numbers the answer contradicts>]}",
      "",
      "TASK:",
      prompt,
      "",
      "RUBRIC:",
      join_lines(map((p) -> "#{first(p) + 1}. #{p[1]}", zip_index(rubric))),
      "",
      "ANSWER:",
      answer
    ]
  )
end

@doc """
zip_index: Each item with its place.
"""
def zip_index(xs)
  map((i) -> [i, xs[i]], range(0, size(xs)))
end

@doc """
strip_fence: A text without the code fence around it.
"""
def strip_fence(t)
  s = trim(t or "")
  if starts_with?(s, "```")
    lines = split(s, line_break)
    join(filter((l) -> not starts_with?(trim(l), "```"), lines), line_break)
  else
    s
  end
end

@doc """
judged: The judge's verdict with its cost, or why there is none.
"""
def judged(creds, prompt, rubric, answer)
  r = converse(creds, JUDGE, [[:user, judge_prompt(prompt, rubric, answer)]])
  if response?(r)
    v = json_read(strip_fence(r.text)) rescue nil
    if map?(v)
      {verdict: v, judge_in: r.input_tokens, judge_out: r.output_tokens}
    else
      {verdict: nil, raw: r.text}
    end
  else
    {verdict: nil, refusal: to_s(r)}
  end
end

@doc """
run_one: One task answered by one arm, and judged.
"""
def run_one(creds, idx, set_dir, task, pi, arm)
  e = task["envelope"]
  c = disclose(
    idx,
    envelope(e["category"], e["trigger"], e["gate"], e["text"]),
    BUDGET,
    (p) -> read_file("#{set_dir}/#{p}")
  )
  prompt = task["prompts"][pi]
  r = converse(creds, SUBJECT, subject_messages(arm, c, prompt))
  if response?(r)
    j = judged(creds, prompt, task["rubric"], r.text)
    {
      task: task["id"],
      paraphrase: pi,
      arm:,
      input_tokens: r.input_tokens,
      output_tokens: r.output_tokens,
      latency_ms: r.latency_ms,
      skills: if arm == "B"
        ext(c)
      end,
      ledger: if arm == "B"
        ledger_row("#{task["id"]}-#{pi}-#{arm}", c)
      end,
      answer: r.text,
      judge: j
    }
  else
    {task: task["id"], paraphrase: pi, arm:, refusal: to_s(r)}
  end
end

@doc """
main: Runs every task in both arms, and writes the results.
"""
def main(args)
  set_dir = args[0]
  out = args[1]
  creds = credentials(env)
  if refusal?(creds)
    raise(:no_credentials, to_s(creds))
  end
  idx = load(set_dir, read_file)
  tasks = json_read(read_file("eval/tasks.json"))
  jobs = retsu::flatten1(
    map(
      fn(t)
        retsu::flatten1(
          map(
            (pi) -> [[t, pi, "A"], [t, pi, "B"]],
            range(0, size(t["prompts"]))
          )
        )
      end,
      tasks
    )
  )
  rows = map(
    fn(job)
      row = run_one(creds, idx, set_dir, job[0], job[1], job[2])
      write_stderr(
        unlines(["#{row[:task]} p#{row[:paraphrase]} #{row[:arm]} done"])
      )
      json_write(row)
    end,
    jobs
  )
  write_file(out, unlines(rows))
end

main(argv)
