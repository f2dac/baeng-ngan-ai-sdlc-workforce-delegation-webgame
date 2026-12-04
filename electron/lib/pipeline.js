// Project analysis + question generation with the selected LLM.
// 1) read the project context (details + documents + optional images)
// 2) ask the model for a project brief (ideas, solution, requirements, designs) and project-specific duties per role
// 3) generate the exact number of unique questions the team needs, in balanced (level, Business/Tech) buckets
"use strict";
const { chatEx, parseJson, cfgFor, isLocal } = require("./providers");
const { log } = require("./logger");

const MAX_TOKENS_CAP = 32000;

// Chat that must return JSON. Designed so "Model did not return JSON" almost never reaches the user:
//  • reasoning models spend hidden "thinking" tokens out of max_tokens — when a reply is cut off (truncated / empty)
//    we retry with double the budget and low reasoning effort instead of asking again with the same budget;
//  • a reply with prose around the JSON is repaired (fences, <think>, jsonrepair for cut-off JSON);
//  • only a complete reply without any JSON is sent back once with "JSON only".
// note(msg) shows a calm progress line; the raw replies go to application.log.
async function chatJson(settings, sel, messages, opts, cid, note) {
  let o = { ...opts, cid };
  let msgs = messages;
  let reasked = false;
  let last = null;
  const trace = opts.trace || (() => {});
  for (let attempt = 0; attempt < 3; attempt++) {
    const t0 = Date.now();
    trace(`> ${sel.model} · max ${o.maxTokens} tokens${o.reasoning ? " · effort " + o.reasoning : ""}${attempt ? " · try " + (attempt + 1) : ""}`);
    let r;
    try { r = await chatEx(settings, sel.provider, sel.model, msgs, o); }
    catch (e) { trace(`< error after ${((Date.now() - t0) / 1000).toFixed(1)} s: ${String(e.message || e).slice(0, 140)}`); throw e; }
    last = r;
    const u = r.usage || {};
    trace(`< ${((Date.now() - t0) / 1000).toFixed(1)} s · ${u.out != null ? u.out + " tokens" : "reply"}${u.reasoning ? ` (${u.reasoning} thinking)` : ""} · ${r.finish || "done"}`);
    try {
      const j = parseJson(r.text);
      log.debug("llm", "llm.reply", "json ok", { cid, ms: Date.now() - t0, finish: r.finish, usage: r.usage, maxTokens: o.maxTokens, attempt });
      return j;
    } catch (e) {
      log.warn("llm", "json.missing", e.message, { cid, attempt, finish: r.finish, truncated: r.truncated, usage: r.usage, maxTokens: o.maxTokens, replyChars: String(r.text || "").length, reply: String(r.text || "").slice(0, 800) });
      if (r.truncated || !String(r.text || "").trim()) {
        o = { ...o, maxTokens: Math.min(MAX_TOKENS_CAP, Math.round((o.maxTokens || 4096) * 2)), reasoning: o.reasoning || "low" };
        if (note) note("model reply was cut off — continuing with more room (" + o.maxTokens + " tokens)");
      } else if (!reasked) {
        reasked = true;
        msgs = [...messages, { role: "assistant", content: String(r.text).slice(0, 6000) },
          { role: "user", content: "Your reply was not valid JSON. Reply again with ONLY the JSON object (start with { and end with }), no explanation, no markdown." }];
        o = { ...o, temperature: 0.2 };
        if (note) note("asking the model to re-format its reply as JSON");
      } else break;
    }
  }
  const e = new Error("Model did not return JSON (" + String((last && last.text) || "").replace(/\s+/g, " ").slice(0, 80) + "…)");
  e.code = "NO_JSON";
  throw e;
}
const ROLE_DATA = require("./roles.json");

const CODES = ROLE_DATA.ROLE_ORDER;

function roleSheet() {
  return CODES.map((c) => {
    const r = ROLE_DATA.ROLES[c];
    return `- ${c} = ${r.en}: ${r.desc_en}`;
  }).join("\n");
}

function researchSheet() {
  return Object.entries(ROLE_DATA.REFS).map(([id, r]) => `[${id}] ${r.title} — ${r.who} (${r.year})`).join("\n");
}

function buildContext(req, budget) {
  const parts = [];
  parts.push(`PROJECT NAME: ${req.project.name || "(untitled)"}`);
  parts.push(`PROJECT DETAILS / IDEA (from the user):\n${req.project.details}`);
  const docs = (req.files || []).filter((f) => f.text && !f.error);
  if (docs.length) {
    const per = Math.max(1500, Math.floor(budget / docs.length));
    for (const d of docs) {
      const t = d.text.length > per ? d.text.slice(0, per) + "\n[…truncated…]" : d.text;
      parts.push(`=== DOCUMENT: ${d.name} ===\n${t}`);
    }
  }
  const imgs = (req.files || []).filter((f) => f.image);
  if (imgs.length) parts.push(`IMAGES ATTACHED: ${imgs.map((i) => i.name).join(", ")}`);
  return parts.join("\n\n");
}

const norm = (s) => String(s || "").toLowerCase().replace(/[\s\p{P}\p{S}]+/gu, "");
function trigrams(s) { const n = norm(s); const g = new Set(); for (let i = 0; i < n.length - 2; i++) g.add(n.slice(i, i + 3)); return g; }
function similar(a, b) {
  const A = trigrams(a), B = trigrams(b);
  if (!A.size || !B.size) return norm(a) === norm(b);
  let inter = 0; for (const x of A) if (B.has(x)) inter++;
  return inter / (A.size + B.size - inter) > 0.6;
}

function weightString(w) {
  let obj = {};
  if (typeof w === "string") { for (const tok of w.split(/[\s,]+/)) { const m = tok.match(/^([A-Z]{2})\D*(\d)$/i); if (m) obj[m[1].toUpperCase()] = +m[2]; } }
  else if (Array.isArray(w)) { for (const x of w) if (x && x.role) obj[String(x.role).toUpperCase()] = +x.points || +x.weight || 2; }
  else if (w && typeof w === "object") obj = Object.fromEntries(Object.entries(w).map(([k, v]) => [k.toUpperCase().slice(0, 2), +v]));
  const out = Object.entries(obj).filter(([k, v]) => CODES.includes(k) && v > 0).map(([k, v]) => [k, Math.max(1, Math.min(3, Math.round(v)))]).sort((a, b) => b[1] - a[1]).slice(0, 2);
  return out.map(([k, v]) => k + v).join(" ");
}

// MBTI preference tags of an option: E I S N T F J P, plus A (assertive) / X (turbulent). Max 3 tags.
const MB = new Set(["E", "I", "S", "N", "T", "F", "J", "P", "A", "X"]);
function mbtiTags(v) {
  const raw = Array.isArray(v) ? v : String(v || "").split(/[\s,/|+]+/);
  const out = [];
  for (let t of raw) {
    t = String(t).trim().toUpperCase();
    if (/^(TU|TURB|TURBULENT|-T)$/.test(t)) t = "X";
    if (/^(AS|ASSERTIVE|-A)$/.test(t)) t = "A";
    if (MB.has(t) && !out.includes(t)) out.push(t);
  }
  return out.slice(0, 3).join(" ");
}

function validQuestion(q, spec) {
  if (!q || typeof q !== "object") return null;
  const text = String(q.q || q.question || "").trim();
  const opts = q.options || q.o || q.choices;
  if (text.length < 8 || !Array.isArray(opts) || opts.length < 5) return null;
  const o = opts.slice(0, 5).map((x) => ({ t: String((x && (x.t || x.text || x.option)) || x || "").trim(), w: weightString(x && (x.w || x.weights || x.roles)), mb: mbtiTags(x && (x.mb || x.mbti)) }));
  if (o.some((x) => x.t.length < 2 || !x.w)) return null;
  return { lv: spec.lv, pv: spec.cat, tag: String(q.tag || q.topic || "").trim().slice(0, 40) || "topic", q: text, o };
}

// How many requests run at the same time. Cloud APIs answer several requests in parallel; a local server
// (LM Studio / Ollama / Docker) usually has one GPU, so parallel requests only queue up there.
function parallelFor(settings, sel) {
  const gen = settings.general || {};
  if (gen.parallel > 0) return Math.max(1, Math.min(8, gen.parallel | 0));
  let local = false;
  try { local = isLocal(cfgFor(settings, sel.provider)); } catch {}
  return local ? 1 : 6;
}

// Run async jobs with a concurrency limit; workers pick the next job as soon as they are free.
async function pool(items, limit, worker) {
  let next = 0;
  const runOne = async () => { while (next < items.length) { const i = next++; await worker(items[i], i); } };
  await Promise.all(Array.from({ length: Math.min(limit, items.length) }, runOne));
}

const sleep = (ms, signal) => new Promise((res) => { const t = setTimeout(res, ms); if (signal) signal.addEventListener("abort", () => { clearTimeout(t); res(); }); });

async function run(settings, req, onProgress, signal) {
  const sel = req.ai;
  const lang = req.lang || { code: "en", name: "English" };
  const gen = settings.general || {};
  const budget = gen.contextChars || 24000;
  const temperature = gen.temperature != null ? gen.temperature : 0.7;
  const fast = gen.fastMode !== false; // low reasoning effort + parallel requests
  const reasoning = fast ? "low" : "";
  const par = fast ? parallelFor(settings, sel) : 1;
  const ctx = buildContext(req, budget);
  const images = (gen.sendImages !== false) ? (req.files || []).filter((f) => f.image).slice(0, 4).map((f) => f.image) : [];
  const cid = req.__cid;
  const t0 = Date.now();
  const step = (stage, done, total, message) => onProgress && onProgress({ stage, done, total, message });
  // Activity feed: one entry per thing the agent does (plan, research, analysis, each question batch), each with
  // a status and detail lines the page shows in a collapsible list.
  const acts = {};
  const act = (id, patch = {}) => {
    const a = acts[id] || (acts[id] = { id, t0: Date.now(), lines: [], status: "run", title: id });
    const { line, lines, ...rest } = patch;
    Object.assign(a, rest);
    if (line) a.lines.push(line);
    if (lines) a.lines.push(...lines);
    if (rest.status && rest.status !== "run") a.ms = Date.now() - a.t0;
    if (onProgress) onProgress({ stage: "activity", activity: { id, title: a.title, status: a.status, lines: a.lines.slice(-40), ms: a.ms != null ? a.ms : Date.now() - a.t0, t0: a.t0 } });
  };
  const tracer = (id) => (line) => act(id, { line });
  const LV = (s) => `L${s.lv} ${s.cat}`;
  log.info("llm", "pipeline.start", "analyse + questions", { cid, provider: sel.provider, model: sel.model, lang: lang.code, fast, parallel: par, files: (req.files || []).map((f) => ({ name: f.name, chars: (f.text || "").length, image: !!f.image })), need: req.need, contextChars: ctx.length });

  // ── 0 + 1) research (no documents attached) and analysis run at the same time ──
  const hasDocs = (req.files || []).some((f) => (f.text && !f.error) || f.image);
  // a retest with new questions reuses the brief of the first run (no new research / analysis)
  const reuse = req.brief && typeof req.brief === "object" && (req.brief.title || req.brief.summary) ? req.brief : null;
  const prior = (req.avoid || []).map((x) => String(x)).filter(Boolean).slice(-200);
  const doResearch = !reuse && !hasDocs && gen.research !== false;
  const today = new Date().toISOString().slice(0, 10);
  const need0 = req.need || [];
  act("plan", { title: `Plan · ${need0.reduce((a, b) => a + b.count, 0)} questions · ${sel.model}`, status: "ok", lines: [
    `provider: ${sel.provider} · model: ${sel.model}`,
    `fast mode: ${fast ? "on (low reasoning effort)" : "off"} · ${par} request(s) at a time`,
    `context: ${ctx.length} chars · documents: ${(req.files || []).filter((f) => f.text && !f.error).length} · images: ${images.length}`,
    `research: ${doResearch ? "yes (no documents attached)" : hasDocs ? "not needed (documents attached)" : "off"}`,
    "questions needed: " + need0.map((b) => `L${b.lv} ${b.cat}×${b.count}`).join(", "),
  ] });
  const researchJob = !doResearch ? Promise.resolve(null) : (async () => {
    step("research", 0, 1, "researching stack, LTS versions and security");
    act("research", { title: "Research · current LTS stack, security, best practice", line: "no documents attached, so the model researches the idea first" });
    try {
      const r = await chatJson(settings, sel, [
        { role: "system", content: `You are a senior solution architect and security engineer. Today is ${today}. Use the most recent knowledge you have (and live web results if your platform gives you web access). Answer with ONE JSON object only. Write text values in ${lang.name}. Keep each text value under 30 words.` },
        { role: "user", content: `The user has no documents, only this idea:\n${req.project.details}\n\nResearch what a team building it today should use. Return:
{"stack": [{"layer": "frontend|backend|database|mobile|infra|ai|auth|testing|ci", "choice": "technology", "version": "current LTS / stable version as of ${today}", "why": "short reason"}],
 "security": ["current security practice or known vulnerability class to guard against for this stack (OWASP, supply chain, auth, data protection laws relevant to the users)"],
 "best_practices": ["engineering / AI-coding-agent best practice for this project"],
 "solution": "recommended solution approach in 3-5 sentences",
 "notes": "state your knowledge cut-off date and that versions should be re-checked before use"}
Pick only maintained LTS or stable releases with no known unpatched critical vulnerabilities. 6-10 stack items, 4-8 security items, 4-8 best practices.` },
      ], { temperature: 0.2, signal, maxTokens: 16000, reasoning, trace: tracer("research") }, cid, (m) => step("research", 0, 1, m));
      log.info("llm", "research.done", "research ready", { cid, ms: Date.now() - t0, stack: (r.stack || []).length, security: (r.security || []).length });
      step("research", 1, 1, "research ready");
      act("research", { status: "ok", lines: [
        ...(r.stack || []).slice(0, 10).map((x) => `stack: ${x.layer || ""} → ${x.choice || ""} ${x.version || ""}`.trim()),
        ...(r.security || []).slice(0, 4).map((x) => "security: " + String(x).slice(0, 120)),
        `${(r.best_practices || []).length} best practices`,
      ] });
      return r;
    } catch (e) {
      if (signal && signal.aborted) throw e;
      log.warn("llm", "research.failed", String(e.message || e), { cid, err: e });
      act("research", { status: "skip", line: "skipped: " + String(e.message || e).slice(0, 140) + " (the analysis still proposes a stack)" });
      step("research", 1, 1, "research skipped (the analysis still proposes a stack)");
      return null;
    }
  })();

  step("analyse", 0, 1, "analysing project context");
  const sysA = `You are a senior business analyst, solution architect and delivery lead for a software team that works with AI coding agents across the full SDLC. Read the user's project context carefully and answer with ONE JSON object only. Write every text value in ${lang.name} (${lang.code}). Keep every text value short (max 25 words).`;
  const userA = `${ctx}

TEAM POSITIONS (codes):
${roleSheet()}

Return JSON with exactly these keys:
{
 "title": "short project title",
 "summary": "3-5 sentence overview of the whole idea",
 "ideas": ["key idea", "..."],
 "solution": "the proposed solution in 3-6 sentences",
 "requirements": ["functional or non-functional requirement", "... (6-12 items)"],
 "designs": ["key UX/system design decision", "... (4-8 items)"],
 "tech_stack": ["technology", "... (use the documents; if none, propose a suitable current LTS stack)"],
 "risks": ["risk", "... (3-6)"],
 "roles": { ${CODES.map((c) => `"${c}": {"focus": "one sentence: what this position owns in THIS project", "tasks": ["3-5 concrete tasks in this project"], "deliverables": ["2-4 deliverables"], "prompts": ["1-2 example prompts this person could give an AI coding agent"]}`).join(", ")} }
}`;
  const analyseJob = (async () => {
    if (reuse) {
      act("analyse", { title: "Analysis · reusing the project brief (retest)", status: "ok", lines: ["title: " + String(reuse.title || "").slice(0, 100), `${prior.length} earlier questions will not be repeated`] });
      return reuse;
    }
    const msgA = [{ role: "system", content: sysA }, { role: "user", content: userA, images }];
    act("analyse", { title: "Analysis · project brief and duties per position", line: `reading project details${images.length ? ` and ${images.length} image(s)` : ""}` });
    for (let attempt = 0; attempt < 2; attempt++) {
      if (signal && signal.aborted) throw new Error("Cancelled");
      try {
        const b = await chatJson(settings, sel, msgA, { temperature: 0.3, signal, maxTokens: 20000, reasoning, trace: tracer("analyse") }, cid, (m) => step("analyse", 0, 1, m));
        act("analyse", { status: "ok", lines: [
          "title: " + String(b.title || "").slice(0, 100),
          `${(b.requirements || []).length} requirements · ${(b.designs || []).length} design decisions · ${(b.risks || []).length} risks · ${Object.keys(b.roles || {}).length} positions`,
          ...(b.requirements || []).slice(0, 5).map((x) => "requirement: " + String(x).slice(0, 110)),
        ] });
        return b;
      } catch (e) {
        if (signal && signal.aborted) throw e;
        log.warn("llm", "analyse.retry", String(e.message || e), { cid, attempt, err: e });
        act("analyse", { line: "another pass: " + String(e.message || e).slice(0, 120) });
        step("analyse", 0, 1, "analysis needs another pass");
        msgA[1].images = []; // the model may not support images
      }
    }
    act("analyse", { status: "skip", line: "no brief from the model; questions use the project details directly" });
    return null;
  })();

  let [research, brief] = await Promise.all([researchJob, analyseJob]);
  if (!brief || typeof brief !== "object" || (!brief.summary && !brief.title && !brief.solution)) brief = { title: req.project.name || "", summary: req.project.details };
  if (!brief.roles || typeof brief.roles !== "object") brief.roles = {};
  if (research) {
    brief.research = research;
    // the brief proposes a stack too; prefer the researched, versioned one when the user gave no documents
    const rs = (research.stack || []).map((x) => [x.choice, x.version].filter(Boolean).join(" ")).filter(Boolean);
    if (rs.length) brief.tech_stack = rs;
  }
  step("analyse", 1, 1, "project brief ready");
  log.info("llm", "analyse.done", "brief ready", { cid, ms: Date.now() - t0 });

  // ── 2) questions: the team's whole need is split into small mixed jobs that run in parallel ──
  const need = req.need || []; // [{lv, cat, count}]
  const total = need.reduce((a, b) => a + b.count, 0);
  const got = [];
  const have = {};
  const left = () => need.reduce((a, b) => a + Math.max(0, b.count - (have[b.lv + b.cat] || 0)), 0);
  const briefText = JSON.stringify({ title: brief.title, summary: brief.summary, solution: brief.solution, requirements: brief.requirements, designs: brief.designs, tech_stack: brief.tech_stack, risks: brief.risks });
  // smaller batches when the team is small, so every parallel request has work (shorter replies come back sooner)
  const batch = Math.max(2, Math.min(10, gen.batchSize || 5, Math.ceil(total / par)));
  const maybe = req.maybeWord || "Maybe";
  // topics give each parallel job its own angle, so jobs that cannot see each other still write different questions
  const topics = [...(brief.requirements || []), ...(brief.designs || []), ...(brief.risks || []), ...(brief.ideas || []),
    ...Object.values(brief.roles || {}).flatMap((r) => (r && r.tasks) || [])].map((x) => String(x).slice(0, 90)).filter(Boolean);
  const sysQ = `You write assessment questions that reveal which position in an AI-coding-agent Full-SDLC team suits each person. Questions must be grounded in the given project and in this research on human + AI-agent software teams:
${researchSheet()}
Answer with ONE JSON object only. Write all question and option text in ${lang.name} (${lang.code}). Keep the question under 40 words and every option under 22 words.`;
  const BIZ = "BUSINESS / USER perspective: everyday product, customer, priority, process and people situations. Avoid technical jargon.";
  const DEV = "TECH / DEV perspective: engineering, architecture, code, data, testing, security, DevOps and AI-agent situations in this project's stack (any tech stack).";

  // plan: one slot per needed question, interleaved so every job mixes levels and perspectives
  const plan = (counts) => {
    const slots = [];
    const rest = counts.map((b) => ({ ...b }));
    while (rest.some((b) => b.count > 0)) for (const b of rest) if (b.count > 0) { slots.push({ lv: b.lv, cat: b.cat }); b.count--; }
    const jobs = [];
    for (let i = 0; i < slots.length; i += batch) jobs.push(slots.slice(i, i + batch));
    return jobs;
  };
  let jobNo = 0;
  const writeJob = async (slots) => {
    const n = jobNo++;
    const focus = topics.length ? [topics[(n * 2) % topics.length], topics[(n * 2 + 1) % topics.length]] : [];
    const aid = "q" + n;
    act(aid, { title: `Questions · batch ${n + 1} · ${slots.length} (${slots.map(LV).join(", ")})`, lines: focus.length ? ["focus: " + focus.join(" / ")] : [] });
    const avoid = [...prior.slice(-25), ...got.slice(-40).map((q) => q.q)].map((q) => `- ${q.slice(0, 80)}`).join("\n");
    const list = slots.map((s, i) => `${i + 1}. level ${s.lv}/5 · ${s.cat === "BIZ" ? "BUSINESS/USER" : "TECH/DEV"}`).join("\n");
    const userQ = `PROJECT BRIEF:
${briefText}

POSITIONS (use these codes in weights):
${roleSheet()}

Write ${slots.length} NEW multiple-choice questions, one for each line, in this order (put the same "lv" and "pv" in your JSON):
${list}

Rules:
- Level 1 = easy, everyday; level 5 = hard, high-stakes trade-off.
- ${BIZ}
- ${DEV}
- Each question is a concrete situation from THIS project${focus.length ? ` (this batch focuses on: ${focus.join(" / ")})` : ""}, asking what the person would do or prefer.
- Exactly 5 options. Options 1-4 are different reasonable actions. Option 5 must start with "${maybe}" and describe a cautious or alternative stance.
- Each option has weights for 1-2 position codes with points 1-3 ("w": {"BA": 3, "PM": 1}). The 5 options of one question point to 5 DIFFERENT main positions; across the batch use all positions: ${CODES.join(", ")}.
- No option is obviously "correct"; each fits a different working style.
- MBTI is woven in: each option also has "mb" = the 1-2 MBTI preferences the choice reveals (E or I, S or N, T or F, J or P), plus "A" (assertive, confident) or "X" (turbulent, cautious, self-checking) when clear. Inside one question the options must split at least one dichotomy (e.g. E vs I), and across the batch cover all four dichotomies about equally, so each person's answers estimate a full type like INTJ-A. Never mention MBTI in the question or option text.
- Never repeat or paraphrase these existing questions:
${avoid || "(none yet)"}

JSON shape: {"questions": [{"lv": 1, "pv": "BIZ", "tag": "2-4 word topic", "q": "question text", "options": [{"t": "option text", "w": {"CODE": 3}, "mb": "E J"}, ... 5 items]}]}`;
    let parsed = null;
    for (let attempt = 0; attempt < 3 && !parsed; attempt++) {
      if (signal && signal.aborted) throw new Error("Cancelled");
      try {
        parsed = await chatJson(settings, sel, [{ role: "system", content: sysQ }, { role: "user", content: userQ }],
          { temperature, signal, maxTokens: 16000, reasoning, trace: tracer(aid) }, cid, (m) => step("questions", got.length, total, m));
      } catch (e) {
        if (signal && signal.aborted) throw e;
        log.warn("llm", "questions.retry", String(e.message || e), { cid, job: n, attempt, slots: slots.length, err: e });
        act(aid, { line: "batch failed, trying again: " + String(e.message || e).slice(0, 120) });
        if (e.status === 429 || /rate|429/i.test(String(e.message))) await sleep(3000 * (attempt + 1), signal);
      }
    }
    const arr = (parsed && parsed.questions) || [];
    const out = [];
    let kept = 0;
    arr.forEach((raw, i) => {
      if (!raw || typeof raw !== "object") return;
      // trust the slot order; fall back to the model's own lv/pv if it wrote more or fewer
      const s = slots[i] || { lv: Math.min(5, Math.max(1, +raw.lv || 3)), cat: /DEV|TECH/i.test(String(raw.pv || raw.cat)) ? "DEV" : "BIZ" };
      const key = s.lv + s.cat;
      const target = (need.find((b) => b.lv === s.lv && b.cat === s.cat) || { count: 0 }).count;
      const text = String(raw.q || raw.question || "").slice(0, 110);
      if ((have[key] || 0) >= target) { out.push(`- extra, not needed: ${text}`); return; }
      const q = validQuestion(raw, s);
      if (!q) { out.push(`- rejected (needs 5 options with position weights): ${text}`); return; }
      if (got.some((g) => similar(g.q, q.q)) || prior.some((p) => similar(p, q.q))) { out.push(`- rejected (too similar to another question): ${text}`); return; }
      got.push(q); have[key] = (have[key] || 0) + 1; kept++;
      out.push(`+ [${LV(s)} · ${q.tag}] ${q.q.slice(0, 110)}`);
    });
    act(aid, { status: kept === slots.length ? "ok" : kept > 0 ? "warn" : "fail", title: `Questions · batch ${n + 1} · ${kept}/${slots.length} kept (${slots.map(LV).join(", ")})`, lines: out.length ? out : ["the model wrote no usable questions; they will be topped up"] });
    step("questions", got.length, total, `batch ${n + 1} · ${arr.length} written`);
  };

  step("questions", 0, total, par > 1 ? `writing questions (${par} requests at a time)` : "writing questions");
  // first pass + up to 2 top-up passes for whatever was rejected (duplicates, invalid options, failed jobs)
  for (let pass = 0; pass < 3 && left() > 0; pass++) {
    if (signal && signal.aborted) throw new Error("Cancelled");
    const counts = need.map((b) => ({ lv: b.lv, cat: b.cat, count: Math.max(0, b.count - (have[b.lv + b.cat] || 0)) }));
    if (pass > 0) {
      step("questions", got.length, total, `topping up ${left()} questions`);
      act("topup" + pass, { title: `Top-up · ${left()} questions still missing`, status: "ok", line: "writing replacements for rejected or failed questions" });
    }
    await pool(plan(counts), par, writeJob);
  }
  act("done", { title: `Done · ${got.length}/${total} questions in ${Math.round((Date.now() - t0) / 1000)} s`, status: got.length >= total ? "ok" : "warn",
    lines: [`${jobNo} batches · ${par} at a time`, got.length < total ? `${total - got.length} will come from the built-in question bank` : "every question was written for this project"] });
  log.info("llm", "pipeline.done", got.length + "/" + total + " questions", { cid, ms: Date.now() - t0, jobs: jobNo, parallel: par, questions: got.length, total, shortfall: Math.max(0, total - got.length), briefKeys: Object.keys(brief || {}) });
  return { brief, questions: got, shortfall: Math.max(0, total - got.length) };
}

module.exports = { run, buildContext, chatJson };
