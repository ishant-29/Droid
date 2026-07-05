# LocalShare — Light Theme: Analysis & Implementation Prompt

> Goal: add a real, switchable **Light theme** alongside the existing dark one. This doc analyzes the current theming, gives a complete, accessibility-checked light palette, explains the one architectural change that makes theme-switching actually work, and ends with a **ready-to-paste prompt** (§9) you can hand to a coding agent.

---

## 1. Current theme scenario (analysis)

LocalShare ships **one theme**: a deep-navy glassmorphism look — near-black canvas, azure/cyan/violet brand accents, translucent "glass" panels, and a slow-drifting aurora background.

How it's wired today:

- **`lib/core/theme/app_colors.dart`** — `AppColors` is **28 `static const Color` tokens** (canvas/surface, brand, glass, text, semantic). All values are dark.
- **`lib/core/theme/app_theme.dart`** — `AppTheme.darkTheme` builds a Material 3 `ThemeData` from those tokens. Critically, `AppTheme.lightTheme => darkTheme` — the light theme is a **fake alias** ("Force dark theme as the default design language").
- **`lib/app.dart`** (≈ lines 181–183) — `MaterialApp.router(theme: AppTheme.lightTheme, darkTheme: AppTheme.darkTheme, themeMode: ThemeMode.system)`. It *looks* theme-aware, but it's a no-op: light == dark.
- **`lib/core/theme/ls_canvas.dart`** — `BackgroundCanvas` hardcodes `AppColors.canvas` plus fixed aurora gradient hex values.
- **`AppSettings`** has **no `themeMode` field** — there's nothing to persist a user's choice.

### The real blocker

Widgets don't read colors from Flutter's theme system — they reference the **static constants directly**: `AppColors.textStrong`, `AppColors.azure`, etc. There are **~360 such references across 19 files**. Because `static const` is fixed at compile time, **you cannot switch themes at runtime just by swapping `ThemeData`** — the constants never change.

**So "add a light theme" is really four jobs:**

| # | Job | Difficulty |
| --- | --- | --- |
| A | Design a light palette (values for all 28 tokens) | Easy — done in §2 |
| B | Make the tokens **runtime-resolved** so themes can swap (ThemeExtension) | The real work — §6 |
| C | Add a `themeMode` setting + a Settings toggle (System / Light / Dark) | Small — §7 |
| D | Make `BackgroundCanvas` palette-driven (light aurora) | Small — §8 |

Job B is the crux. The palette (A) is worthless until the app can actually resolve tokens per-theme.

---

## 2. The light palette (complete token map)

Design direction: **frosted-white glassmorphism** — airy cool-white canvas, the *same* azure/cyan/violet brand identity (deepened just enough for contrast on light), translucent **white** glass panels defined by hairline **ink** borders and soft shadows (light UIs read depth from shadow, not glow), and a **pastel** version of the aurora.

All values are Flutter `Color(0xAARRGGBB)` (AA = alpha). Percentages note the alpha for translucent tokens.

### Canvas & surfaces

| Token | Dark (current) | **Light (new)** | Usage |
| --- | --- | --- | --- |
| `pageVoid` | `0xFF05070F` | `0xFFE6ECF6` | Backmost layer / behind gradients |
| `canvas` | `0xFF080B16` | `0xFFF2F5FB` | Primary scaffold background |
| `canvasRaised` | `0xFF0B0F1D` | `0xFFFCFDFF` | Raised cards/sheets (brighter than canvas) |
| `surfaceSolid` | `0xFF11172A` | `0xFFFFFFFF` | Solid opaque surfaces (dialogs, menus) |

### Brand / signal

| Token | Dark | **Light** | Usage |
| --- | --- | --- | --- |
| `azure` | `0xFF2E8BFF` | `0xFF1667DD` | **Primary** — button fills, focus ring, links (white text passes AA) |
| `azureBright` | `0xFF3D86FF` | `0xFF2E82F5` | Hover / emphasis |
| `azureDeep` | `0xFF1857B4` | `0xFF0E4AA8` | Pressed / darkest |
| `cyan` | `0xFF22D3EE` | `0xFF0C8FA3` | Secondary accent (icons, large text — decorative) |
| `cyanBright` | `0xFF34DFE0` | `0xFF12B5C9` | Bright accent / glow |
| `violet` | `0xFF7C5CFF` | `0xFF6B47EE` | Tertiary accent |
| `violetLight` | `0xFF957CFF` | `0xFF8A6DF7` | Tertiary hover |

### Glass / translucent

Light glass = translucent **white** fills + hairline **ink** (`#101B2D`) borders. (Dark glass was the inverse: white films on near-black.)

| Token | Dark | **Light** | Meaning |
| --- | --- | --- | --- |
| `glassBg` | `0x0EFFFFFF` | `0x8CFFFFFF` | White 55% — default panel fill |
| `glassBgStrong` | `0x16FFFFFF` | `0xB8FFFFFF` | White 72% — emphasized panel |
| `glassBgHover` | `0x1AFFFFFF` | `0xD6FFFFFF` | White 84% — hover |
| `glassStroke` | `0x1EFFFFFF` | `0x14101B2D` | Ink 8% — hairline border |
| `glassStrokeStrong` | `0x33FFFFFF` | `0x24101B2D` | Ink 14% — strong border |
| `divider` | `0x12FFFFFF` | `0x12101B2D` | Ink 7% — dividers |
| `glassTintAzure` | `0x242E8BFF` | `0x1F2E8BFF` | Azure 12% — tinted surfaces |
| `glassTintCyan` | `0x1E22D3EE` | `0x2422D3EE` | Cyan 14% — tinted surfaces |

### Text

| Token | Dark | **Light** | Usage |
| --- | --- | --- | --- |
| `textStrong` | `0xFFF4F7FF` | `0xFF0C1830` | Headings / high-emphasis |
| `textBody` | `0xFFC4CDE0` | `0xFF33405C` | Body |
| `textMuted` | `0xFF8E9BBA` | `0xFF5C6B8A` | Secondary / labels |
| `textFaint` | `0xFF5D6885` | `0xFF737F99` | Hints / placeholders |
| `textOnAccent` | `0xFF04122B` | `0xFFFFFFFF` | Text on azure/accent fills (now **white**) |

### Semantic status

| Token | Dark | **Light** | Note |
| --- | --- | --- | --- |
| `success` | `0xFF16CF8A` | `0xFF0C8F5A` | Deepened so white-on-fill reads |
| `successSoft` | `0x2916CF8A` | `0x240C8F5A` | Tint background |
| `warning` | `0xFFFFB627` | `0xFFA15F00` | Deepened for text contrast on white |
| `warningSoft` | `0x29FFB627` | `0x2EF5A300` | Tint stays warm/bright |
| `error` | `0xFFFA5063` | `0xFFD62839` | Deepened; white-on-fill passes AA |
| `errorSoft` | `0x29FA5063` | `0x1FD62839` | Tint background |
| `infoSoft` | `0x292E8BFF` | `0x1F2E8BFF` | Info tint |

### Aurora (for `BackgroundCanvas`) — new palette tokens

| Token | **Light** | rgba |
| --- | --- | --- |
| `auroraBase` | `0xFFF2F5FB` | = `canvas` |
| `auroraAzure` | `0x242E8BFF` | rgba(46,139,255, 0.14) |
| `auroraCyan` | `0x1F22D3EE` | rgba(34,211,238, 0.12) |
| `auroraViolet` | `0x1F7C5CFF` | rgba(124,92,255, 0.12) |

*(Dark aurora, for reference: base `#080B16`, azure `0x472E8BFF`, cyan `0x3322D3EE`, violet `0x387C5CFF`. Move these into the palette too so both themes drive the canvas.)*

---

## 3. New tokens to add (both themes)

Light UIs need **shadow**; dark UIs lean on borders/glow. Add:

| Token | Light | Dark |
| --- | --- | --- |
| `cardShadow` | `0x1A101B2D` (ink 10%) | `0x00000000` (transparent) |
| `elevationOverlay` | `0x00000000` | (optional) |

Wire `cardShadow` into `CardTheme`/container `BoxShadow` so light cards float. In dark, it's transparent → no visual change.

---

## 4. Accessibility (verified WCAG contrast)

Measured against the light backgrounds (canvas `#F2F5FB` / white). AA = 4.5:1 text, 3:1 UI/large.

| Pair | Ratio | Verdict |
| --- | --- | --- |
| `textStrong` on canvas | 16.2:1 | AAA |
| `textBody` on canvas | 9.5:1 | AAA |
| `textMuted` on canvas | 4.9:1 | AA |
| `textFaint` on white (placeholders) | 4.0:1 | Passes UI/large |
| White text on `azure` fill | 5.2:1 | AA |
| `azure` as link on white | 5.2:1 | AA |
| White text on `error` fill | 5.0:1 | AA |
| `warning` text on white | 5.1:1 | AA |
| White text on `success` fill | 4.1:1 | Passes UI/large (use for badges/large) |
| `cyan` on white | 3.8:1 | UI/large only — treat as decorative |

**Guidance:** `cyan` is an accent/glow, not a small-text color. `success`/`textFaint` are safe for badges, icons, and large/placeholder text; avoid small body text on them.

---

## 5. Design rationale (why these choices)

The brand doesn't change — azure stays the hero, cyan/violet stay the supporting accents — so both themes feel like the *same app*. What flips is the substrate: dark's "light film on black glass" becomes light's "frosted white on a pale sky." Borders switch from translucent-white to hairline-ink, and depth comes from soft shadows instead of glow. Accents are nudged deeper only as much as contrast on white demands, so switching themes never feels like two different products.

---

## 6. Architecture: make the tokens runtime-resolved (the core change)

Use a Flutter **`ThemeExtension`** to hold the palette. This is the idiomatic way to carry custom tokens per-theme; `Theme.of(context)` then returns the *active* palette, so the same widget code renders light or dark with no branching.

### 6.1 Define the palette extension

`lib/core/theme/app_palette.dart` (new):

```dart
import 'package:flutter/material.dart';

@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  // canvas & surface
  final Color pageVoid, canvas, canvasRaised, surfaceSolid;
  // brand
  final Color azure, azureBright, azureDeep, cyan, cyanBright, violet, violetLight;
  // glass
  final Color glassBg, glassBgStrong, glassBgHover, glassStroke,
      glassStrokeStrong, divider, glassTintAzure, glassTintCyan;
  // text
  final Color textStrong, textBody, textMuted, textFaint, textOnAccent;
  // semantic
  final Color success, successSoft, warning, warningSoft, error, errorSoft, infoSoft;
  // aurora + depth
  final Color auroraBase, auroraAzure, auroraCyan, auroraViolet, cardShadow;

  const AppPalette({
    required this.pageVoid, required this.canvas, required this.canvasRaised,
    required this.surfaceSolid, /* …all fields… */ required this.cardShadow,
  });

  /// Current dark values (copy from today's AppColors).
  static const dark = AppPalette(
    pageVoid: Color(0xFF05070F), canvas: Color(0xFF080B16), /* … */
    cardShadow: Color(0x00000000),
  );

  /// New light values (from §2–§3).
  static const light = AppPalette(
    pageVoid: Color(0xFFE6ECF6), canvas: Color(0xFFF2F5FB),
    canvasRaised: Color(0xFFFCFDFF), surfaceSolid: Color(0xFFFFFFFF),
    azure: Color(0xFF1667DD), /* …all light tokens… */
    cardShadow: Color(0x1A101B2D),
  );

  @override
  AppPalette copyWith({Color? pageVoid, /* … */}) => AppPalette(
        pageVoid: pageVoid ?? this.pageVoid, /* … */
      );

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      pageVoid: Color.lerp(pageVoid, other.pageVoid, t)!, /* …every field… */
    );
  }
}

/// Sugar so widgets read `context.palette.azure`.
extension PaletteX on BuildContext {
  AppPalette get palette => Theme.of(this).extension<AppPalette>()!;
}
```

### 6.2 Build both `ThemeData`s from the palette

Rewrite `app_theme.dart` so the existing configuration is parameterized by a palette and `lerp` gives you a **real** light theme:

```dart
static ThemeData _build(AppPalette p, Brightness b) => ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: ColorScheme(
        brightness: b,
        primary: p.azure, onPrimary: p.textOnAccent,
        secondary: p.cyan, onSecondary: p.textOnAccent,
        surface: p.canvasRaised, onSurface: p.textStrong,
        error: p.error, onError: Colors.white,
      ),
      scaffoldBackgroundColor: p.canvas,
      extensions: [p],
      // …move the rest of today's dark ThemeData here, swapping every
      //   AppColors.x for p.x (appBarTheme, cardTheme, buttons, inputs, text)…
    );

static ThemeData get darkTheme  => _build(AppPalette.dark,  Brightness.dark);
static ThemeData get lightTheme => _build(AppPalette.light, Brightness.light); // no longer a fake alias
```

### 6.3 Migrate the ~360 `AppColors.*` references (the bulk of the work)

Replace `AppColors.x` → `context.palette.x` throughout `lib/`. Pattern per widget file:

```dart
@override
Widget build(BuildContext context) {
  final p = context.palette;           // add once at top of build()
  return Text('Hi', style: TextStyle(color: p.textStrong)); // was AppColors.textStrong
}
```

**The `const` gotcha (important):** many current usages sit inside `const` expressions — `const TextStyle(color: AppColors.textStrong)`, `const Icon(..., color: AppColors.textStrong)`, `const BorderSide(color: AppColors.glassStroke)`. Since `context.palette.x` isn't a compile-time constant, **you must remove `const`** from those expressions. Let the analyzer guide you: after swapping, `flutter analyze` will flag every offending `const` — delete it until clean.

Migration tips:
- Do it **file by file** (19 files). Run `flutter analyze` after each; commit per file.
- For helpers/functions without a `BuildContext`, **pass the color (or the `AppPalette`) in as a parameter**.
- Optional safety net: temporarily keep `AppColors` as a thin alias to `AppPalette.dark` fields so anything you miss still compiles (with dark values), then delete `AppColors` once `grep -r "AppColors" lib/` returns nothing.
- `ls_canvas.dart` reads `context.palette` in `build()` for the base + aurora tokens (see §8).

### 6.4 Why not a faster hack?

You *could* turn `AppColors` members into non-`const` getters that read a global brightness flag — but that breaks every existing `const` usage anyway (so no time saved), doesn't propagate rebuilds cleanly, and fights Flutter's theming. **Use the `ThemeExtension`.** It's the same migration effort with a correct, animated (`lerp`) result.

---

## 7. Add the `themeMode` setting + a Settings toggle

1. **`AppSettings`** (`lib/features/settings/domain/entities/app_settings.dart`): add `final ThemeMode themeMode;` (default `ThemeMode.system`). Update the constructor, `copyWith`, `==`, `hashCode`, and `initial`.
2. **Persistence** (`settings_repository.dart`): `ThemeMode` isn't JSON — store as a string `'system' | 'light' | 'dark'` in `toJson`/`fromJson`.
3. **`SettingsNotifier`** (`settings_provider.dart`): add `Future<void> setThemeMode(ThemeMode m)` that updates state + persists.
4. **`app.dart`**: replace `themeMode: ThemeMode.system` with `themeMode: ref.watch(settingsProvider).themeMode` (the root is already a Riverpod consumer). Keep `theme:`/`darkTheme:` — Flutter now picks correctly and animates via `lerp`.
5. **Settings screen** (`settings_screen.dart`): add an "Appearance" row with a `SegmentedButton<ThemeMode>`:

```dart
SegmentedButton<ThemeMode>(
  segments: const [
    ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto), label: Text('System')),
    ButtonSegment(value: ThemeMode.light,  icon: Icon(Icons.light_mode),      label: Text('Light')),
    ButtonSegment(value: ThemeMode.dark,   icon: Icon(Icons.dark_mode),       label: Text('Dark')),
  ],
  selected: {settings.themeMode},
  onSelectionChanged: (s) => ref.read(settingsProvider.notifier).setThemeMode(s.first),
)
```

---

## 8. Light aurora (`BackgroundCanvas`)

Move the base + aurora colors into `AppPalette` (§2), then make `ls_canvas.dart` read them:

```dart
Widget build(BuildContext context) {
  final p = context.palette;
  // Positioned.fill base: Container(color: p.auroraBase)  // was AppColors.canvas
  // Radial glow colors: p.auroraAzure / p.auroraCyan / p.auroraViolet  // was hardcoded hex
}
```

Keep the existing drift animation and the `Motion.reduced(context)` freeze untouched. In light, the pale tints (12–14% alpha) give a soft "sky" without muddying content; in dark, the existing brighter glows still apply because they now come from `AppPalette.dark`.

---

## 9. Ready-to-paste implementation prompt

> **Task: add a switchable Light theme to LocalShare (Flutter, `lib/`).**
>
> Today the app has one dark theme. `lib/core/theme/app_colors.dart` defines 28 `static const Color` tokens; widgets reference them directly (`AppColors.x`, ~360 uses across 19 files); `AppTheme.lightTheme` is a fake alias to `darkTheme`; `AppSettings` has no theme mode. Implement a real, runtime-switchable light theme.
>
> 1. **Create `lib/core/theme/app_palette.dart`** — an `AppPalette extends ThemeExtension<AppPalette>` holding every token currently in `AppColors` **plus** `auroraBase, auroraAzure, auroraCyan, auroraViolet, cardShadow`. Implement `copyWith` and `lerp` over all fields. Add `static const dark` (current values from `AppColors`) and `static const light` (values below). Add `extension PaletteX on BuildContext { AppPalette get palette => Theme.of(this).extension<AppPalette>()!; }`.
> 2. **Light values** (`Color(0xAARRGGBB)`): pageVoid `0xFFE6ECF6`, canvas `0xFFF2F5FB`, canvasRaised `0xFFFCFDFF`, surfaceSolid `0xFFFFFFFF`; azure `0xFF1667DD`, azureBright `0xFF2E82F5`, azureDeep `0xFF0E4AA8`, cyan `0xFF0C8FA3`, cyanBright `0xFF12B5C9`, violet `0xFF6B47EE`, violetLight `0xFF8A6DF7`; glassBg `0x8CFFFFFF`, glassBgStrong `0xB8FFFFFF`, glassBgHover `0xD6FFFFFF`, glassStroke `0x14101B2D`, glassStrokeStrong `0x24101B2D`, divider `0x12101B2D`, glassTintAzure `0x1F2E8BFF`, glassTintCyan `0x2422D3EE`; textStrong `0xFF0C1830`, textBody `0xFF33405C`, textMuted `0xFF5C6B8A`, textFaint `0xFF737F99`, textOnAccent `0xFFFFFFFF`; success `0xFF0C8F5A`, successSoft `0x240C8F5A`, warning `0xFFA15F00`, warningSoft `0x2EF5A300`, error `0xFFD62839`, errorSoft `0x1FD62839`, infoSoft `0x1F2E8BFF`; auroraBase `0xFFF2F5FB`, auroraAzure `0x242E8BFF`, auroraCyan `0x1F22D3EE`, auroraViolet `0x1F7C5CFF`, cardShadow `0x1A101B2D`. Dark `cardShadow` = `0x00000000`; dark aurora = base `0xFF080B16`, azure `0x472E8BFF`, cyan `0x3322D3EE`, violet `0x387C5CFF`.
> 3. **Rewrite `app_theme.dart`** so a private `_build(AppPalette p, Brightness b)` produces the `ThemeData` (moving today's config over, swapping `AppColors.x` → `p.x`, adding `extensions: [p]` and a `ColorScheme` with matching brightness). `darkTheme => _build(AppPalette.dark, Brightness.dark)`, `lightTheme => _build(AppPalette.light, Brightness.light)`.
> 4. **Migrate all `AppColors.*` in `lib/`** to `context.palette.*`. Add `final p = context.palette;` at the top of each `build()`. Remove `const` from any expression that now uses a palette value; pass colors as parameters into non-widget helpers. Update `ls_canvas.dart` to read `p.auroraBase/Azure/Cyan/Violet` and keep the reduced-motion freeze. When done, `grep -r "AppColors" lib/` should be empty; delete `app_colors.dart`.
> 5. **Persist the choice:** add `ThemeMode themeMode` (default system) to `AppSettings` (+ `copyWith`/`==`/`hashCode`/`initial`), serialize as a string in the settings repository, add `setThemeMode` to the notifier, and in `app.dart` set `themeMode: ref.watch(settingsProvider).themeMode`.
> 6. **Toggle UI:** add an "Appearance" `SegmentedButton<ThemeMode>` (System/Light/Dark) to `settings_screen.dart`.
> 7. **Verify:** `flutter analyze` clean; `flutter test` green (update any test that asserts a hardcoded color); toggling in Settings switches the whole app live (including the aurora) with a smooth cross-fade; check both themes against the WCAG table in this doc.

---

## 10. Acceptance criteria

- Switching System / Light / Dark in Settings re-themes the **entire** app live (no restart), aurora included, with a smooth `lerp` transition.
- `grep -r "AppColors" lib/` returns nothing (tokens now flow through `AppPalette`).
- `flutter analyze` is clean; `flutter test` passes (adjust colour-asserting widget tests).
- Light theme meets the contrast targets in §4; `cyan` used only decoratively.
- Reduced-motion still freezes the aurora in both themes.
- The choice persists across app restarts (settings JSON).

---

## 11. Effort estimate

| Job | Rough size |
| --- | --- |
| `AppPalette` + light/dark values (§6.1) | 1–2 h |
| Rewrite `app_theme.dart` (§6.2) | 1 h |
| Migrate 360 refs across 19 files (§6.3) | 3–5 h (mechanical) |
| `themeMode` setting + persistence + toggle (§7) | 1–2 h |
| Aurora + polish + test/screenshot pass (§8, §10) | 1–2 h |

The palette is the fun 10%; the migration is the honest 60%. Doing it with `ThemeExtension` (not a hack) means it's done *once* and any future theme (e.g. AMOLED black, high-contrast) is just another `AppPalette` constant.

