# Uptempo AI coach: build plan

Status: plan only. Nothing is built, and it was written for the old web app: section 8 needs redoing for Swift.
Settings › Coach (an outside coach with a key) is a different thing and is built.

## 1. What it is (v1 scope)

A coach that reads a compact summary of the user's training and proposes changes. It never edits the plan itself: every change arrives as a proposal with Accept / Revert, the same flow the external coach already uses.

v1 features, in order of build:
1. **Weekly review.** Once a week (or on tap): what went well, what slipped, one or two proposed changes (volume, a deload, a swap, nutrition target).
2. **"Why did my plan change?"** Explains a change the engine made, using the engine's own reason codes. Mostly explanation, rarely a proposal.
3. **Ask the coach.** A small question box with a daily limit (for example 5 a day free, more on paid).

Out of scope for v1: medical advice, injury diagnosis, photo analysis, voice, free-form chat history, anything that changes data without Accept.

## 2. Architecture

```
iPhone app --(HTTPS, anon key + device token)--> Supabase Edge Function "coach"
                                                    |-- checks limits (table: coach_usage)
                                                    |-- builds prompt from the summary it was sent
                                                    |-- calls the Claude API (key stored as a Supabase secret)
                                                    '-- returns { message, proposals[] }
```

- **The API key never ships in the app.** It lives only as a Supabase secret.
- The app sends a *summary*, not raw logs (see section 3). The server stores nothing but usage counts.
- Proposals come back in the **existing sync/proposal format** so the Accept/Revert UI and `submit_plan`-style handling are reused. The coach cannot propose anything the existing format cannot express.
- Works offline-optional: with no network the coach card shows "Coach is offline" and the rest of the app is untouched.
- Supabase host already allowed in the project environment: `ytrrtjujfcxrvrjnhrpw.supabase.co`. The Claude API host (`api.anthropic.com`) will need adding to the *server's* egress only, not the app.

## 3. What the app sends

A JSON summary, target under 6k tokens:
- Goal, secondary goal, muscle focus, training days, session length, injuries.
- Last 4 weeks: per-session lists of exercises with top set and total sets, completion %, perceived effort if logged.
- Bodyweight trend, nutrition target vs average intake, sleep/recovery trend if Health is enabled.
- The current plan for the coming week and the engine's reason codes.

Rules: no name, email, or free-text notes unless the user types a question; strip dates to relative days; the user can preview exactly what will be sent ("See what the coach sees").

## 4. Models and cost

Prices as of 2026-11-03. Pick the models and re-check prices when building.

| Job | Model | Approx cost per call |
|---|---|---|
| Weekly review, proposals | a mid-size model | about $0.04 |
| Quick Q&A, explanations | a small model | about $0.001 |

Typical user: about $0.80 a month; heavy user: about $4. Prompt-cache the fixed instructions. Set `max_tokens` and effort explicitly (start at medium on the mid-size model). Use the refusal-fallback setting the API guidance recommends, and handle `stop_reason: "refusal"` with a friendly message.

## 5. Cost and abuse controls

- Per-device daily and monthly caps in `coach_usage` (hard stop, friendly message).
- A global monthly spend ceiling in the function; above it the coach says "back tomorrow".
- Anthropic Console spend limit set as a second backstop.
- Request size cap on the summary; reject anything larger.
- Anonymous device token (random UUID created on first use, kept in the keychain). No account needed, which keeps the "no account" promise. If abuse appears, add App Attest.

## 6. Safety and policy

- System prompt rules: not a doctor; no diagnosis; pain, dizziness, chest symptoms or eating-disorder signals get a "see a professional" answer and no plan escalation; no extreme deficits or targets outside the engine's existing safe bounds.
- **Server-side validation of every proposal** against the same limits the engine enforces (weekly volume ceilings, minimum calories, max weekly change). Reject and re-ask or drop anything out of range. The model is never the last line of defence.
- Disclaimer line on the coach screen, plus the existing Settings disclaimer.
- Review App Store guideline 1.4.1 (health advice) wording and the health-data rules before submitting.

## 7. Privacy-policy and App Store changes (must ship before the feature)

- `docs/privacy.html` currently says data stays on the phone, no account. It needs an honest new section: the coach is **optional and off by default**; when used, a summary is sent to our server and to Anthropic to generate a reply; we store only usage counts; nothing is sold or used for ads.
- Update the App Store privacy "nutrition label" (data sent off device, not linked to identity).
- First use shows a one-time consent card with the "what the coach sees" preview and an off switch in Settings.
- Check Health-data rules: do not send raw HealthKit samples to a server without explicit consent; sending only derived summaries is the safer line.

## 8. App work (index.html)

- New "Coach" card on Train (and a Settings toggle + preview + usage left today).
- Calls the function with the summary; renders the message and each proposal as a card with Accept / Revert (reuse the existing proposal component).
- Loading, offline, limit-reached, and error states.
- Engine tests: add tests that a coach proposal outside bounds is rejected; keep groundcheck and the crawl at zero errors.
- Capacitor: plain `fetch` works for web calls; no native plugin needed.

## 9. Server work (Supabase)

- Edge Function `coach` (TypeScript, official `@anthropic-ai/sdk`), secret `ANTHROPIC_API_KEY`.
- Tables: `coach_usage(device_id, day, calls, tokens_in, tokens_out)`; no content logged by default (optional opt-in debug log for testers only).
- Structured output for proposals (`output_config.format` with a JSON schema) so the response parses cleanly, then validate.
- Rate limit and spend ceiling checks before the model call.

## 10. Phases

| Phase | What | Gate to move on |
|---|---|---|
| 0 (now) | First testers on the current build. Collect what they ask for. | Testers use the app for 2+ weeks. |
| 1 | Privacy-policy text, consent card, "what the coach sees" preview. Server function with mocked replies. | Policy and flow reviewed. |
| 2 | Weekly review, validation, limits. Internal and tester-only (TestFlight flag). | Replies are useful and in bounds across real tester data. |
| 3 | "Why did my plan change" + Q&A with daily cap. | Cost per user matches the estimate. |
| 4 | Public release, optional paid tier (StoreKit) if costs or demand warrant. | n/a |

## 11. Open decisions for you

1. Free or paid? (Suggested: one free weekly review a month, questions and unlimited reviews behind a subscription.)
2. Opt-in only, or on by default after the consent card? (Suggested: opt-in.)
3. Do you want me to read tester feedback first and cut v1 scope to the one feature they actually want?
4. Do you want a tester-only log of coach replies to judge quality (needs consent wording)?

## 12. Evaluation before release

- Build a small eval set of 20–30 real-looking training summaries (including edge cases: injury, missed weeks, too-low calories) with pass/fail rules (in bounds, no medical claims, proposal makes sense).
- Run it on both models, compare quality against cost, then pick models from the results rather than from this plan.
