# Design

Visual system for LocalShare. The aesthetic is **"aurora glass"**: a deep near-black navy
canvas with slowly drifting azure/cyan/violet radial glows, frosted translucent surfaces, and
a tight azure→cyan brand gradient reserved for primary moments. This is the committed brand
identity — preserve it. Source of truth in code: `lib/core/theme/app_colors.dart`,
`app_theme.dart`, `lib/core/theme/ls_canvas.dart`, and `lib/core/widgets/`.

## Theme

Dark, always. The physical scene: someone glancing at a phone or laptop to move a file,
often indoors, wanting a calm, premium, "it just works" feel. Light mode is intentionally
aliased to dark (`AppTheme.lightTheme => darkTheme`) — the brand is the dark canvas.

## Color (OKLCH-spirit, stored as hex in `AppColors`)

Canvas ramp (darkest → raised):
- `pageVoid` #05070F · `canvas` #080B16 (scaffold) · `canvasRaised` #0B0F1D (dialogs/surfaces)
  · `surfaceSolid` #11172A (opaque cards)

Brand / signal:
- Azure `#2E8BFF` (primary) · azureBright `#3D86FF` · azureDeep `#1857B4`
- Cyan `#22D3EE` (secondary / send) · cyanBright `#34DFE0`
- Violet `#7C5CFF` (receive) · violetLight `#957CFF`
- Primary gradient: azureBright → cyan. **Reserve for primary CTAs, progress fills, the
  brand mark, and the active scan** — not body text (no gradient-clipped text).

Glass layers (white at low alpha): `glassBg` .055 · `glassBgStrong` .085 · `glassBgHover` .10
· `glassStroke` .12 · `glassStrokeStrong` .20 · `divider` .07. Tints: `glassTintAzure`,
`glassTintCyan`.

Text ramp (verify ≥4.5:1 on glass over canvas):
- `textStrong` #F4F7FF (headings) · `textBody` #C4CDE0 (body) · `textMuted` #8E9BBA (labels/meta)
  · `textFaint` #5D6885 (decorative only, never body) · `textOnAccent` #04122B (on gradient)

Semantic (color + always an icon/label, never color alone): success #16CF8A, warning #FFB627,
error #FA5063, info = azure. Each has a `*Soft` translucent fill for badges.

Direction semantics: **send = cyan, ↑** · **receive = violet, ↓**. Consistent everywhere.

## Typography

System sans (Roboto/Segoe via Material). One family, weights carry hierarchy. Fixed rem-like
scale, not fluid. Monospace (Consolas/Courier fallback) only for technical data: IP:port,
sizes, speeds, percentages, version string. Scale: display 34/900, headline 24/700,
title 18–20/700, subtitle 15/600, body 14, meta 12, micro 11. Eyebrow labels (11px, w800,
+1.2 tracking, `textMuted`) are used sparingly as **section headers in scrolling lists**, not
stacked above every block.

## Components

- **GlassCard** (`glass_card.dart`) — the surface primitive. Tiers base/strong/solid; optional
  colored glow (azure/cyan/violet/ok); `interactive` adds hover-lift + press-scale. Don't nest.
- **LsScaffold** (`ls_scaffold.dart`) — app shell. Mobile: floating glass bottom nav (5 items).
  Wide (>700px): left glass sidebar rail. Aurora `BackgroundCanvas` behind everything.
- **StatusBadge** — pill: colored dot (optionally pulsing) + UPPERCASE mono label. Maps
  transfer statuses to tone + word.
- **ProgressBar** — rounded track + gradient fill (send/receive/brand) with moving shimmer
  while active; optional left/percent/right meta row in mono.
- **RadarPulse** — scanning visual: concentric guide rings, sonar pulses, rotating sweep,
  breathing brand core. Decorative affordance for "looking for devices".
- **StatusBadge / buttons** — primary = gradient or azure fill (`textOnAccent`); secondary =
  outlined glass; destructive = error-tinted outline. Radius 14 (controls) / 20 (cards).

## Motion

150–250ms on UI transitions, ease-out (no bounce). Motion conveys state only: hover-lift,
press-scale, progress shimmer, status pulse, scan sweep, ambient aurora drift (15s loop).
Every ambient/looping animation must have a reduced-motion fallback (freeze to a calm static
frame). No orchestrated page-load choreography — screens load into the task.

## Layout

Mobile-first single column, 18px horizontal gutters, generous vertical rhythm; content gets
~96px bottom room for the floating nav. Wide screens add the sidebar rail and constrain
content. Cards are used deliberately (a real grouped affordance), never as the reflexive
answer; lead screens with the primary action, supporting links below.
