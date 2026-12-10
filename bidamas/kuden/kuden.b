@moduledoc """
kuden (口伝, oral teaching) — skills as typed context for a headless model.

A skill set arrives as a directory a build wrote: one `index.json` and, per
skill, its `SKILL.md` and `references/`. kuden reads the index, routes a task's
envelope (category, trigger, failing gate, free text) to the skills that carry
it, and discloses them in tiers under a token budget: tier 0 every
description (the router), tier 1 the chosen bodies, tier 2 a reference only
when the model asks for it by the `skill_reference` tool. What loaded is a
record, so the socket envelope carries it in `ext.kuden` and the ledger keeps
one row per call. kuden reads no file itself: the caller passes a reader.

    i = index_of(json_read(sample_json))
    c = disclose(i, envelope("", "red_gate", "generator_gap", ""), 4000, sample_reader)
    map((d) -> d.name, filter((d) -> d.tier == 1, c.loaded)) #=> ["triage"]
"""

use("junjo", [:sort_with])
use("kyohi", %i[ok ok? refusal refusal_of refused value why])
use("moji", [:words])
use("retsu", %i[first is_empty size])

@doc """
skill is one entry of a set: its name, the description the router shows, the
keywords and routes an envelope matches, the eval tasks it must carry, the
skills it points to, its body file and its reference files.

    skill("a", "Do a", [], [], [], [], file("a/SKILL.md", 8, "a"), []).name #=> "a"
"""
record skill(
  name,
  description,
  keywords,
  routes,
  evals,
  references,
  body,
  files
)

@doc """
file is one disclosable file: its path inside the set, its size in bytes and
its title (the first heading).

    file("a/SKILL.md", 8, "a").bytes #=> 8
"""
record file(path, bytes, title)

@doc """
index is a whole set as kuden reads it: the set's name, its skills in name
order, and the tool map (a harness-only tool named in a body, and the factory
equivalent).

    index("factory", [], []).set #=> "factory"
"""
record index(set, skills, tools)

@doc """
envelope is what a task tells the router: its category, its trigger, the gate
that failed (each a word or ""), and free text.

    envelope("C01", "red_gate", "freshness", "").gate #=> "freshness"
"""
record envelope(category, trigger, gate, text)

@doc """
disclosure is one piece put in front of the model: the skill, the tier (0
router, 1 body, 2 reference), the path, and its token estimate.

    disclosure("a", 1, "a/SKILL.md", 2).tier #=> 1
"""
record disclosure(name, tier, path, tokens)

@doc """
context is one call's disclosed skills: the set, the routed names with their
scores, what loaded, what the budget dropped, the budget and the tokens used,
the tool rows the loaded bodies need, and the text itself.

    context("s", [], [], [], 10, 0, [], "").budget #=> 10
"""
record context(set, routed, loaded, dropped, budget, used, tools, text)

@doc """
tokens: the token estimate of a text of `bytes` bytes, four bytes a token,
rounded up; the budget unit every tier is charged in.

    tokens(9) #=> 3
"""
def tokens(bytes)
  floor((bytes + 3) / 4)
end

@doc """
sample_json: a three-skill set in the index format `skill-lint export`
writes; the fixture every example reads.

    size(json_read(sample_json)["skills"]) #=> 3
"""
def sample_json()
  json_write(
    {
      kuden: "1",
      set: "factory",
      skills: [
        {
          name: "onboard",
          description: "Add an integration to the factory flow",
          keywords: ["add an integration", "matrix row"],
          routes: ["category:C01"],
          evals: ["add an integration for a new SDK"],
          references: ["triage"],
          body: {path: "onboard/SKILL.md", bytes: 400, title: "onboard"},
          files: []
        },
        {
          name: "triage",
          description: "Triage a red factory gate",
          keywords: ["red gate", "failed_gate"],
          routes: %w[trigger:red_gate gate:generator_gap],
          evals: ["triage this red gate receipt"],
          references: [],
          body: {path: "triage/SKILL.md", bytes: 800, title: "triage"},
          files: [
            {
              path: "triage/references/classes.md",
              bytes: 1200,
              title: "Classes"
            }
          ]
        },
        {
          name: "operate",
          description: "Observe and replay the factory flow",
          keywords: ["replay a spec"],
          routes: [],
          evals: ["replay one row"],
          references: [],
          body: {path: "operate/SKILL.md", bytes: 600, title: "operate"},
          files: []
        }
      ],
      tools: {"grafana MCP" => "the metrics reader"}
    }
  )
end

@doc """
sample_reader: a reader over the sample set: the text of a path, sized as the
index says, and nil for a path the set does not hold.

    size(chars(sample_reader("onboard/SKILL.md"))) #=> 400
"""
def sample_reader(path)
  sizes = [
    ["onboard/SKILL.md", 400],
    ["triage/SKILL.md", 800],
    ["operate/SKILL.md", 600],
    ["triage/references/classes.md", 1200]
  ]
  hit = retsu::find_first((p) -> first(p) == path, sizes)
  if hit.nil?
    nil
  else
    join(map((_i) -> "x", range(0, hit[1])), "")
  end
end

def file_of(m)
  file(m["path"] or "", m["bytes"] or 0, m["title"] or "")
end

def skill_of(m)
  skill(
    m["name"] or "",
    m["description"] or "",
    m["keywords"] or [],
    m["routes"] or [],
    m["evals"] or [],
    m["references"] or [],
    file_of(m["body"] or {}),
    map(file_of, m["files"] or [])
  )
end

@doc """
index_problems: every reason `index_of` would refuse a parsed index, as
refusals: a version kuden does not read, a skill with no name or no body, two
skills of one name. A sound index answers [].

    index_problems(json_read(sample_json)) #=> []
"""
def index_problems(m)
  if not map?(m)
    [refusal(:bad_index, "an index is a JSON object, got #{to_s(m)}")]
  else
    skills = m["skills"] or []
    names = map((s) -> s["name"] or "", skills)
    append(
      if m["kuden"] == "1"
        []
      else
        [
          refusal(
            :bad_version,
            "kuden reads index version 1, got #{to_s(m["kuden"])}"
          )
        ]
      end,
      map(
        fn(s)
          refusal(
            :bad_skill,
            "a skill needs a name and a body path: #{to_s(s)}"
          )
        end,
        filter(
          fn(s)
            (s["name"] or "") == "" or ((s["body"] or {})["path"] or "") == ""
          end,
          skills
        )
      ),
      map(
        (n) -> refusal(:duplicate, "two skills are named #{n}"),
        filter((n) -> size(filter((x) -> x == n, names)) > 1, distinct(names))
      )
    )
  end
end

@doc """
index_of: a parsed `index.json` as an `index`, or a raise naming every
problem `index_problems` finds; skills keep the file's order.

    size(index_of(json_read(sample_json)).skills) #=> 3
"""
def index_of(m)
  problems = index_problems(m)
  if not is_empty(problems)
    raise(:bad_index, join(map(why, problems), "; "))
  end
  tools = m["tools"] or {}
  index(m["set"] or "", map(skill_of, m["skills"] or []), map_entries(tools))
end

@doc """
load: the index of the set rendered at `dir`, read through `read`, a function
from a path to text, so a test and the factory host each decide what reading
means.

    load("/set", (_p) -> sample_json).set #=> "factory"
"""
def load(dir, read)
  index_of(json_read(read("#{dir}/index.json")))
end

def terms(text)
  filter(
    (w) -> size(chars(w)) > 3,
    words(
      join(
        map(
          fn(c)
            if contains?("abcdefghijklmnopqrstuvwxyz0123456789_", c)
              c
            else
              " "
            end
          end,
          chars(downcase(text or ""))
        ),
        ""
      )
    )
  )
end

def route_hits(s, e)
  wanted = filter(
    (r) -> not ends_with?(r, ":"),
    [
      "category:#{e.category or ""}",
      "trigger:#{e.trigger or ""}",
      "gate:#{e.gate or ""}"
    ]
  )
  size(filter((r) -> member?(r, wanted), s.routes))
end

@doc """
score: how strongly an envelope routes to a skill: ten per exact route
(`category:`, `trigger:`, `gate:`), three per keyword phrase in the envelope's
text, one per shared description term of four letters or more. Deterministic: no model decides what
a model reads.

    score(skill("t", "Triage a red gate", ["red gate"], ["gate:freshness"], [], [], file("t", 1, ""), []), envelope("", "", "freshness", "the red gate broke")) #=> 14
"""
def score(s, e)
  text = downcase(
    join([e.text or "", e.category or "", e.trigger or "", e.gate or ""], " ")
  )
  env_terms = terms(text)
  10 * route_hits(s, e) +
    3 * size(filter((k) -> contains?(text, downcase(k)), s.keywords)) +
    size(filter((t) -> member?(t, env_terms), distinct(terms(s.description))))
end

@doc """
route: the skills an envelope reaches, as [name, score] pairs, highest score
first and name order between equals; a skill that scores 0 is not routed.

    route(index_of(json_read(sample_json)), envelope("", "red_gate", "", "")) #=> [["triage", 10]]
"""
def route(i, e)
  scored = filter((p) -> p[1] > 0, map((s) -> [s.name, score(s, e)], i.skills))
  sort_with(
    fn(a, b)
      if a[1] == b[1]
        compare(first(a), first(b))
      else
        compare(b[1], a[1])
      end
    end,
    scored
  )
end

@doc """
router_text: tier 0, the router: one line per skill, its name and
description, so the model knows what exists before anything loads.

    starts_with?(router_text(index_of(json_read(sample_json))), "Skills in set factory") #=> true
"""
def router_text(i)
  join_lines(
    append(
      ["Skills in set #{i.set} (name: what it carries):"],
      map((s) -> "- #{s.name}: #{s.description}", i.skills)
    )
  )
end

def skill_named(i, name)
  retsu::find_first((s) -> s.name == name, i.skills)
end

def tool_rows_for(i, bodies)
  filter((row) -> any?((b) -> contains?(b, first(row)), bodies), i.tools)
end

@doc """
disclose: one call's skills under `budget` tokens. Tier 0 (the router) always
loads; then the routed bodies in rank order while each fits, at most `k` of
them (3 by default, `opts[:k]`); a body that does not fit is dropped, named,
never cut. The text lists each loaded skill's references by path and title,
which the model reads on demand through `skill_reference`.

    c = disclose(index_of(json_read(sample_json)), envelope("C01", "red_gate", "", ""), 4000, sample_reader)
    map((d) -> d.name, filter((d) -> d.tier == 1, c.loaded)) #=> ["onboard", "triage"]
"""
def disclose(i, e, budget, read, opts?)
  k = (opts or {})[:k] or 3
  router = router_text(i)
  base = disclosure("*", 0, "index.json", tokens(size(chars(router))))
  routed = route(i, e)
  chosen = reduce(
    fn(acc, pair)
      s = skill_named(i, first(pair))
      text = read(s.body.path)
      cost = tokens(size(chars(text or "")))
      loaded = acc[:loaded]
      if text.nil?
        assoc(acc, :dropped, append(acc[:dropped], [[s.name, :unreadable]]))
      elsif size(filter((d) -> d.tier == 1, loaded)) >= k
        assoc(acc, :dropped, append(acc[:dropped], [[s.name, :over_k]]))
      elsif acc[:used] + cost > budget
        assoc(acc, :dropped, append(acc[:dropped], [[s.name, :over_budget]]))
      else
        {
          loaded: append(loaded, [disclosure(s.name, 1, s.body.path, cost)]),
          bodies: append(acc[:bodies], [[s, text]]),
          dropped: acc[:dropped],
          used: acc[:used] + cost
        }
      end
    end,
    {loaded: [base], bodies: [], dropped: [], used: base.tokens},
    routed
  )
  bodies = chosen[:bodies]
  tools = tool_rows_for(i, map((b) -> b[1], bodies))
  text = join_lines(
    append(
      [router, ""],
      map(
        fn(b)
          s = first(b)
          join_lines(
            append(
              ["=== skill #{s.name} (#{s.body.path}) ===", b[1]],
              if is_empty(s.files)
                []
              else
                append(
                  ["References of #{s.name} (read one with skill_reference):"],
                  map((f) -> "- #{f.path}: #{f.title}", s.files)
                )
              end
            )
          )
        end,
        bodies
      ),
      if is_empty(tools)
        []
      else
        append(
          ["", "Tools these skills name, as this harness provides them:"],
          map((row) -> "- #{first(row)} = #{row[1]}", tools)
        )
      end
    )
  )
  context(
    i.set,
    routed,
    chosen[:loaded],
    chosen[:dropped],
    budget,
    chosen[:used],
    tools,
    text
  )
end

@doc """
reference_tool: the tool definition (MCP shape) a call carries so the model
can ask for a reference of a loaded skill; the socket returns the call as data
(MSS-10) and `reference` answers it. Its enum lists exactly the readable
paths.

    reference_tool(disclose(index_of(json_read(sample_json)), envelope("", "red_gate", "", ""), 4000, sample_reader), index_of(json_read(sample_json)))[:input_schema][:properties][:path][:enum] #=> ["triage/references/classes.md"]
"""
def reference_tool(c, i)
  paths = reference_paths(c, i)
  {
    name: "skill_reference",
    description: "Read one reference file of a loaded skill, by path.",
    input_schema: {
      type: "object",
      properties: {path: {type: "string", enum: paths}},
      required: ["path"]
    }
  }
end

def reference_paths(c, i)
  retsu::flatten1(
    map(
      fn(d)
        s = skill_named(i, d.name)
        if s.nil?
          []
        else
          map((f) -> f.path, s.files)
        end
      end,
      filter((d) -> d.tier == 1, c.loaded)
    )
  )
end

@doc """
reference: answer one `skill_reference` call as a kyohi result: ok of
[context, text] with the file charged to the budget as tier 2, or refused
naming why (a path no loaded skill holds, a file over the budget left, a
reader that cannot read it).

    c = disclose(index_of(json_read(sample_json)), envelope("", "red_gate", "", ""), 4000, sample_reader)
    first(value(reference(c, index_of(json_read(sample_json)), "triage/references/classes.md", sample_reader))).used > c.used #=> true
"""
def reference(c, i, path, read)
  if not member?(path, reference_paths(c, i))
    refused(
      refusal(:not_loaded, "#{path} is not a reference of a loaded skill")
    )
  else
    text = read(path)
    if text.nil?
      refused(refusal(:unreadable, "#{path} cannot be read"))
    else
      cost = tokens(size(chars(text)))
      if c.used + cost > c.budget
        refused(
          refusal(
            :over_budget,
            "#{path} costs #{cost} tokens, #{c.budget - c.used} left"
          )
        )
      else
        owner = first(split(path, "/"))
        ok(
          [
            context(
              c.set,
              c.routed,
              append(c.loaded, [disclosure(owner, 2, path, cost)]),
              c.dropped,
              c.budget,
              c.used + cost,
              c.tools,
              c.text
            ),
            text
          ]
        )
      end
    end
  end
end

@doc """
messages: the context as the first message of a consultation, in the
`[role, text]` pairs `sodan::call` takes: the stable skill prefix first, so a
provider's prefix cache can hold it.

    first(first(messages(context("s", [], [], [], 1, 0, [], "T")))) #=> :system
"""
def messages(c)
  [[:system, c.text]]
end

def disclosure_map(d)
  {name: d.name, tier: d.tier, path: d.path, tokens: d.tokens}
end

@doc """
ext: the record the socket envelope carries under `ext.kuden`: the set, what
loaded by tier, what was dropped and why, the budget and the tokens used.

    ext(context("s", [], [], [["a", :over_budget]], 9, 1, [], ""))[:dropped] #=> [{name: "a", why: "over_budget"}]
"""
def ext(c)
  {
    set: c.set,
    loaded: map(disclosure_map, c.loaded),
    dropped: map((p) -> {name: first(p), why: to_s(p[1])}, c.dropped),
    budget: c.budget,
    used: c.used
  }
end

@doc """
ledger_row: the one ledger row a call writes about its skills, keyed by the
socket's `call_id`: the skills loaded at each tier and the tokens they cost.

    ledger_row("01J", context("s", [], [disclosure("a", 1, "a/SKILL.md", 5)], [], 9, 5, [], ""))[:bodies] #=> ["a"]
"""
def ledger_row(call_id, c)
  {
    call_id:,
    set: c.set,
    routed: map(first, c.routed),
    bodies: map((d) -> d.name, filter((d) -> d.tier == 1, c.loaded)),
    references: map((d) -> d.path, filter((d) -> d.tier == 2, c.loaded)),
    dropped: map(first, c.dropped),
    used: c.used,
    budget: c.budget
  }
end

@doc """
kanji: the kanji kuden is named by.

    kanji #=> "口伝"
"""
def kanji()
  "口伝"
end

test "kuden is named by its kanji"
  assert kanji == "口伝"
end

test "an empty set routes nothing and discloses only the router"
  i = index_of({"kuden" => "1", "set" => "e", "skills" => []})
  c = disclose(i, envelope("", "", "", "anything"), 100, (_p) -> nil)
  assert route(i, envelope("", "", "", "x")) == []
  assert map((d) -> d.tier, c.loaded) == [0]
  assert c.dropped == []
end

test "the sample set: a red gate routes to triage first, by an exact route"
  i = index_of(json_read(sample_json))
  assert route(i, envelope("", "red_gate", "generator_gap", "")) ==
    [["triage", 20]]
  assert first(
    first(route(i, envelope("", "", "", "please add an integration")))
  ) == "onboard"
end

test "the budget drops a body whole and names it, never cuts it"
  i = index_of(json_read(sample_json))
  e = envelope("C01", "red_gate", "", "")
  roomy = disclose(i, e, 4000, sample_reader)
  tight = disclose(i, e, 300, sample_reader)
  assert size(filter((d) -> d.tier == 1, roomy.loaded)) == 2
  assert map((d) -> d.name, filter((d) -> d.tier == 1, tight.loaded)) ==
    ["onboard"]
  assert tight.dropped == [["triage", :over_budget]]
  assert tight.used <= 300
end

test "k bounds the bodies and the router always loads"
  i = index_of(json_read(sample_json))
  c = disclose(
    i,
    envelope("C01", "red_gate", "", ""),
    4000,
    sample_reader,
    {k: 1}
  )
  assert size(filter((d) -> d.tier == 1, c.loaded)) == 1
  assert first(c.loaded).tier == 0
end

test "a reference loads on demand, charged as tier 2, and is refused otherwise"
  i = index_of(json_read(sample_json))
  c = disclose(i, envelope("", "red_gate", "", ""), 4000, sample_reader)
  r = value(reference(c, i, "triage/references/classes.md", sample_reader))
  assert first(r).used == c.used + 300
  assert retsu::last(first(r).loaded).tier == 2
  assert not ok?(reference(c, i, "onboard/references/none.md", sample_reader))
  assert kyohi::kind(
    refusal_of(reference(c, i, "operate/SKILL.md", sample_reader))
  ) == :not_loaded
  small = disclose(i, envelope("", "red_gate", "", ""), 450, sample_reader)
  assert kyohi::kind(
    refusal_of(
      reference(small, i, "triage/references/classes.md", sample_reader)
    )
  ) == :over_budget
end

test "the envelope ext and the ledger row agree with what loaded"
  i = index_of(json_read(sample_json))
  c = disclose(i, envelope("", "red_gate", "", ""), 4000, sample_reader)
  row = ledger_row("C1", c)
  assert row[:bodies] == ["triage"]
  assert row[:used] == c.used
  assert size(ext(c)[:loaded]) == size(c.loaded)
  assert messages(c) == [[:system, c.text]]
end

test "a bad index is refused naming every problem"
  assert size(
    index_problems(
      {
        "kuden" => "2",
        "skills" => [
          {"name" => "a"},
          {"name" => "a", "body" => {"path" => "p"}}
        ]
      }
    )
  ) == 3
  assert index_problems([]) != []
  assert kyohi::raised(() -> index_of({"kuden" => "9"})) == :bad_index
end

test "every branch the factory can reach: a missing file, unequal scores, tools, an unreadable reference, a foreign index"
  i = index_of(json_read(sample_json))
  assert sample_reader("nowhere/SKILL.md").nil?
  assert route(i, envelope("C01", "red_gate", "generator_gap", "")) ==
    [["triage", 20], ["onboard", 10]]
  blind = disclose(i, envelope("C01", "", "", ""), 4000, (_p) -> nil)
  assert blind.dropped == [["onboard", :unreadable]]
  mapped = disclose(
    i,
    envelope("C01", "", "", ""),
    4000,
    (_p) -> "read it with the grafana MCP"
  )
  assert mapped.tools == [["grafana MCP", "the metrics reader"]]
  c = disclose(i, envelope("", "red_gate", "", ""), 4000, sample_reader)
  gone = reference(
    c,
    i,
    "triage/references/classes.md",
    fn(p)
      if ends_with?(p, "SKILL.md")
        "x"
      end
    end
  )
  assert kyohi::kind(refusal_of(gone)) == :unreadable
  assert reference_paths(
    c,
    index_of({"kuden" => "1", "set" => "e", "skills" => []})
  ) == []
end
