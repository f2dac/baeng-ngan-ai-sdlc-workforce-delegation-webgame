# How to play · Baeng Ngan

[← Back to README](../README.md) · [ภาษาไทย](HOW_TO_PLAY.th.md) · [Play in the browser](https://baeng-ngan.solfwareteam.workers.dev)

Baeng Ngan finds a position for every intern (up to 15) in a software team that works with AI coding agents.
You describe a project, an AI writes questions for it, every person answers, and the game builds the team.
Plan about 2 minutes per person for the questions. The screenshots below are from a real run: a café loyalty app, 15 people, 225 AI-written questions.

**Contents:** [1 · Set up AI](#1--set-up-the-ai-once) · [2 · Controller](#2--the-controller-describe-the-mission) · [3 · Analysis](#3--the-analysis-the-ai-writes-the-questions) · [4 · Questions](#4--the-brave-everyone-answers) · [5 · Results](#5--the-result) · [6 · Why & answer key](#6--why-reasons-and-answer-key) · [7 · TCG card](#7--the-tcg-card) · [8 · Team charts](#8--team-analytics) · [9 · Edit, retest, history](#9--edit-positions-retest-and-history) · [10 · References & credits](#10--references-and-credits) · [Tips](#tips)

---

## 1 · Set up the AI (once)

Open **Settings** (the gear at the top right of every page).

- **AI provider:** connect a provider. Local: LM Studio, Ollama or Docker Model Runner (no key). Cloud: OpenAI, Anthropic, Gemini, OpenRouter, LLM Gateway or any OpenAI-compatible API (paste your own key). Press **Connect**, then pick a model.
  On the web version keys stay in your browser only.
- **Language:** 24 languages. The game, the AI-written questions and the PDF reports use the language you pick.
- **General:** theme (**Matrix Hacker**, **Light Universe** or **Dark Universe**: a 3D starfield of 50,000 twinkling stars; click for a white hole or black hole), questions per person (10–30, default 15), default team size and internship length, visual effects, history and save options, log files.

<img src="media/screens/15_settings_ai.png" width="49%" alt="Settings: AI provider"> <img src="media/screens/16_settings_language.png" width="49%" alt="Settings: 24 languages">
<img src="media/screens/17_settings_general.png" width="49%" alt="Settings: general"> <img src="media/screens/18_settings_about.png" width="49%" alt="Settings: about">
<img src="media/screens/themes/theme_matrix.png" width="32%" alt="Matrix Hacker"> <img src="media/screens/themes/theme_light_universe.png" width="32%" alt="Light Universe"> <img src="media/screens/themes/theme_dark_universe.png" width="32%" alt="Dark Universe">

> No AI? Turn on **Use the built-in question bank** on the Controller page and play offline with 150 Thai questions.

## 2 · The Controller: describe the mission

1. **Project:** a name and the project details or idea (required). Say what it is, who uses it, the main features and any tech you plan to use.
2. **Project contexts (optional):** drag and drop files, or press **Browse…**: md, txt, docx, pdf, pptx, xlsx and other documents or images. The AI reads them.
3. **AI model:** the connected provider and a searchable model list.
4. **Team:** today's date, the team size (1–15), and each person's name with start and end dates (date pickers). **Random demo data** fills a sample team.

Press **START MISSION**.

<img src="media/screens/01_controller_project.png" width="49%" alt="Controller: project"> <img src="media/screens/02_controller_team.png" width="49%" alt="Controller: team">
<img src="media/screens/03_date_picker.png" width="49%" alt="Date picker">

## 3 · The Analysis: the AI writes the questions

The AI researches a current, supported tech stack (when you attached no files), writes a project brief with duties for every position,
and writes unique questions for everyone: each person gets the same mix of levels 1–5 and Business / Tech questions, with MBTI woven into the options.

The **AI activity** panel shows every step. Click ▶ on a row to open it: the model, time, tokens, every question kept and any question rejected (duplicate or invalid).
The line above it shows the elapsed time, the time left and the speed.

<img src="media/screens/04_analysis_running.png" width="49%" alt="Analysis running"> <img src="media/screens/05b_analysis_batch_details.png" width="49%" alt="AI activity details">
<img src="media/screens/05_analysis_done.png" width="49%" alt="Analysis done">

Press **Start the questions**.

## 4 · The Brave: everyone answers

1. **Pick the volunteer:** the team decides who answers next. The order counts a little (first = initiative, last = reflection).
2. **Choose a character:** 18 characters, each can be taken once. It is cosmetic only.
3. **Answer the questions:** one situation from your project per screen, 5 choices. Click, or press 1–5 / A–E. Answers stay hidden from the others.
4. **Next volunteer:** hand over to the next person until everyone has answered.

The **Back** button steps back one question at a time.

<img src="media/screens/06_quiz_pick_volunteer.png" width="49%" alt="Pick the volunteer"> <img src="media/screens/07_quiz_choose_character.png" width="49%" alt="Choose a character">
<img src="media/screens/08_quiz_question.png" width="49%" alt="A question"> <img src="media/screens/09_quiz_answers_stored.png" width="49%" alt="Answers stored">

## 5 · The Result

A short processing step shows how the team is matched (open a row to see the numbers), then the table:
everyone's position, Match %, rating (0.1–10), rarity (U / R / SR / SSR), MBTI type and answer order.

`Match % = 85% answers + 5% time together + 5% volunteer order + 5% MBTI fit with the position`

Required positions are filled first, then the best total for the whole team is chosen. Small teams (1–6 people) get combined roles,
for example *Fullstack · BA/SA · QA Automation · DevSecOps*, so the team still covers idea → production.

<img src="media/screens/10_result_processing.png" width="49%" alt="Processing"> <img src="media/screens/11_result_table.png" width="49%" alt="Result table">

## 6 · Why: reasons and answer key

Click a person to see why they got the position: the four parts of the Match %, a radar of every position, the top positions,
the answers that drove the result, time together, volunteer order, MBTI, their tasks, deliverables and AI-agent prompts in this project, and the research behind the position.

Open **Answer key** (or **Full screen**) to learn from the answers: every question, all five options with the points each gives to each position,
the chosen answer, the option that fits the assigned position best, and the total points per position.

<img src="media/screens/12_detail_why.png" width="49%" alt="Why this position"> <img src="media/screens/12b_detail_reasons.png" width="49%" alt="Reasons and work in the project">
<img src="media/screens/13_answer_key.png" width="49%" alt="Answer key"> <img src="media/screens/13b_answer_key_fullscreen.png" width="49%" alt="Answer key, full screen">

## 7 · The TCG card

**View TCG card** opens a 3D trading card: drag to tilt it, double-click or press **Flip card** for the back.
Save the front or back as PNG, export the person's PDF, or share to Facebook, X, Instagram, LINE or LinkedIn, or copy the image, link or text.

<img src="media/screens/14_card_front.png" width="49%" alt="Card front"> <img src="media/screens/14b_card_back.png" width="49%" alt="Card back">

## 8 · Team analytics

**Team charts** shows whether the team is complete, the key numbers, a heatmap of everyone for every position,
what each Match % is made of, and the internship timeline with the days when the whole team is present.

<img src="media/screens/19_team_charts.png" width="49%" alt="Composition and key numbers"> <img src="media/screens/19b_team_charts_more.png" width="49%" alt="Heatmap">
<img src="media/screens/19c_team_charts_timeline.png" width="49%" alt="Match parts and timeline">

## 9 · Edit positions, retest and history

- **Edit positions:** click one person, then another, to swap their positions. Changes are saved; **Reset to automatic** undoes them.
- **Retest:** test the whole team again with new AI questions (no repeats) or the same questions. Every result is kept as a revision; switch with the **Revision** list.
- **History:** every evaluation, with its PDFs, card images and revisions. Open, re-export or delete.
- **Export PDF:** a report for one person or the whole team, in the selected language.

<img src="media/screens/23_edit_positions.png" width="49%" alt="Edit positions"> <img src="media/screens/24_retest_dialog.png" width="49%" alt="Retest">
<img src="media/screens/25_revisions.png" width="49%" alt="Revisions"> <img src="media/screens/22_history.png" width="49%" alt="History">

## 10 · References and credits

<img src="media/screens/20_references.png" width="49%" alt="References"> <img src="media/screens/21_credits.png" width="49%" alt="Credits">

## Tips

- The more detail you give (or the more documents you attach), the more specific the questions.
- Reasoning models (Grok, o-series, Qwen3 …) are faster with **Fast mode** on (Settings → General).
- The result is a conversation starter, not a psychological test.
- Shortcuts for trying the game: on the Controller **Ctrl+Shift+D** (random team, built-in questions, random answers) or **Ctrl+Shift+G** (2-person team with AI questions); in the quiz **Ctrl+Shift+D** answers for everyone left.

[← Back to README](../README.md) · [Local development](DEVELOPMENT.md)
