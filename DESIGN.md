---
version: alpha
name: Spring
description: |
  Spring's design system embodies modernist simplicity with strong geometric
  confidence. The visual language balances technical professionalism with
  accessible warmth through generous whitespace and human-scale typography.
  The brand leans on sharp, clean lines and angular hero shapes (diagonal
  bands, triangular compositions) that suggest movement and forward momentum.
  Colour is restrained: a deep ink serves as primary text and interactive
  elements, while a vibrant lime-green accent punctuates key moments (hero
  backgrounds, brand mark, call-to-action zones). The overall impression is
  authoritative yet approachable.
source:
  url: "https://spring.io"
  pagesAnalyzed: 1
  extractedAt: 2026-12-18
  tokensMeasured: true
colors:
  primary: "#0A0A0A"
  accent: "#6CB52D"
  link: "#086DC3"
  canvas: "#FFFFFF"
  surface-alt: "#EBF2F2"
  on-primary: "#FFFFFF"
  ink: "#000000"
  body: "#B5B5B5"
  hairline: "#111111"
  neutral-1: "#4A4A4A"
  neutral-2: "#616161"
  neutral-3: "#999999"
typography:
  display-lg:
    fontFamily: Metropolis
    fontSize: 60.8px
    fontWeight: 500
    lineHeight: 0.95
    letterSpacing: 0px
  display-md:
    fontFamily: Metropolis
    fontSize: 40px
    fontWeight: 500
    lineHeight: 0.68
    letterSpacing: 0px
  heading-sm:
    fontFamily: Metropolis
    fontSize: 26.4px
    fontWeight: 500
    lineHeight: 1.13
    letterSpacing: 0px
  heading-xs:
    fontFamily: Metropolis
    fontSize: 24px
    fontWeight: 700
    lineHeight: 1.13
    letterSpacing: 0px
  body-xl:
    fontFamily: Metropolis
    fontSize: 24px
    fontWeight: 500
    lineHeight: 1.53
    letterSpacing: 0px
  body-lg:
    fontFamily: "Work Sans"
    fontSize: 16.8px
    fontWeight: 400
    lineHeight: 1.62
    letterSpacing: 0px
  body-md:
    fontFamily: "Open Sans"
    fontSize: 16px
    fontWeight: 400
    lineHeight: 1.7
    letterSpacing: 0px
  body-md-strong:
    fontFamily: "Open Sans"
    fontSize: 16px
    fontWeight: 500
    lineHeight: 1.5
    letterSpacing: 0px
  body-sm:
    fontFamily: "Open Sans"
    fontSize: 15.2px
    fontWeight: 700
    lineHeight: 1.5
    letterSpacing: 1px
    textTransform: uppercase
  body-xs:
    fontFamily: "Open Sans"
    fontSize: 12.8px
    fontWeight: 400
    lineHeight: 1.5
    letterSpacing: 0px
  button:
    fontFamily: Metropolis
    fontSize: 15.2px
    fontWeight: 500
    lineHeight: 1.5
    letterSpacing: 0px
  label:
    fontFamily: Metropolis
    fontSize: 13px
    fontWeight: 500
    lineHeight: 1.5
    letterSpacing: 0px
  caption:
    fontFamily: "Open Sans"
    fontSize: 12px
    fontWeight: 700
    lineHeight: 1.5
    letterSpacing: 0px
  code-sm:
    fontFamily: Consolas
    fontSize: 14.4px
    fontWeight: 400
    lineHeight: 1.5
    letterSpacing: 0px
  code-sm-monospace:
    fontFamily: monospace
    fontSize: 14.4px
    fontWeight: 400
    lineHeight: 1.5
    letterSpacing: 0px
rounded:
  none: 0px
  xs: 6px
  full: 9999px
spacing:
  xxs: 4px
  xs: 12px
  sm: 16px
  md: 20px
  lg: 24px
  xl: 32px
  xxl: 48px
  xxxl: 56px
  section: 72px
  band: 80px
shadows:
  sm: "rgba(108, 135, 135, 0.5) 0px 5px 30px 0px"
elevationStrategy: single-tier
themes:
  derived: dark   # the other theme is the site's measured palette
  light:
    bg: "#FFFFFF"
    surface: "#EBF2F2"
    surfaceRaised: "#E2E8E8"
    text: "#000000"
    textMuted: "#B5B5B5"
    border: "#111111"
    accent: "#62A529"
    accentFg: "#000000"
    focusRing: "#6CB52D"
    elevation: shadow
  dark:
    bg: "#0F120C"
    surface: "#1D201B"
    surfaceRaised: "#292C27"
    text: "#F9FCF7"
    textMuted: "#A0A39E"
    border: "#353833"
    accent: "#6CB52D"
    accentFg: "#0B0B0C"
    focusRing: "#6CB52D"
    elevation: "border+surface"
  contrastFailures:
    - "light: muted on bg = 2.05:1 (needs 4.5:1)"
components:
  button-outline:
    textColor: "{colors.hairline}"
    border: "2px solid {colors.hairline}"
    height: 54px
    padding: "15px 30px 15px 30px"
    fontSize: 14.4px
    fontFamily: "Open Sans"
    fontWeight: 700
    lineHeight: 1.39
  button-text:
    typography: "{typography.button}"
    textColor: "{colors.hairline}"
    height: 62.7656px
    padding: "8px 32px 8px 12px"
  card:
    typography: "{typography.body-md}"
    textColor: "{colors.ink}"
    padding: "12px 12px 12px 12px"
  badge-filled:
    typography: "{typography.caption}"
    textColor: "{colors.on-primary}"
    height: 24px
    padding: "0px 14px 0px 14px"
    rounded: 12px
    backgroundColor: "rgb(0, 102, 204)"
  navigation:
    textColor: "{colors.ink}"
    height: 72.7656px
    padding: "5px 0px 5px 0px"
    fontSize: 16px
    fontFamily: "Open Sans"
    fontWeight: 400
    lineHeight: 1.5
    backgroundColor: "{colors.canvas}"
  footer:
    textColor: "{colors.ink}"
    border: "1px solid {colors.surface-alt}"
    padding: "48px 24px 96px 24px"
    fontSize: 16px
    fontFamily: "Open Sans"
    fontWeight: 400
    lineHeight: 1.5
    backgroundColor: "{colors.canvas}"
  link:
    textColor: "{colors.ink}"
    border: "2px solid {colors.surface-alt}"
    padding: "20px 40px 40px 40px"
    fontSize: 16px
    boxShadow: "rgba(108, 135, 135, 0.2) 0px 0px 0px 0px"
    fontFamily: "Work Sans"
    fontWeight: 400
    lineHeight: 1.7
    rounded: 5px
    backgroundColor: "{colors.canvas}"
  link-sm:
    textColor: "{colors.on-primary}"
    fontSize: 16px
    fontFamily: "Open Sans"
    fontWeight: 400
    lineHeight: 3.88
    rounded: 30px
    backgroundColor: "{colors.ink}"
states:
  button-active:
    target: button
    state: active
    outline: none
  other-hover:
    target: other
    state: hover
    backgroundColor: "rgba(10, 10, 10, 0.3)"
  other-active:
    target: other
    state: active
    backgroundColor: "rgba(10, 10, 10, 0.4)"
  link-hover:
    target: link
    state: hover
    textColor: "rgb(54, 54, 54)"
  link-active:
    target: link
    state: active
    boxShadow: "rgba(10, 10, 10, 0.2) 0px 1px 2px inset, rgb(72, 95, 199) 0px 0px 0px 1px"
  button-hover:
    target: button
    state: hover
    textColor: "rgb(54, 54, 54)"
    borderColor: "{colors.body}"
  button-focus:
    target: button
    state: focus
    textColor: "rgb(54, 54, 54)"
    borderColor: "rgb(72, 95, 199)"
breakpoints:
  - width: 375
    containerWidth: 327
    gridColumns: 0
    navLinksVisible: 1
    menuToggleVisible: true
    headingPx: 48
    bodyPx: 16
    sectionPaddingX: 0
  - width: 768
    containerWidth: 720
    gridColumns: 0
    navLinksVisible: 1
    menuToggleVisible: true
    headingPx: 61
    bodyPx: 16
    sectionPaddingX: 0
  - width: 1024
    containerWidth: 960
    gridColumns: 0
    navLinksVisible: 42
    menuToggleVisible: false
    headingPx: 61
    bodyPx: 16
    sectionPaddingX: 0
  - width: 1280
    containerWidth: 1152
    gridColumns: 0
    navLinksVisible: 42
    menuToggleVisible: false
    headingPx: 61
    bodyPx: 16
    sectionPaddingX: 0
  - width: 1440
    containerWidth: 1344
    gridColumns: 0
    navLinksVisible: 42
    menuToggleVisible: false
    headingPx: 61
    bodyPx: 16
    sectionPaddingX: 0
coverage:
  statesFound: 61
  gradientsFound: 0
  rolesUnassigned: 3
  archetypesUnnamed: 0
  archetypesDetected: 0
  responsiveMeasured: true
  stylesheetsBlocked: false
  semanticRampDeclared: false
---

# Design System Inspired by Spring

## 1. Visual Theme & Atmosphere

Spring's design system embodies modernist simplicity with strong geometric confidence. The visual language balances technical professionalism with accessible warmth through generous whitespace and human-scale typography. The brand leans on sharp, clean lines and angular hero shapes (diagonal bands, triangular compositions) that suggest movement and forward momentum. Colour is restrained: a deep ink serves as primary text and interactive elements, while a vibrant lime-green accent punctuates key moments (hero backgrounds, brand mark, call-to-action zones). The overall impression is authoritative yet approachable.

**Key Characteristics**
- Sharp, angular geometry with no decorative rounding on core components
- Minimal colour palette: deep neutrals + single high-contrast green accent
- Generous whitespace and section-level spacing creates breathing room
- Multi-weight, humanist typography family (Metropolis) paired with utilitarian sans-serifs (Work Sans, Open Sans)
- Monochrome buttons with strong borders, rarely filled; ghost and text variants dominate
- Flat, colour-blocking depth model: no shadows except one subtle dropdown layer
- Strong grid discipline; alignment and constraint drive visual harmony

## 2. Color Palette & Roles

### Primary
- **Primary / Brand** (`{colors.primary}`): Deep charcoal for brand mark, primary CTA fills, active states, and primary text.
- **Brand Accent** (`{colors.accent}`): Vibrant lime green for hero sections, accent backgrounds, and secondary CTAs.

### Interactive
- **Link** (`{colors.link}`): Medium blue for inline hyperlinks only.

### Neutral Scale
- **Canvas** (`{colors.canvas}`): Default page background and inverse text on brand surfaces.
- **Ink** (`{colors.ink}`): True black for headings and high-contrast primary text.
- **Body** (`{colors.body}`): Light grey for reduced-emphasis content. Do not use for long body copy: it fails contrast on white.

### Surface & Borders
- **Surface Alt** (`{colors.surface-alt}`): Pale blue-grey for alternating sections and subtle separation.
- **Hairline** (`{colors.hairline}`): Near-black for strong 1px borders, dividers, and outline buttons.

## 3. Typography Rules

### Font Family
- **Primary: Metropolis** for display headings and brand-forward sizes.
- **Secondary: Work Sans** for body-length prose.
- **Tertiary: Open Sans** for labels, buttons, captions, and body-sized utility text.
- **Code: Consolas / monospace** for code blocks and technical markup.

### Hierarchy

| Role | Font | Size | Weight | Line Height | Notes |
|---|---|---|---|---|---|
| Display LG | Metropolis | 60.8px | 500 | 0.95 | Hero headline |
| Display MD | Metropolis | 40px | 500 | 0.68 | Large section heading |
| Heading SM | Metropolis | 26.4px | 500 | 1.13 | Section headline |
| Heading XS | Metropolis | 24px | 700 | 1.13 | Card headline |
| Body XL | Metropolis | 24px | 500 | 1.53 | Large body |
| Body LG | Work Sans | 16.8px | 400 | 1.62 | Standard paragraph |
| Body MD | Open Sans | 16px | 400 | 1.7 | General body copy |
| Button | Metropolis | 15.2px | 500 | 1.5 | Button text |
| Label | Metropolis | 13px | 500 | 1.5 | Form labels, badges |
| Caption | Open Sans | 12px | 700 | 1.5 | Footnotes, metadata |
| Code SM | Consolas | 14.4px | 400 | 1.5 | Code |

### Principles
- Weight hierarchy over size: Metropolis 500 at large sizes, 700-weight labels and buttons.
- Generous line height (1.5–1.7) for readability and air.
- Uppercase with letter-spacing for small labels.
- Multi-font strategy: display, prose, and utility faces each have a role; do not mix within one text block.

## 4. Component Stylings

### Buttons
**Outline Button (Primary CTA)** — transparent background, `#111111` text, `2px solid #111111` border, `15px 30px` padding, 54px height, Open Sans 14.4px/700, 0px radius. Hover: border `#B5B5B5`, text `#363636`. Active: border `#4A4A4A`.
**Filled Button (Dark)** — `#000000` background, white text, 0px radius, `15px 30px` padding.
**Filled Button (Light)** — white background, `#111111` text, `2px solid #FFFFFF` border.
**Text Button** — transparent, `#111111` text, Metropolis 15.2px/500.

### Cards
**Default Card** — white, no border, 0px radius, 12px padding, Open Sans 16px/400.
**Link Card (Featured)** — white, `2px solid #EBF2F2`, 5px radius (outlier), `20px 40px 40px` padding.

### Inputs & Forms
**Badge (Filled)** — blue `#0066CC` background, white text, 12px radius, 24px height, Open Sans 12px/700 uppercase.

### Navigation
**Primary Navigation Bar** — white, 72.76px height, `5px 0` padding, Open Sans 16px/400. Green brand mark.

### Footer
**Default Footer** — white background, `1px solid #EBF2F2` top border, `48px 24px 96px` padding, Open Sans 16px/400.

## 5. Layout Principles

### Spacing System
Base unit 4px. `xs` 12px, `sm` 16px, `md` 20px, `lg` 24px, `xl` 32px, `xxl` 48px, `xxxl` 56px, `section` 72px, `band` 80px. Component interiors use 16–20px; between components 24–32px; section breaks 72–80px.

### Grid & Container
Max width 1344px at 1440px desktop (96px margins). 327px content at 375px, 720px at 768px, 960px+ at 1024px. Single-column layout dominates; card grids expand from 1 to 2 to 4 columns. Hero bands are full-bleed; content columns are centered.

### Whitespace Philosophy
Whitespace is intentional and generous. Section breaks are 72–80px vertically. Text blocks are surrounded by margins that exceed the font size.

### Border Radius Scale
- `none` 0px: buttons, cards, overlays, inputs, images.
- `xs` 6px: rare card exception.
- `full` 9999px: badges only.

### Border Widths
Hairline 1px `#111111` for dividers; 2px for outline buttons and focus states.

## 6. Depth & Elevation

| Level | Treatment | Use |
|---|---|---|
| Flat | Colour blocking; no shadow | Cards, buttons, main content |
| Elevated (single) | `rgba(108, 135, 135, 0.5) 0px 5px 30px 0px` | Dropdowns, hover overlays |

Depth is colour-driven: surface changes and spatial arrangement establish hierarchy. Only one shadow exists, used sparingly for overlays. Opacity: 0.60 for hover, 0.80 for active. Sticky navigation z-index 999; dropdowns ~100; modals above 999.

## 7. Do's and Don'ts

### Do
- Use Metropolis 500 for headlines and display text.
- Build button hierarchies outline-first; reserve filled buttons for high emphasis.
- Apply the lime accent to hero sections and accent zones, not body text.
- Maintain 72–80px section spacing.
- Keep buttons and cards sharp (0px radius); badges are the only pills.
- Use Work Sans for prose and Open Sans for utility text.
- Centre content columns and enforce max-width.
- Layer colour and shape over shadows.

### Don't
- Don't round buttons or cards.
- Don't use decorative shadows or gradients.
- Don't apply the green accent to body text or small UI elements.
- Don't shrink section padding below 72px.
- Don't mix font families within one text block.
- Don't use hover states as a third button variant.
- Don't round images or input fields.
- Don't use the blue link colour outside inline hyperlinks.

## 8. Responsive Behavior

| Breakpoint | Min Width | Content Column | Nav | Key Changes |
|---|---|---|---|---|
| Mobile | 320px | 327px | Hamburger | Single column; hero 48px; section padding removed |
| Tablet | 768px | 720px | Hamburger | Two-column grids; hero 61px |
| Desktop | 1024px | 960px | Full | 4-column card grids; full nav |
| Large Desktop | 1440px+ | 1344px | Full | Max width locked |

Touch targets: minimum 44px; buttons are 54px. Collapse strategy: nav to hamburger below 1024px; grids 4 → 2 → 1; footer 3 columns → stacked.

## 9. Agent Prompt Guide

### Quick Color Reference
- Primary CTA: `#0A0A0A`
- Secondary CTA / accent: `#6CB52D`
- Link: `#086DC3` (inline links only)
- Background: `#FFFFFF`
- Heading: `#000000`
- Body: `#B5B5B5` (use `#4A4A4A` for readable secondary text)
- Section alt: `#EBF2F2`
- Borders: `#111111` (strong) or `#EBF2F2` (soft)

### Iteration Guide
1. Buttons are outline-first; fills only for high emphasis.
2. Typography hierarchy is weight + size, not size alone.
3. Section spacing 72–80px vertical.
4. Badges are the only pill-shaped elements.
5. Depth from colour, not shadows.
6. Green accent only in hero zones, badges, and secondary CTAs.
7. One font family per text block.
8. Responsive breakpoint at 1024px for navigation and grids.
9. Opacity 0.60 hover, 0.80 active.
10. Focus states use a coloured 1px box-shadow.

## 10. Known Gaps
- No semantic colour ramp (error, success, warning, info).
- Interaction states partially inferred (disabled, loading, focus-visible).
- No gradients or decorative meshes measured.
- Three neutral colours have no assigned role.
- Card radius inconsistency (0px vs 5px).
- Z-index data ambiguous.
- Authenticated surfaces not analysed.
- No typography for form inputs, placeholders, or error messages.
- Ultra-wide behaviour untested.

---

## Application to this repository (Jetleaf)

- Source: pasted Spring DESIGN.md (originally https://spring.io). Independent analysis, not official Spring branding.
- **Font substitutions (project choice, overrides the source analysis):** Space Grotesk is used for display and headings, DM Sans for body and prose, and JetBrains Mono for code. Metropolis, Work Sans, Open Sans and Consolas from the original analysis are replaced. These choices are recorded here so every page stays consistent.
- **Brand accent override:** the accent is Jetleaf's logo green (`#22c55e`, with `#16a34a` for text on light surfaces and `#15803d` for hover), not the Spring lime `#6cb52d`. Everything else follows the Spring design.
- **Where it is applied:** the Docusaurus documentation site in `builder/docs/`. Tokens live in `builder/docs/src/css/design-tokens.css`; theme mappings in `builder/docs/src/css/custom.css`; homepage styling in `builder/docs/src/pages/index.module.css`; the announcement bar and font links in `docusaurus.config.ts`.
- **Jetleaf identity is preserved:** keep the existing Jetleaf logo, product names, copy and documentation structure. Only the visual language follows this design.
- Light and dark themes both follow the DESIGN.md theme definitions; the dark theme uses `#0F120C` canvas with `#6CB52D` accent.
