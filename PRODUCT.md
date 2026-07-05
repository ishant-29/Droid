# Product

## Register

product

## Users

Everyday people moving files between their own devices on the same place — a phone and a
laptop in one room, two phones on the same WiFi, a desktop and a tablet at home or in an
office. They are mid-task ("I need this file on my other device, now"), not browsing. Many
are not technical: they should never have to read an IP address, understand mDNS, or know
what TLS is. The hardcore case (a developer pushing a build to a test phone) is served by
the same flow, just faster.

## Product Purpose

LocalShare (Dart package `droid`) is a peer-to-peer LAN file-sharing app for **Android** and
**Windows** — a private, local-only Xender/SHAREit. Two devices on the same network discover
each other (mDNS) and transfer over a direct TCP/TLS socket, with SHA-256 integrity,
resume/retry, multi-file/folder send, and an optional PIN. No internet, server, or cloud.

Success = a first-time user sends a file to another device in under ~20 seconds without
reading docs, and a returning user gets it done in two taps. The transfer engine is already
excellent; the product wins or loses on **how obvious the path from "I have a file" to "it
arrived" is.**

## Brand Personality

Quiet confidence. Fast, precise, trustworthy — "your files, your network, nobody else's."
Three words: **direct, dependable, effortless.** The voice is plain and reassuring, never
jargon-y ("Ready to receive" not "mDNS responder active"). Delight lives in moments — a clean
transfer completing, a satisfying connect — not in decoration competing with the task.

## Anti-references

- Xender/SHAREit's ad-stuffed, cluttered, dark-pattern UI. We are the calm opposite.
- "Developer tool" coldness: raw IPs and ports as the primary surface, no hand-holding.
- AI-slop tells: gradient-clipped text, an eyebrow kicker over every section, identical
  icon-card grids used as the answer to every layout, decorative glassmorphism with no job.

## Design Principles

1. **One verb, not three modes.** The user decides *what* and *to whom*; the app decides
   *how* it connects. Lead every screen with the action, not the plumbing.
2. **Distance is invisible.** Same-room, same-WiFi, or manual address should feel like one
   path with sensible fallbacks — never a "pick your transport" decision.
3. **Reassure, then get out of the way.** State must always be legible (ready / connecting /
   sending / done / paused) in plain language; once the user acts, the UI recedes.
4. **Teach in the empty state.** Every zero-data screen explains the next concrete step, not
   "nothing here."
5. **Identity-preserving polish.** The dark "aurora glass" system is the brand — refine it,
   don't replace it. Cut decoration that doesn't carry meaning.

## Accessibility & Inclusion

Target WCAG 2.1 AA. Body text ≥4.5:1 on its glass background; status never encoded by color
alone (pair with icon + label). Honor a user text-size preference (the `fontSize` setting) via
a global text scaler. Minimum 44×44 tap targets. Respect reduced-motion for the ambient
aurora, radar, shimmer, and pulse animations. Screen-reader labels on every icon-only control.
